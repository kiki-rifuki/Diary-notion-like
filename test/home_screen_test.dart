import 'dart:io';

import 'package:diary/entry.dart';
import 'package:diary/entry_store.dart';
import 'package:diary/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore extends EntryStore {
  _MemoryStore([Iterable<Entry> entries = const []]) : super(Directory('')) {
    for (final entry in entries) {
      this.entries[entry.date] = entry;
    }
  }

  final Map<String, Entry> entries = {};

  @override
  Future<LoadResult> readAll() async {
    final list = entries.values.toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return LoadResult(list, const []);
  }

  @override
  Future<Entry?> read(String date) async => entries[date];

  @override
  Future<void> save(Entry entry) async {
    entries[entry.date] = entry;
  }

  @override
  Future<void> delete(String date) async {
    entries.remove(date);
  }
}

String _date(int offsetDays) {
  final now = DateTime.now();
  final date =
      DateTime(now.year, now.month, now.day).add(Duration(days: offsetDays));
  return '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';
}

Widget _app(Widget child) => MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(430, 900),
          disableAnimations: true,
        ),
        child: child,
      ),
    );

void main() {
  testWidgets('home follows day button rules and keeps all actions',
      (tester) async {
    final today = _date(0);
    final past = _date(-2);
    final store = _MemoryStore([
      Entry(date: past, text: 'Catatan lama', mood: 'santai', moodManual: true),
    ]);
    await tester.pumpWidget(_app(HomeScreen(store: store)));
    await tester.pumpAndSettle();

    IconButton iconButton(String tooltip) => tester.widget<IconButton>(
          find.ancestor(
            of: find.byTooltip(tooltip),
            matching: find.byType(IconButton),
          ),
        );
    FilledButton cerita() => tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Cerita'),
        );

    expect(today, isNotEmpty);
    expect(find.text('Rekap'), findsOneWidget);
    expect(find.byTooltip('Bagikan export'), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('Belum ada cerita.'), findsOneWidget);
    expect(iconButton('Tambah foto').onPressed, isNotNull);
    expect(cerita().onPressed, isNotNull);
    expect(iconButton('Tandai favorit').onPressed, isNull);
    expect(iconButton('Hapus catatan').onPressed, isNull);

    await tester.drag(find.byType(PageView), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(cerita().onPressed, isNull);
    expect(iconButton('Tambah foto').onPressed, isNull);
    expect(iconButton('Tandai favorit').onPressed, isNull);
    expect(iconButton('Hapus catatan').onPressed, isNull);

    await tester.drag(find.byType(PageView), const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Catatan lama'), findsOneWidget);
    expect(cerita().onPressed, isNotNull);
    expect(iconButton('Tambah foto').onPressed, isNotNull);
    expect(iconButton('Tandai favorit').onPressed, isNotNull);
    expect(iconButton('Hapus catatan').onPressed, isNotNull);
  });

  testWidgets('home background follows mood', (tester) async {
    final today = _date(0);
    final store = _MemoryStore([
      Entry(date: today, text: 'Seru', mood: 'seneng', moodManual: true),
    ]);
    await tester.pumpWidget(_app(HomeScreen(store: store)));
    await tester.pumpAndSettle();

    final box = tester.widget<AnimatedContainer>(
      find.byKey(const Key('day-background')),
    );
    expect((box.decoration as BoxDecoration).color, const Color(0xFFFFC531));
  });
}
