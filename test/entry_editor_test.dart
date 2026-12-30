import 'dart:io';

import 'package:diary/entry.dart';
import 'package:diary/entry_store.dart';
import 'package:diary/main.dart';
import 'package:diary/mood.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryStore extends EntryStore {
  _MemoryStore() : super(Directory(''));

  final Map<String, Entry> entries = {};

  @override
  Future<Entry?> read(String date) async => entries[date];

  @override
  Future<void> save(Entry entry) async {
    entries[entry.date] = entry;
  }
}

void main() {
  testWidgets('favorite button toggles and autosaves', (tester) async {
    final store = _MemoryStore();
    const date = '2026-03-05';

    await tester.pumpWidget(
      MaterialApp(
        home: EntryEditorScreen(
          store: store,
          date: date,
          model: NaiveBayesMood.train(const []),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Kopi');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();

    await tester.tap(find.byTooltip('Tandai favorit'));
    await tester.pump();
    expect(find.byTooltip('Hapus dari favorit'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(store.entries[date]?.favorite, isTrue);

    await tester.tap(find.byTooltip('Hapus dari favorit'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(store.entries[date]?.favorite, isFalse);
  });
}
