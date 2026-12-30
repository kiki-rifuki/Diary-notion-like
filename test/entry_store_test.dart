import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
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

  test('imports photos with unique names and deletes the old one after save',
      () async {
    final dir = await Directory.systemTemp.createTemp('diary_photo_test');
    final sourceDir =
        await Directory.systemTemp.createTemp('diary_photo_source');
    addTearDown(() => dir.delete(recursive: true));
    addTearDown(() => sourceDir.delete(recursive: true));
    final store = EntryStore(dir);
    final source = File('${sourceDir.path}/IMG_001.JPG');
    await source.writeAsBytes([1, 2, 3]);

    final first = await store.importPhoto('2026-12-29', source.path);
    await store.save(
      Entry(date: '2026-12-29', text: 'Pertama.', photo: first),
    );
    final second = await store.importPhoto('2026-12-29', source.path);

    expect(first, startsWith('2026-12-29-'));
    expect(first, endsWith('.jpg'));
    expect(second, isNot(first));
    expect(store.photoFile(first)!.existsSync(), isTrue);
    expect(store.photoFile(second)!.existsSync(), isTrue);

    await store.save(
      Entry(date: '2026-12-29', text: 'Pertama.', photo: second),
    );

    expect(store.photoFile(first)!.existsSync(), isFalse);
    expect(store.photoFile(second)!.existsSync(), isTrue);
    expect((await store.read('2026-12-29'))!.photo, second);
  });

  test('keeps the old photo when saving the replacement fails', () async {
    final dir = await Directory.systemTemp.createTemp('diary_photo_fail_test');
    final sourceDir =
        await Directory.systemTemp.createTemp('diary_photo_fail_source');
    addTearDown(() => dir.delete(recursive: true));
    addTearDown(() => sourceDir.delete(recursive: true));
    final store = EntryStore(dir);
    final source = File('${sourceDir.path}/source.jpg');
    await source.writeAsBytes([1, 2, 3]);
    final first = await store.importPhoto('2026-12-29', source.path);
    await store.save(
      Entry(date: '2026-12-29', text: 'Lama.', photo: first),
    );
    final second = await store.importPhoto('2026-12-29', source.path);
    await Directory('${dir.path}/2026-12-29.json.tmp').create();

    await expectLater(
      store.save(Entry(date: '2026-12-29', text: 'Baru.', photo: second)),
      throwsA(isA<FileSystemException>()),
    );

    expect(store.photoFile(first)!.existsSync(), isTrue);
    expect(store.photoFile(second)!.existsSync(), isTrue);
    expect((await store.read('2026-12-29'))!.photo, first);
  });

  test('rejects unsafe photo names without changing the entry', () async {
    final dir = await Directory.systemTemp.createTemp('diary_photo_name_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = EntryStore(dir);
    await store.save(const Entry(date: '2026-12-29', text: 'Aman.'));

    await expectLater(
      store.save(
        const Entry(
          date: '2026-12-29',
          text: 'Rusak.',
          photo: '../evil.jpg',
        ),
      ),
      throwsArgumentError,
    );

    final loaded = await store.read('2026-12-29');
    expect(loaded!.text, 'Aman.');
    expect(loaded.photo, isNull);
    expect(store.photoFile('../evil.jpg'), isNull);
  });

  test('stores and consumes the pending photo date', () async {
    final dir = await Directory.systemTemp.createTemp('diary_pending_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = EntryStore(dir);

    await store.setPendingPhotoDate('2026-12-29');

    expect(await store.takePendingPhotoDate(), '2026-12-29');
    expect(await store.takePendingPhotoDate(), isNull);
    await File('${dir.path}/.pending-photo').writeAsString('../../x');
    expect(await store.takePendingPhotoDate(), isNull);
  });

  test('deletes an entry file and its photo', () async {
    final dir = await Directory.systemTemp.createTemp('diary_delete_test');
    addTearDown(() => dir.delete(recursive: true));
    final store = EntryStore(dir);
    final source = File('${dir.path}/source.jpg');
    await source.writeAsBytes([1, 2, 3]);
    final photo = await store.importPhoto('2026-12-29', source.path);
    await store.save(
      Entry(date: '2026-12-29', text: 'Hapus saya.', photo: photo),
    );

    await store.delete('2026-12-29');

    expect(File('${dir.path}/2026-12-29.json').existsSync(), isFalse);
    expect(store.photoFile(photo)!.existsSync(), isFalse);
    expect((await store.readAll()).entries, isEmpty);
  });

  test('exports valid entries and photos as a zip and skips corrupted files',
      () async {
    final dir = await Directory.systemTemp.createTemp('diary_store_test');
    final exportDir = await Directory.systemTemp.createTemp('diary_export_test');
    addTearDown(() => dir.delete(recursive: true));
    addTearDown(() => exportDir.delete(recursive: true));
    final store = EntryStore(dir);
    final source = File('${dir.path}/source.jpg');
    await source.writeAsBytes([1, 2, 3]);
    final photo = await store.importPhoto('2026-12-29', source.path);
    await store.save(
      Entry(date: '2026-12-29', text: 'Pertama.', photo: photo),
    );
    await store.save(const Entry(date: '2026-12-30', text: 'Kedua.'));
    await File('${dir.path}/2026-12-28.json').writeAsString('{rusak');

    final file = await store.export(exportDir);
    final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
    final names = archive.files.map((entry) => entry.name).toList();
    final jsonFile = archive.files.singleWhere((e) => e.name == 'entries.json');
    final photoFile =
        archive.files.singleWhere((e) => e.name == 'photos/$photo');
    final decoded =
        jsonDecode(utf8.decode(jsonFile.readBytes()!)) as List<dynamic>;

    expect(file.path, startsWith('${exportDir.path}/diary-export-'));
    expect(file.path, endsWith('.zip'));
    expect(names, containsAll(['entries.json', 'photos/$photo']));
    expect(photoFile.readBytes(), [1, 2, 3]);
    expect(decoded, hasLength(2));
    expect(decoded.first['date'], '2026-12-30');
    expect(decoded.last['date'], '2026-12-29');
    expect(decoded.last['photo'], photo);
    expect(File('${dir.path}/2026-12-28.json').existsSync(), isTrue);
  });

  test('exports when a photo file is missing', () async {
    final dir = await Directory.systemTemp.createTemp('diary_store_test');
    final exportDir = await Directory.systemTemp.createTemp('diary_export_test');
    addTearDown(() => dir.delete(recursive: true));
    addTearDown(() => exportDir.delete(recursive: true));
    final store = EntryStore(dir);
    await store.save(
      const Entry(
        date: '2026-12-29',
        text: 'Fotonya hilang.',
        photo: 'missing.jpg',
      ),
    );

    final file = await store.export(exportDir);
    final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
    final names = archive.files.map((entry) => entry.name).toList();

    expect(names, ['entries.json']);
  });
}
