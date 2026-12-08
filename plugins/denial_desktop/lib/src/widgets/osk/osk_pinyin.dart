import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

class OskPinyin {
  OskPinyin.fromTsv(String tsv, {String? userPath, String completions = ''})
    : this._(_parse(tsv), userPath, _parse(completions));

  OskPinyin._(this._entries, this._userPath, this._completions) {
    _keys = _entries.keys.toList()..sort();
  }

  static Map<String, List<String>> _parse(String tsv) {
    final entries = <String, List<String>>{};
    for (final line in const LineSplitter().convert(tsv)) {
      final fields = line.split('\t');
      if (fields.length > 1 && RegExp(r'^[a-z]+$').hasMatch(fields.first)) {
        entries[fields.first] = fields
            .skip(1)
            .where((s) => s.isNotEmpty)
            .toSet()
            .toList();
      }
    }
    return entries;
  }

  final Map<String, List<String>> _entries;
  final Map<String, List<String>> _completions;
  late final List<String> _keys;
  final _learned = <String, Map<String, int>>{};
  final String? _userPath;
  Timer? _saveTimer;
  Future<void> _pendingSave = Future.value();
  static final _cache = <String, Future<OskPinyin>>{};

  static Future<OskPinyin> load(String path, {String? userPath}) {
    final state = Platform.environment['XDG_STATE_HOME'];
    final home = Platform.environment['HOME'];
    userPath ??= state != null
        ? '$state/denial/osk-pinyin.json'
        : home != null
        ? '$home/.local/state/denial/osk-pinyin.json'
        : null;
    final destination = userPath;
    final key = '$path\n$destination';
    final future = _cache.putIfAbsent(key, () async {
      final data = await Isolate.run(() {
        final completion = File(
          '${File(path).parent.path}/pinyin-completions.tsv',
        );
        return (
          _parse(File(path).readAsStringSync()),
          completion.existsSync()
              ? _parse(completion.readAsStringSync())
              : <String, List<String>>{},
        );
      });
      final table = OskPinyin._(data.$1, destination, data.$2);
      await table._readLearning();
      return table;
    });
    return future.catchError((Object error, StackTrace stack) {
      _cache.remove(key);
      Error.throwWithStackTrace(error, stack);
    });
  }

  String _normalize(String value) => value.toLowerCase().replaceAll("'", '');

  List<String> candidates(String spelling, {int limit = 96}) {
    final input = _normalize(spelling);
    if (input.isEmpty || limit <= 0 || !RegExp(r'^[a-z]+$').hasMatch(input))
      return const [];
    final result = <String>{};
    if (spelling.contains("'") && !spelling.endsWith("'")) {
      final parts = spelling.toLowerCase().split("'");
      if (parts.every((part) => _entries[part]?.isNotEmpty ?? false)) {
        result.add(parts.map((part) => _entries[part]!.first).join());
      }
    }
    final learned = _learned[input];
    if (learned != null) {
      final ranked = learned.keys.toList()
        ..sort((a, b) => learned[b]!.compareTo(learned[a]!));
      result.addAll(ranked);
    }
    result.addAll(_entries[input] ?? const []);
    result.addAll(_completions[input] ?? const []);
    if (result.length < limit) {
      var low = 0, high = _keys.length;
      while (low < high) {
        final middle = (low + high) ~/ 2;
        if (_keys[middle].compareTo(input) < 0) {
          low = middle + 1;
        } else {
          high = middle;
        }
      }
      for (
        var i = low;
        i < _keys.length && i < low + 128 && _keys[i].startsWith(input);
        i++
      ) {
        if (_keys[i] != input) result.add(_entries[_keys[i]]!.first);
        if (result.length >= limit) break;
      }
    }
    if (result.isEmpty && input.length >= 4) {
      final phrase = _compose(input);
      if (phrase != null) result.add(phrase);
    }
    if (limit == 1) return [result.isEmpty ? spelling : result.first];
    return [...result.take(limit - 1), spelling];
  }

  String? _compose(String input) {
    final best = <int, ({String text, int pieces})>{0: (text: '', pieces: 0)};
    for (var end = 2; end <= input.length; end++) {
      for (var start = 0; start <= end - 2; start++) {
        final before = best[start];
        if (before == null || end - start > 24) continue;
        final key = input.substring(start, end);
        final words = _entries[key];
        if (words == null || words.isEmpty) continue;
        final word = words.first;
        if (key.length < word.runes.length * 2) continue;
        final pieces = before.pieces + 1;
        if (best[end] == null || pieces < best[end]!.pieces) {
          best[end] = (text: before.text + word, pieces: pieces);
        }
      }
    }
    return best[input.length]?.text;
  }

  void remember(String spelling, String word) {
    final input = _normalize(spelling);
    if (input.isEmpty ||
        word == spelling ||
        word.length > 64 ||
        !RegExp(r'^[a-z]+$').hasMatch(input) ||
        !RegExp(r'[\u3400-\u9fff]').hasMatch(word))
      return;
    final choices = _learned.remove(input) ?? <String, int>{};
    _learned[input] = choices;
    choices[word] = ((choices[word] ?? 0) + 1).clamp(0, 1000000);
    if (choices.length > 8) {
      final oldest = choices.keys.firstWhere((key) => key != word);
      choices.remove(oldest);
    }
    while (_learned.length > 256) {
      _learned.remove(_learned.keys.first);
    }
    _saveTimer?.cancel();
    if (_userPath != null)
      _saveTimer = Timer(const Duration(milliseconds: 500), () {
        unawaited(flush());
      });
  }

  Future<void> _readLearning() async {
    if (_userPath == null) return;
    try {
      final data = jsonDecode(await File(_userPath).readAsString());
      if (data is! Map || data['version'] != 1 || data['words'] is! Map) return;
      for (final entry in (data['words'] as Map).entries.take(256)) {
        if (entry.key is! String ||
            !RegExp(r'^[a-z]{1,32}$').hasMatch(entry.key) ||
            entry.value is! Map)
          continue;
        final choices = <String, int>{};
        for (final item in (entry.value as Map).entries.take(8)) {
          if (item.key is String &&
              item.key.length <= 64 &&
              item.value is int &&
              item.value > 0) {
            choices[item.key] = (item.value as int).clamp(1, 1000000);
          }
        }
        _learned[entry.key] = choices;
      }
    } on FileSystemException {
      /* First use or storage unavailable. */
    } on FormatException {
      /* A damaged user dictionary must not break typing. */
    }
  }

  Future<void> flush() {
    _saveTimer?.cancel();
    if (_userPath == null) return Future.value();
    final data = jsonEncode({'version': 1, 'words': _learned});
    _pendingSave = _pendingSave.then((_) async {
      try {
        final file = File(_userPath);
        await file.parent.create(recursive: true);
        final temporary = File('$_userPath.next');
        await temporary.writeAsString(data, flush: true);
        await temporary.rename(file.path);
      } on FileSystemException {
        /* Keep the in-memory ranking usable. */
      }
    });
    return _pendingSave;
  }
}
