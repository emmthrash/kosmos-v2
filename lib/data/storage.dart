import 'dart:convert';

/// Where Kosmos keeps its data. The app uses a JSON file; tests use memory.
/// Swapping in SQLite/Drift later only means writing another implementation.
abstract class KosmosStorage {
  Future<Map<String, dynamic>?> load();
  Future<void> save(Map<String, dynamic> data);
}

/// Optional capability for storage that can preserve its original data before
/// a format migration. Memory storage does not need a disk backup.
abstract class BackupCapableKosmosStorage {
  Future<void> backupOriginal();
}

class MemoryStorage implements KosmosStorage {
  Map<String, dynamic>? data;

  @override
  Future<Map<String, dynamic>?> load() async => data;

  @override
  Future<void> save(Map<String, dynamic> data) async {
    // Round-trip through JSON so tests catch anything that is not storable.
    this.data = jsonDecode(jsonEncode(data)) as Map<String, dynamic>;
  }
}
