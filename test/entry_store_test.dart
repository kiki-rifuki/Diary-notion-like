import 'dart:convert';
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

  test('deletes an entry file', () async {
    final dir = await Directory.systemTemp.createTemp('diary_delete_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = EntryStore(dir);
    await store.save(const Entry(date: '2026-12-29', text: 'Hapus saya.'));

    await store.delete('2026-12-29');

    expect(File('${dir.path}/2026-12-29.json').existsSync(), isFalse);
    expect((await store.readAll()).entries, isEmpty);
  });

  test('exports valid entries as a JSON array and skips corrupted files', () async {
    final dir = await Directory.systemTemp.createTemp('diary_store_test');
    final exportDir = await Directory.systemTemp.createTemp('diary_export_test');
    addTearDown(() => dir.delete(recursive: true));
    addTearDown(() => exportDir.delete(recursive: true));
    final store = EntryStore(dir);
    await store.save(const Entry(date: '2026-12-29', text: 'Pertama.'));
    await store.save(const Entry(date: '2026-12-30', text: 'Kedua.'));
    await File('${dir.path}/2026-12-28.json').writeAsString('{rusak');

    final file = await store.export(exportDir);
    final decoded = jsonDecode(await file.readAsString()) as List<dynamic>;

    expect(file.path.startsWith('${exportDir.path}/diary-export-'), isTrue);
    expect(decoded, hasLength(2));
    expect(decoded.first['date'], '2026-12-30');
    expect(decoded.last['date'], '2026-12-29');
    expect(File('${dir.path}/2026-12-28.json').existsSync(), isTrue);
  });
}
