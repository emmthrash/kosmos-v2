import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kosmos/data/core_migration.dart';
import 'package:kosmos_core/kosmos_core.dart';

void main() {
  final dataPath =
      '${Platform.environment['HOME']}/.local/share/com.example.kosmos/kosmos/data.json';

  group('CoreMigration — actual V2 data', () {
    late Map<String, dynamic> legacy;
    late Map<String, dynamic> snapshot;
    late KosmosEngine engine;

    setUpAll(() {
      final file = File(dataPath);

      if (!file.existsSync()) {
        throw StateError('Legacy data file not found: $dataPath');
      }

      legacy = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;

      snapshot = CoreMigration.convert(legacy);
      engine = KosmosEngine.fromJson(snapshot);
    });

    test('converts all three actual tasks', () {
      expect(legacy['tasks'].length, 3);
      expect(engine.items.length, 3);

      for (final task in legacy['tasks']) {
        expect(engine.find(task['id']), isNotNull);
      }
    });

    test('preserves all 38 actual legacy events', () {
      final originalEvents = legacy['events'] as List;
      var preservedEvents = 0;

      for (final raw in snapshot['items'] as List) {
        final item = Item.fromJson(Map<String, dynamic>.from(raw as Map));

        final metadata = jsonDecode(item.body!) as Map;
        final v2 = metadata['kosmosV2'] as Map;

        preservedEvents += (v2['legacyEvents'] as List).length;
      }

      expect(originalEvents.length, 38);
      expect(preservedEvents, originalEvents.length);
    });

    test('preserves each task event count', () {
      final expected = {
        'thojwkxqynl0': 5,
        'thojwkxr28n2': 29,
        'thojwkxr2hs6': 4,
      };

      for (final entry in expected.entries) {
        final item = engine.get(entry.key);
        final metadata = jsonDecode(item.body!) as Map;
        final v2 = metadata['kosmosV2'] as Map;

        expect(
          (v2['legacyEvents'] as List).length,
          entry.value,
          reason: 'Event count for ${entry.key}',
        );
      }
    });

    test('preserves actual task titles and intentions', () {
      expect(engine.get('thojwkxqynl0').title, 'Morning workout');

      expect(engine.get('thojwkxr28n2').state.intention, Intention.completed);

      expect(engine.get('thojwkxr2hs6').state.intention, Intention.completed);
    });

    test('Core snapshot survives JSON round trip', () {
      final encoded = jsonEncode(snapshot);
      final decoded = jsonDecode(encoded) as Map<String, dynamic>;

      final restored = KosmosEngine.fromJson(decoded);

      expect(restored.items.length, 3);
      expect(restored.occurrencesFor('thojwkxqynl0').length, 1);
    });
  });
}
