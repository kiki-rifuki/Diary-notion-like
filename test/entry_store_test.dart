import 'dart:io';

import 'package:diary/entry.dart';
import 'package:diary/entry_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saves an entry and reads it back', () async {
    final dir = await Directory.systemTemp.createTemp('diary_store_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = EntryStore(dir);
    final entry = Entry(date: '2026-12-29', text: 'Hari ini hujan.');

    await store.save(entry);

    final result = await store.readAll();
    final loaded = await store.read('2026-12-29');

    expect(result.corrupted, isEmpty);
    expect(result.entries, hasLength(1));
    expect(result.entries.single.date, '2026-12-29');
    expect(result.entries.single.text, entry.text);
    expect(result.entries.single.mood, '');
    expect(result.entries.single.moodManual, isFalse);
    expect(result.entries.single.photo, isNull);
    expect(result.entries.single.favorite, isFalse);
    expect(loaded?.text, entry.text);
    expect(File('${dir.path}/2026-12-29.json').existsSync(), isTrue);
    expect(File('${dir.path}/2026-12-29.json.tmp').existsSync(), isFalse);
  });
}
