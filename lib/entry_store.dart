import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path_provider/path_provider.dart';

import 'entry.dart';

class LoadResult {
  final List<Entry> entries;
  final List<String> corrupted;

  const LoadResult(this.entries, this.corrupted);
}

class EntryStore {
  final Directory directory;
  static final RegExp _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final RegExp _photoPattern =
      RegExp(r'^[A-Za-z0-9_-]+\.[A-Za-z0-9]+$');
  int _photoSequence = 0;

  EntryStore(this.directory);

  Directory get _photos => Directory('${directory.path}/photos');

  File? photoFile(String? name) {
    if (name == null || !_photoPattern.hasMatch(name)) return null;
    return File('${_photos.path}/$name');
  }

  Future<String> importPhoto(String date, String sourcePath) async {
    if (!_isValidDate(date)) throw ArgumentError('Invalid date: $date');
    final source = File(sourcePath);
    if (!await source.exists()) {
      throw FileSystemException('Photo source not found', sourcePath);
    }
    final photos = _photos;
    await photos.create(recursive: true);
    final baseName = source.uri.pathSegments.last;
    final dot = baseName.lastIndexOf('.');
    final rawExt = dot >= 0 ? baseName.substring(dot).toLowerCase() : '';
    final ext = RegExp(r'^\.[a-z0-9]{1,5}$').hasMatch(rawExt) ? rawExt : '.jpg';
    final stamp = DateTime.now().microsecondsSinceEpoch;
    String name;
    do {
      name = '$date-$stamp-${_photoSequence++}$ext';
    } while (await File('${photos.path}/$name').exists());
    final temp = File('${photos.path}/$name.tmp');
    try {
      await source.copy(temp.path);
      await temp.rename('${photos.path}/$name');
    } catch (_) {
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
    return name;
  }

  Future<void> deletePhoto(String? name) async {
    final file = photoFile(name);
    if (file == null || !await file.exists()) return;
    await file.delete();
  }

  Future<void> setPendingPhotoDate(String date) async {
    if (!_isValidDate(date)) throw ArgumentError('Invalid date: $date');
    await directory.create(recursive: true);
    await File('${directory.path}/.pending-photo').writeAsString(date);
  }

  Future<String?> takePendingPhotoDate() async {
    final file = File('${directory.path}/.pending-photo');
    if (!await file.exists()) return null;
    final date = (await file.readAsString()).trim();
    await file.delete();
    return _isValidDate(date) ? date : null;
  }

  static Future<EntryStore> open() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/entries');
    await dir.create(recursive: true);
    return EntryStore(dir);
  }

  static String today() {
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  static bool _isValidDate(String value) {
    if (!_datePattern.hasMatch(value)) return false;
    final parsed = DateTime.tryParse(value);
    return parsed != null &&
        '${parsed.year.toString().padLeft(4, '0')}-'
                '${parsed.month.toString().padLeft(2, '0')}-'
                '${parsed.day.toString().padLeft(2, '0')}' ==
            value;
  }

  Future<void> save(Entry entry) async {
    if (!_isValidDate(entry.date)) {
      throw ArgumentError('Invalid date: ${entry.date}');
    }
    if (entry.photo != null && photoFile(entry.photo) == null) {
      throw ArgumentError('Invalid photo name: ${entry.photo}');
    }
    final previousPhoto = (await read(entry.date))?.photo;
    final target = File('${directory.path}/${entry.date}.json');
    final temp = File('${directory.path}/${entry.date}.json.tmp');
    await temp.writeAsString(jsonEncode(entry.toJson()));
    await temp.rename(target.path);
    if (previousPhoto != null && previousPhoto != entry.photo) {
      try {
        await deletePhoto(previousPhoto);
      } catch (_) {
        // shortcut: failed cleanup leaves an orphan photo, clean later
      }
    }
  }

  Future<void> delete(String date) async {
    if (!_isValidDate(date)) throw ArgumentError('Invalid date: $date');
    final existing = await read(date);
    final file = File('${directory.path}/$date.json');
    if (await file.exists()) {
      await file.delete();
    }
    if (existing?.photo != null) {
      try {
        await deletePhoto(existing!.photo);
      } catch (_) {
        // shortcut: failed cleanup leaves an orphan photo, clean later
      }
    }
  }

  Future<File> export(Directory destination) async {
    final result = await readAll();
    final name = 'diary-export-${today()}.zip';
    final target = File('${destination.path}/$name');
    final temp = File('${destination.path}/$name.tmp');
    final encoder = ZipFileEncoder();
    encoder.create(temp.path);
    try {
      encoder.addArchiveFile(
        ArchiveFile.string(
          'entries.json',
          jsonEncode(result.entries.map((entry) => entry.toJson()).toList()),
        ),
      );
      for (final entry in result.entries) {
        final photo = entry.photo;
        if (photo == null) continue;
        final file = photoFile(photo);
        if (file == null || !await file.exists()) continue;
        await encoder.addFile(file, 'photos/$photo', ZipFileEncoder.store);
      }
      await encoder.close();
      await temp.rename(target.path);
    } catch (_) {
      try {
        await encoder.close();
      } catch (_) {}
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
    return target;
  }

  Future<Entry?> read(String date) async {
    if (!_isValidDate(date)) throw ArgumentError('Invalid date: $date');
    final file = File('${directory.path}/$date.json');
    if (!await file.exists()) return null;
    return _parse(await file.readAsString(), date);
  }

  Future<LoadResult> readAll() async {
    final entries = <Entry>[];
    final corrupted = <String>[];
    if (!await directory.exists()) return LoadResult(entries, corrupted);
    final files = directory.listSync().whereType<File>().toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    for (final file in files) {
      final name = file.uri.pathSegments.last;
      if (!name.endsWith('.json')) continue;
      final date = name.substring(0, name.length - 5);
      if (!_isValidDate(date)) continue;
      try {
        entries.add(_parse(await file.readAsString(), date));
      } catch (_) {
        corrupted.add(name);
      }
    }
    return LoadResult(entries, corrupted);
  }

  Entry _parse(String content, String date) {
    final decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Entry is not an object');
    }
    final entry = Entry.fromJson(decoded);
    if (entry.date != date) {
      throw const FormatException('Entry date does not match file name');
    }
    return entry;
  }
}
