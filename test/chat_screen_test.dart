import 'dart:io';

import 'package:diary/entry.dart';
import 'package:diary/entry_store.dart';
import 'package:diary/main.dart';
import 'package:diary/mood.dart';
import 'package:diary/reply.dart';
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

void main() {
  testWidgets('chat appends lines, reverses list, and replies',
      (tester) async {
    final store = _MemoryStore();
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          store: store,
          date: '2026-03-05',
          model: NaiveBayesMood.train(const []),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<ListView>(find.byType(ListView)).reverse, isTrue);
    expect(find.text('Hari ini gimana?'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'ngopi santai');
    await tester.tap(find.text('Kirim'));
    await tester.pump();
    expect(store.entries['2026-03-05']?.text, 'ngopi santai');
    expect(find.text('ngopi santai'), findsOneWidget);

    final beforeReply = tester.widgetList(find.byType(Text)).length;
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      tester.widgetList(find.byType(Text)).length,
      greaterThan(beforeReply),
    );
    expect(store.entries['2026-03-05']?.text, 'ngopi santai');

    await tester.enterText(find.byType(TextField), 'hujan lagi');
    await tester.tap(find.text('Kirim'));
    await tester.pump();
    expect(store.entries['2026-03-05']?.text, 'ngopi santai\nhujan lagi');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
  });

  testWidgets('crisis reply keeps the rest of the chat session safe',
      (tester) async {
    final store = _MemoryStore();
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          store: store,
          date: '2026-03-05',
          model: NaiveBayesMood.train(const []),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'pengen mati');
    await tester.tap(find.text('Kirim'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'senang banget');
    await tester.tap(find.text('Kirim'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.text(crisisReply), findsNWidgets(2));
    expect(store.entries['2026-03-05']?.text, 'pengen mati\nsenang banget');
    await tester.pumpAndSettle();
  });

  testWidgets('long press edits and deletes own lines, keeps photo entry',
      (tester) async {
    const date = '2026-03-05';
    final store = _MemoryStore();
    store.entries[date] = const Entry(
      date: date,
      text: 'baris satu\nbaris dua',
      mood: 'santai',
      moodManual: true,
      photo: 'foto.jpg',
      favorite: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          store: store,
          date: date,
          initial: store.entries[date],
          model: NaiveBayesMood.train(const []),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.text('baris satu'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Hapus'), findsOneWidget);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'baris satu baru',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(store.entries[date]?.text, 'baris satu baru\nbaris dua');
    expect(store.entries[date]?.photo, 'foto.jpg');

    for (final text in ['baris satu baru', 'baris dua']) {
      await tester.longPress(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();
    }
    expect(store.entries[date], isNotNull);
    expect(store.entries[date]?.text, '');
    expect(store.entries[date]?.photo, 'foto.jpg');
    expect(store.entries[date]?.favorite, isTrue);
  });

  testWidgets('deleting last line without photo removes entry',
      (tester) async {
    const date = '2026-03-06';
    final store = _MemoryStore();
    store.entries[date] = const Entry(
      date: date,
      text: 'sendiri',
      mood: 'sedih',
      moodManual: true,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          store: store,
          date: date,
          initial: store.entries[date],
          model: NaiveBayesMood.train(const []),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.longPress(find.text('sendiri'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(store.entries[date], isNull);
  });
}
