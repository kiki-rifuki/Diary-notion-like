import 'package:diary/entry.dart';
import 'package:diary/recap.dart';
import 'package:flutter_test/flutter_test.dart';

Entry _entry(
  String date, {
  String text = '',
  String mood = '',
  String? photo,
  bool favorite = false,
}) =>
    Entry(
      date: date,
      text: text,
      mood: mood,
      photo: photo,
      favorite: favorite,
    );

void main() {
  test('January recaps the previous year', () {
    expect(recapYearFor(DateTime(2027, 1, 1)), 2026);
    expect(recapYearFor(DateTime(2027, 1, 31)), 2026);
    expect(recapYearFor(DateTime(2027, 2, 1)), 2027);
    expect(recapYearFor(DateTime(2027, 12, 31)), 2027);
  });

  test('empty entries give a safe empty recap', () {
    final recap = buildRecap(const [], 2026);

    expect(recap.year, 2026);
    expect(recap.totalEntries, 0);
    expect(recap.busiestMonth, isNull);
    expect(recap.busiestMonthCount, 0);
    expect(recap.monthCounts, List.filled(12, 0));
    expect(recap.longestStreak, 0);
    expect(recap.entryDates, isEmpty);
    expect(recap.moodCounts, {
      'seneng': 0,
      'santai': 0,
      'capek': 0,
      'sedih': 0,
    });
    expect(recap.topMood, isNull);
    expect(recap.topMoodCount, 0);
    expect(recap.topWord, isNull);
    expect(recap.topWordCount, 0);
    expect(recap.favoritePhotoEntry, isNull);
  });

  test('single entry is summarized safely', () {
    final entry = _entry('2026-03-05', text: 'Hujan turun', mood: 'sedih');
    final recap = buildRecap([entry], 2026);

    expect(recap.totalEntries, 1);
    expect(recap.busiestMonth, 3);
    expect(recap.busiestMonthCount, 1);
    expect(recap.longestStreak, 1);
    expect(recap.entryDates, {'2026-03-05'});
    expect(recap.moodCounts['sedih'], 1);
    expect(recap.moodCounts['seneng'], 0);
    expect(recap.topMood, 'sedih');
    expect(recap.topMoodCount, 1);
    expect(recap.topWord, 'hujan');
    expect(recap.topWordCount, 1);
    expect(recap.favoritePhotoEntry, isNull);
  });

  test('filters by year and picks the earliest busiest month on a tie', () {
    final entries = [
      _entry('2025-12-31'),
      _entry('2026-01-01'),
      _entry('2026-01-02'),
      _entry('2026-04-01'),
      _entry('2026-04-02'),
    ];
    final recap = buildRecap(entries, 2026);

    expect(recap.totalEntries, 4);
    expect(recap.monthCounts, [2, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0]);
    expect(recap.busiestMonth, 1);
    expect(recap.busiestMonthCount, 2);
    expect(recap.longestStreak, 2);
  });

  test('computes longest streak across a month boundary', () {
    final entries = [
      for (final date in [
        '2026-01-30',
        '2026-01-31',
        '2026-02-01',
        '2026-02-03',
        '2026-02-04',
      ])
        _entry(date),
    ];

    expect(buildRecap(entries, 2026).longestStreak, 3);
  });

  test('ignores empty and unknown moods and breaks ties by mood order', () {
    final entries = [
      _entry('2026-01-01', mood: ''),
      _entry('2026-01-02', mood: 'marah'),
      _entry('2026-01-03', mood: 'sedih'),
      _entry('2026-01-04', mood: 'seneng'),
    ];
    final recap = buildRecap(entries, 2026);

    expect(recap.topMood, 'seneng');
    expect(recap.topMoodCount, 1);
  });

  test('counts top word without stopwords and breaks ties alphabetically', () {
    final recap = buildRecap([
      _entry('2026-01-01', text: 'Aku beli kopi dan teh.'),
      _entry('2026-01-02', text: 'Kopi enak, aku minum!'),
    ], 2026);

    expect(recap.topWord, 'kopi');
    expect(recap.topWordCount, 2);

    final tie = buildRecap([
      _entry('2026-01-01', text: 'teh kopi'),
    ], 2026);
    expect(tie.topWord, 'kopi');

    final stopwordsOnly = buildRecap([
      _entry('2026-01-01', text: 'yang dan di'),
    ], 2026);
    expect(stopwordsOnly.topWord, isNull);
  });

  test('keeps normalized real dates and drops impossible dates', () {
    final recap = buildRecap([
      _entry('2026-3-5', mood: 'seneng'),
      _entry('2026-02-31', mood: 'sedih'),
      _entry('2026-02-29', mood: 'sedih'),
      _entry('2025-02-28', mood: 'sedih'),
    ], 2026);

    expect(recap.entryDates, {'2026-03-05'});
    expect(recap.totalEntries, 1);
    expect(recap.moodCounts['seneng'], 1);
    expect(recap.moodCounts['sedih'], 0);
  });

  test('picks the latest favorite entry that has a photo', () {
    final entries = [
      _entry('2026-01-01', photo: 'a.jpg'),
      _entry('2026-01-02', photo: 'b.jpg', favorite: true),
      _entry('2026-02-01', favorite: true),
      _entry('2026-03-01', photo: 'c.jpg', favorite: true),
      _entry('2025-12-31', photo: 'old.jpg', favorite: true),
    ];
    final recap = buildRecap(entries, 2026);

    expect(recap.favoritePhotoEntry?.date, '2026-03-01');
    expect(recap.favoritePhotoEntry?.photo, 'c.jpg');
  });
}
