import 'dart:io';

import 'package:diary/entry.dart';
import 'package:diary/entry_store.dart';
import 'package:diary/main.dart';
import 'package:diary/recap.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: child,
      ),
    );

void main() {
  testWidgets('recap story shows an empty state safely', (tester) async {
    final dir = await Directory.systemTemp.createTemp('diary_recap_empty');
    addTearDown(() => dir.delete(recursive: true));
    final store = EntryStore(dir);

    await tester.pumpWidget(
      _app(
        RecapStoryScreen(
          store: store,
          recap: buildRecap(const [], 2026),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Belum ada catatan di 2026'), findsOneWidget);
    expect(find.byTooltip('Tutup rekap'), findsOneWidget);
  });

  testWidgets('recap story advances on tap with reduced motion',
      (tester) async {
    final dir = await Directory.systemTemp.createTemp('diary_recap_tap');
    addTearDown(() => dir.delete(recursive: true));
    final store = EntryStore(dir);
    const entry = Entry(
      date: '2026-03-05',
      text: 'Hujan turun',
      mood: 'sedih',
      moodManual: true,
    );

    await tester.pumpWidget(
      _app(
        RecapStoryScreen(
          store: store,
          recap: buildRecap(const [entry], 2026),
        ),
      ),
    );
    await tester.pump();

    final before = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value;
    expect(find.text('Rekap 2026'), findsOneWidget);

    await tester.tap(find.text('Rekap 2026'));
    await tester.pumpAndSettle();

    expect(find.text('Bulan teramai'), findsOneWidget);
    final after = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value;
    expect(after, greaterThan(before!));
  });
}
