import 'dart:convert';
import 'dart:io';

import 'package:diary/entry.dart';
import 'package:diary/entry_store.dart';
import 'package:diary/main.dart';
import 'package:diary/recap.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(
  Widget child, {
  bool disableAnimations = true,
  bool accessibleNavigation = false,
}) {
  return MaterialApp(
    builder: (context, navigator) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: disableAnimations,
        accessibleNavigation: accessibleNavigation,
      ),
      child: navigator!,
    ),
    home: child,
  );
}

double _progress(WidgetTester tester) => tester
    .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
    .value!;

List<Entry> _fourEntries() => [
      for (var day = 1; day <= 4; day++)
        Entry(
          date: '2026-03-0$day',
          text: 'Kopi enak',
          mood: 'seneng',
          moodManual: true,
        ),
    ];

void main() {
  testWidgets('recap story shows an empty state safely without a timer',
      (tester) async {
    final store = EntryStore(Directory(''));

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
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('Belum ada catatan di 2026'), findsOneWidget);
  });

  testWidgets('reduced motion stays manual and tap left goes back',
      (tester) async {
    final store = EntryStore(Directory(''));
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

    expect(find.text('REKAP 2026'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('REKAP 2026'), findsOneWidget);
    expect(_progress(tester), 1);

    await tester.tapAt(const Offset(700, 300));
    await tester.pumpAndSettle();
    expect(find.text('Rekap singkat'), findsOneWidget);

    await tester.tapAt(const Offset(80, 300));
    await tester.pumpAndSettle();
    expect(find.text('REKAP 2026'), findsOneWidget);
  });

  testWidgets('accessible navigation disables auto advance', (tester) async {
    final store = EntryStore(Directory(''));

    await tester.pumpWidget(
      _app(
        RecapStoryScreen(
          store: store,
          recap: buildRecap(_fourEntries(), 2026),
        ),
        disableAnimations: false,
        accessibleNavigation: true,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('REKAP 2026'), findsOneWidget);
    expect(_progress(tester), 1);

    await tester.tapAt(const Offset(700, 300));
    await tester.pumpAndSettle();
    expect(find.text('Bulan teramai'), findsOneWidget);
  });

  testWidgets('auto advance pauses while held and hold is not a tap',
      (tester) async {
    final store = EntryStore(Directory(''));

    await tester.pumpWidget(
      _app(
        RecapStoryScreen(
          store: store,
          recap: buildRecap(_fourEntries(), 2026),
        ),
        disableAnimations: false,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final beforeHold = _progress(tester);
    expect(beforeHold, greaterThan(0.25));
    expect(beforeHold, lessThan(0.45));

    final gesture = await tester.startGesture(const Offset(400, 300));
    await tester.pump();
    final pausedAt = _progress(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(_progress(tester), closeTo(pausedAt, 0.001));
    expect(find.text('REKAP 2026'), findsOneWidget);

    await gesture.up();
    await tester.pump();
    expect(find.text('REKAP 2026'), findsOneWidget);
    expect(_progress(tester), closeTo(pausedAt, 0.001));

    await tester.pump(const Duration(seconds: 1));
    expect(_progress(tester), greaterThan(pausedAt));
    expect(find.text('REKAP 2026'), findsOneWidget);
  });

  testWidgets('auto advance runs every 6 seconds and stops at the poster',
      (tester) async {
    final store = EntryStore(Directory(''));

    await tester.pumpWidget(
      _app(
        RecapStoryScreen(
          store: store,
          recap: buildRecap(_fourEntries(), 2026),
        ),
        disableAnimations: false,
      ),
    );
    await tester.pump();

    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
    }
    expect(find.text('POSTER TAHUNAN'), findsOneWidget);
    expect(_progress(tester), 1);

    await tester.pump(const Duration(seconds: 8));
    expect(find.text('POSTER TAHUNAN'), findsOneWidget);
    expect(_progress(tester), 1);
  });

  testWidgets('small data merges month, mood, and word into one compact slide',
      (tester) async {
    final store = EntryStore(Directory(''));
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

    await tester.tapAt(const Offset(700, 300));
    await tester.pumpAndSettle();
    expect(find.text('Rekap singkat'), findsOneWidget);
    final compactOnes = tester.widgetList<Text>(find.text('1'));
    expect(compactOnes, isNotEmpty);
    for (final text in compactOnes) {
      expect(text.style?.fontSize ?? 0, lessThan(40));
    }

    await tester.tapAt(const Offset(700, 300));
    await tester.pumpAndSettle();
    expect(find.text('POSTER TAHUNAN'), findsOneWidget);
    expect(find.text('Rekap singkat'), findsNothing);
  });

  testWidgets('day grid skips impossible dates and fits a small screen',
      (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = EntryStore(Directory(''));
    const entry = Entry(date: '2026-02-28', text: 'Hujan', mood: 'sedih');

    await tester.pumpWidget(
      _app(
        RecapStoryScreen(
          store: store,
          recap: buildRecap(const [entry], 2026),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);

    expect(find.byKey(const ValueKey('recap-day-2026-02-28')), findsOneWidget);
    expect(find.byKey(const ValueKey('recap-day-2026-02-31')), findsNothing);
    expect(find.byKey(const ValueKey('recap-day-2026-02-29')), findsNothing);
    expect(find.byKey(const ValueKey('recap-day-2026-04-31')), findsNothing);
    expect(find.byKey(const ValueKey('recap-day-2026-03-05')), findsOneWidget);

    final corner = tester.getRect(
      find.byKey(const ValueKey('recap-day-2026-12-31')),
    );
    expect(corner.left, greaterThanOrEqualTo(0));
    expect(corner.right, lessThanOrEqualTo(320));
    expect(corner.bottom, lessThanOrEqualTo(480));
    expect(tester.takeException(), isNull);
  });

  testWidgets('favorite photo opens the viewer through Hero navigation',
      (tester) async {
    final dir = await Directory.systemTemp.createTemp('recap-photo');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    final photos = Directory('${dir.path}/photos');
    await photos.create(recursive: true);
    await File('${photos.path}/fav.png').writeAsBytes(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
        '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    final store = EntryStore(dir);
    const entry = Entry(
      date: '2026-03-05',
      text: 'Hujan turun',
      mood: 'sedih',
      photo: 'fav.png',
      favorite: true,
    );

    await tester.pumpWidget(
      _app(
        RecapStoryScreen(
          store: store,
          recap: buildRecap(const [entry], 2026),
        ),
        disableAnimations: false,
        accessibleNavigation: true,
      ),
    );
    await tester.pump();
    await tester.tapAt(const Offset(700, 300));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(700, 300));
    await tester.pumpAndSettle();
    expect(find.text('Foto favorit'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('recap-photo')));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewerScreen), findsOneWidget);
    expect(find.byType(Hero), findsWidgets);
  });
}
