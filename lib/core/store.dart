import 'dart:convert';
import 'dart:io';

/// One file, written whole. The last good one is kept beside it, so that a phone that dies in the middle of a write
/// loses a moment and not everything.
class Store {
  Store(String? dir) : _file = dir == null ? null : File('$dir/tessera.json');
  final File? _file;
  Future<void> _last = Future.value();

  Future<Map<String, dynamic>?> load() async {
    final file = _file;
    if (file == null) return null;
    for (final f in [file, File('${file.path}.old')]) {
      try {
        if (await f.exists()) return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      } catch (_) {
        // The next one, then.
      }
    }
    return null;
  }

  /// Writes stand in line. [json] is made now, so that later changes do not slip into an earlier write.
  Future<void> save(Map<String, dynamic> json) {
    final file = _file;
    if (file == null) return Future.value();
    final text = jsonEncode(json);
    return _last = _last.then((_) async {
      try {
        final next = File('${file.path}.new');
        await next.writeAsString(text, flush: true);
        if (await file.exists()) await file.rename('${file.path}.old');
        await next.rename(file.path);
      } on FileSystemException {
        // The storage is full. What is in memory stays, and the next change tries again.
      }
    });
  }
}
