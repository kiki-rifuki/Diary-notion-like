import 'dart:convert';
import 'dart:io';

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

  EntryStore(this.directory);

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
    final target = File('${directory.path}/${entry.date}.json');
    final temp = File('${directory.path}/${entry.date}.json.tmp');
    await temp.writeAsString(jsonEncode(entry.toJson()));
    await temp.rename(target.path);
  }

  Future<void> delete(String date) async {
    if (!_isValidDate(date)) throw ArgumentError('Invalid date: $date');
    final file = File('${directory.path}/$date.json');
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<File> export(Directory destination) async {
    final result = await readAll();
    final name = 'diary-export-${today()}.json';
    final target = File('${destination.path}/$name');
    final temp = File('${destination.path}/$name.tmp');
    await temp.writeAsString(
      jsonEncode(result.entries.map((entry) => entry.toJson()).toList()),
    );
    await temp.rename(target.path);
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
