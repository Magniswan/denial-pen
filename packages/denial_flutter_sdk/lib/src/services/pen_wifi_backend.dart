import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'network_backend.dart';

/// Explicitly selected by the pen launcher; desktop service discovery stays
/// with NetworkManager/iwd on other systems. The firmware retains radio,
/// supplicant and DHCP ownership.
class PenWifiBackend implements NetworkBackend {
  PenWifiBackend(this.helper);

  final String helper;
  final _snapshots = StreamController<NetworkSnapshot>.broadcast(sync: true);
  final _processes = <Process>{};
  NetworkSnapshot _current = const NetworkSnapshot.unavailable();
  Timer? _timer;
  Future<void>? _refreshing;
  bool _disposed = false;
  int _scan = 0;

  @override
  Stream<NetworkSnapshot> get snapshots => _snapshots.stream;
  @override
  NetworkSnapshot get currentSnapshot => _current;

  Future<String> _run(List<String> arguments, {String? secret}) async {
    if (_disposed) throw StateError('Wi-Fi service is closed');
    final process = await Process.start('/bin/sh', [helper, ...arguments]);
    if (_disposed) {
      process.kill(ProcessSignal.sigterm);
      throw StateError('Wi-Fi service is closed');
    }
    _processes.add(process);
    final output = utf8.decoder.bind(process.stdout).join();
    // Firmware helper diagnostics must never expose a passphrase to the UI.
    final errors = process.stderr.drain<void>();
    try {
      if (secret != null) process.stdin.writeln(secret);
      await process.stdin.close();
      final code = await process.exitCode.timeout(
        const Duration(seconds: 35),
        onTimeout: () {
          process.kill(ProcessSignal.sigkill);
          throw TimeoutException('Wi-Fi firmware request timed out');
        },
      );
      final text = await output;
      await errors;
      if (code == 74) {
        throw StateError('Network selected, but firmware could not save it');
      }
      if (code != 0) {
        throw StateError('Wi-Fi firmware rejected the request ($code)');
      }
      return text;
    } finally {
      _processes.remove(process);
    }
  }

  @override
  Future<void> start() async {
    await refresh();
    if (_disposed || _timer != null) return;
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(refresh());
    });
  }

  @override
  Future<void> refresh() {
    if (_disposed) return Future<void>.value();
    return _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
  }

  Future<void> _refresh() async {
    NetworkSnapshot next;
    try {
      next = parsePenWifiSnapshot(await _run(['status']), lastScan: _scan);
    } on Object {
      next = const NetworkSnapshot.unavailable();
    }
    if (!_disposed && next != _current) {
      _current = next;
      _snapshots.add(next);
    }
  }

  @override
  Future<void> setWirelessEnabled(bool enabled) async {
    await _run([enabled ? 'enable' : 'disable']);
    await refresh();
  }

  @override
  Future<void> requestScan() async {
    await _run(['scan']);
    // The existing UI tracks lastScan; do not mark a request as a completed scan.
    await Future<void>.delayed(const Duration(seconds: 3));
    _scan++;
    await refresh();
  }

  @override
  Future<void> connect(WifiNetwork network, {String? password}) async {
    if (network.saved) {
      await _run(['connect-saved', network.savedNetworkPath!]);
    } else {
      if (network.security != WifiSecurity.open &&
          network.security != WifiSecurity.wpaPersonal) {
        throw StateError('This firmware supports open and WPA/WPA2 networks');
      }
      if (network.security.requiresPassword &&
          (password == null ||
              password.contains(RegExp(r'[\r\n\x00]')) ||
              utf8.encode(password).length < 8 ||
              utf8.encode(password).length > 64)) {
        throw StateError(
          'Enter a WPA password of 8–63 bytes, or a 64 digit key',
        );
      }
      final hex = network.ssidBytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join();
      await _run([
        'connect',
        hex,
        network.security.name,
        network.ssid,
      ], secret: password);
    }
    // Association is asynchronous. Keep the existing UI busy until the requested
    // SSID has associated and the firmware DHCP owner has supplied an address.
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (!_disposed) {
      await refresh();
      if (_current.connectedNetwork?.identity == network.identity &&
          _current.status == NetworkConnectivityStatus.local) {
        return;
      }
      if (DateTime.now().isAfter(deadline)) {
        throw StateError(
          _current.connectedNetwork?.identity == network.identity
              ? 'Wi-Fi associated, but firmware DHCP did not provide an IP address'
              : 'Wi-Fi did not connect. Check the password and signal, then retry',
        );
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    throw StateError('Wi-Fi session was closed');
  }

  @override
  Future<void> disconnect() async {
    await _run(['disconnect']);
    await refresh();
  }

  @override
  Future<void> forget(WifiNetwork network) async {
    if (!network.saved) return;
    await _run(['forget', network.savedNetworkPath!]);
    await refresh();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    for (final process in _processes.toList()) {
      process.kill(ProcessSignal.sigterm);
    }
    await _refreshing;
    await _snapshots.close();
  }
}

List<int> _ssidBytes(String text) {
  final bytes = <int>[];
  for (var i = 0; i < text.length;) {
    if (text[i] == r'\' && i + 1 < text.length) {
      final escape = text[i + 1];
      if (escape == 'x' && i + 3 < text.length) {
        final byte = int.tryParse(text.substring(i + 2, i + 4), radix: 16);
        if (byte != null) {
          bytes.add(byte);
          i += 4;
          continue;
        }
      }
      final byte = switch (escape) {
        'n' => 10,
        'r' => 13,
        't' => 9,
        'e' => 27,
        _ => escape.codeUnitAt(0),
      };
      bytes.add(byte);
      i += 2;
    } else {
      // Preserve UTF-8 for supplicants that return printable non-ASCII SSIDs.
      final rune = text.substring(i).runes.first;
      bytes.addAll(utf8.encode(String.fromCharCode(rune)));
      i += rune > 0xffff ? 2 : 1;
    }
  }
  return bytes;
}

WifiSecurity _security(String flags) {
  if (flags.contains('EAP')) return WifiSecurity.enterprise;
  if (flags.contains('PSK')) return WifiSecurity.wpaPersonal;
  if (flags.contains('SAE')) return WifiSecurity.wpa3Personal;
  if (flags.contains('OWE')) return WifiSecurity.owe;
  if (flags.contains('WEP')) return WifiSecurity.wep;
  return WifiSecurity.open;
}

NetworkSnapshot parsePenWifiSnapshot(String text, {int lastScan = 0}) {
  final values = <String, String>{};
  final visible = <WifiNetwork>[];
  final savedRows = <List<String>>[];
  var section = 0;
  for (final line in const LineSplitter().convert(text)) {
    if (line == '__NETWORKS__') {
      section = 1;
      continue;
    }
    if (line == '__SAVED__') {
      section = 2;
      continue;
    }
    if (section == 0) {
      final equal = line.indexOf('=');
      if (equal > 0) {
        values[line.substring(0, equal)] = line.substring(equal + 1);
      }
      continue;
    }
    final columns = line.split('\t');
    if (section == 2) {
      if (columns.length >= 4 && int.tryParse(columns[0]) != null) {
        savedRows.add(columns);
      }
    } else if (columns.length >= 5 &&
        RegExp(r'^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$').hasMatch(columns[0])) {
      final bytes = _ssidBytes(columns.sublist(4).join('\t'));
      if (bytes.isEmpty || bytes.length > 32) continue;
      final security = _security(columns[3]);
      final signal = int.tryParse(columns[2]) ?? -100;
      visible.add(
        WifiNetwork(
          ssid: utf8.decode(bytes, allowMalformed: true),
          ssidBytes: bytes,
          security: security,
          strength: ((signal + 100) * 2).clamp(0, 100),
          frequency: int.tryParse(columns[1]) ?? 0,
          devicePath: values['interface'] ?? 'wlan0',
          networkPath: columns[0],
          savedNetworkPath: null,
          connected:
              values['wpa_state'] == 'COMPLETED' &&
              values['bssid'] == columns[0],
          available: true,
          supported:
              security == WifiSecurity.open ||
              security == WifiSecurity.wpaPersonal,
        ),
      );
    }
  }
  final saved = <SavedWifiConnectionInfo>[];
  for (final row in savedRows) {
    final bytes = _ssidBytes(row[1]);
    final name = utf8.decode(bytes, allowMalformed: true);
    final candidate = visible
        .where(
          (network) => base64.encode(network.ssidBytes) == base64.encode(bytes),
        )
        .firstOrNull;
    saved.add(
      SavedWifiConnectionInfo(
        objectPath: row[0],
        name: name,
        ssidBytes: bytes,
        security: candidate?.security ?? WifiSecurity.wpaPersonal,
      ),
    );
    if (row[3].contains('[CURRENT]') &&
        values['wpa_state'] == 'COMPLETED' &&
        !visible.any((network) => network.connected)) {
      visible.add(
        WifiNetwork(
          ssid: name,
          ssidBytes: bytes,
          security: candidate?.security ?? WifiSecurity.wpaPersonal,
          strength: candidate?.strength ?? 0,
          frequency: int.tryParse(values['freq'] ?? '') ?? 0,
          devicePath: values['interface'] ?? 'wlan0',
          networkPath: values['bssid'] ?? row[0],
          savedNetworkPath: row[0],
          connected: true,
          available: true,
        ),
      );
    }
  }
  final state = values['wpa_state'];
  final enabled = state != 'INTERFACE_DISABLED';
  final status = switch (state) {
    'INTERFACE_DISABLED' => NetworkConnectivityStatus.disabled,
    'COMPLETED' =>
      (values['ip_address']?.isNotEmpty ?? false)
          ? NetworkConnectivityStatus.local
          : NetworkConnectivityStatus.connecting,
    'ASSOCIATING' ||
    'ASSOCIATED' ||
    '4WAY_HANDSHAKE' ||
    'GROUP_HANDSHAKE' => NetworkConnectivityStatus.connecting,
    _ => NetworkConnectivityStatus.disconnected,
  };
  return NetworkSnapshot(
    serviceAvailable: state != null,
    wifiDeviceAvailable: state != null,
    wirelessHardwareEnabled: true,
    wirelessEnabled: enabled,
    status: status,
    networks: normalizeWifiNetworks(
      visible,
      saved,
      defaultDevicePath: values['interface'] ?? 'wlan0',
    ),
    activeNetworkPath: values['bssid'],
    devicePath: values['interface'],
    lastScan: lastScan,
    radioPermission: NetworkPermission.allowed,
    controlPermission: NetworkPermission.allowed,
    modifyPermission: NetworkPermission.allowed,
  );
}
