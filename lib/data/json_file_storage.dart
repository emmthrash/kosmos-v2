import 'dart:convert';
import 'dart:io';

import 'storage.dart';

/// Stores everything in one JSON file. Writes go to a temporary file first and
/// are then renamed over the real one, so a crash mid-write cannot corrupt it.
class JsonFileStorage implements KosmosStorage {
  JsonFileStorage(this.file);

  final File file;

  @override
  Future<Map<String, dynamic>?> load() async {
    if (!await file.exists()) return null;
    final text = await file.readAsString();
    if (text.trim().isEmpty) return null;

    try {
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // Fall through: keep the unreadable file instead of overwriting it.
    }

    final stamp = DateTime.now().millisecondsSinceEpoch;
    await file.rename('${file.path}.corrupt-$stamp');
    return null;
  }

  @override
  Future<void> save(Map<String, dynamic> data) async {
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(data), flush: true);
    await temp.rename(file.path);
  }
}
