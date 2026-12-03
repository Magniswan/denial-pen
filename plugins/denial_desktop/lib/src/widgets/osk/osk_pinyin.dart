import 'dart:io';
import 'dart:isolate';

class OskPinyin {
  OskPinyin._(this._entries);

  final Map<String, List<String>> _entries;

  static Future<OskPinyin> load(String path) => Isolate.run(() {
    final entries = <String, List<String>>{};
    for (final line in File(path).readAsLinesSync()) {
      final fields = line.split('\t');
      if (fields.length > 1) entries[fields.first] = fields.sublist(1);
    }
    return OskPinyin._(entries);
  });

  List<String> candidates(String spelling) {
    if (spelling.isEmpty) return const [];
    return [...?_entries[spelling]?.take(2), spelling];
  }
}
