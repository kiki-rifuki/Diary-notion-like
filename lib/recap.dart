import 'entry.dart';
import 'mood.dart';

const Set<String> _stopwords = {
  'yang',
  'dan',
  'di',
  'ke',
  'dari',
  'untuk',
  'aku',
  'saya',
  'kamu',
  'ini',
  'itu',
  'ada',
  'akan',
  'sudah',
  'telah',
  'dengan',
  'pada',
  'dalam',
  'tidak',
  'gak',
  'bukan',
  'juga',
  'karena',
  'jadi',
  'atau',
  'tapi',
  'tetapi',
  'si',
  'sang',
  'para',
  'pun',
  'lah',
  'kah',
  'the',
  'a',
  'an',
  'i',
  'to',
  'of',
  'in',
  'on',
  'is',
  'it',
  'my',
  'me',
  'we',
  'you',
  'and',
  'or',
  'for',
  'with',
  'udah',
  'belum',
  'masih',
  'lagi',
  'sama',
  'buat',
  'bisa',
  'mau',
  'ingin',
  'harus',
  'kalau',
  'kalo',
  'saat',
  'waktu',
  'seperti',
  'oleh',
  'atas',
  'bawah',
  'sini',
  'situ',
  'sana',
  'mana',
  'apa',
  'siapa',
  'kapan',
  'bagaimana',
  'kenapa',
  'mengapa',
};

int recapYearFor(DateTime now) => now.month == 1 ? now.year - 1 : now.year;

class Recap {
  const Recap({
    required this.year,
    required this.totalEntries,
    required this.busiestMonth,
    required this.busiestMonthCount,
    required this.monthCounts,
    required this.longestStreak,
    required this.entryDates,
    required this.moodCounts,
    required this.topMood,
    required this.topMoodCount,
    required this.topWord,
    required this.topWordCount,
    required this.favoritePhotoEntry,
  });

  final int year;
  final int totalEntries;
  final int? busiestMonth;
  final int busiestMonthCount;
  final List<int> monthCounts;
  final int longestStreak;
  final Set<String> entryDates;
  final Map<String, int> moodCounts;
  final String? topMood;
  final int topMoodCount;
  final String? topWord;
  final int topWordCount;
  final Entry? favoritePhotoEntry;

  bool get isEmpty => totalEntries == 0;
}

Recap buildRecap(Iterable<Entry> entries, int year) {
  final yearEntries = <Entry>[];
  final dates = <String, DateTime>{};
  final entryDates = <String>{};
  final monthCounts = List<int>.filled(12, 0);
  final moodCounts = <String, int>{
    for (final mood in moodValues) mood: 0,
  };
  final wordCounts = <String, int>{};
  Entry? favoritePhoto;

  for (final entry in entries) {
    final date = _parseDate(entry.date);
    if (date == null || date.year != year) continue;
    yearEntries.add(entry);
    dates[entry.date] = date;
    entryDates.add(_iso(date));
    monthCounts[date.month - 1] = monthCounts[date.month - 1] + 1;
    if (moodValues.contains(entry.mood)) {
      moodCounts[entry.mood] = (moodCounts[entry.mood] ?? 0) + 1;
    }
    for (final word in _words(entry.text)) {
      wordCounts[word] = (wordCounts[word] ?? 0) + 1;
    }
    if (entry.favorite && entry.photo != null && entry.photo!.isNotEmpty) {
      if (favoritePhoto == null ||
          entry.date.compareTo(favoritePhoto.date) > 0) {
        favoritePhoto = entry;
      }
    }
  }

  int? busiestMonth;
  var busiestMonthCount = 0;
  for (var i = 0; i < monthCounts.length; i++) {
    if (monthCounts[i] > busiestMonthCount) {
      busiestMonth = i + 1;
      busiestMonthCount = monthCounts[i];
    }
  }

  final sortedDates = dates.values.toList()..sort();
  var longestStreak = 0;
  var currentStreak = 0;
  DateTime? previous;
  for (final date in sortedDates) {
    if (previous != null && date.difference(previous).inDays == 1) {
      currentStreak++;
    } else {
      currentStreak = 1;
    }
    if (currentStreak > longestStreak) longestStreak = currentStreak;
    previous = date;
  }

  String? topMood;
  var topMoodCount = 0;
  for (final mood in moodValues) {
    final count = moodCounts[mood] ?? 0;
    if (count > topMoodCount) {
      topMood = mood;
      topMoodCount = count;
    }
  }

  String? topWord;
  var topWordCount = 0;
  for (final entry in wordCounts.entries) {
    if (entry.value > topWordCount ||
        (entry.value == topWordCount &&
            (topWord == null || entry.key.compareTo(topWord) < 0))) {
      topWord = entry.key;
      topWordCount = entry.value;
    }
  }

  return Recap(
    year: year,
    totalEntries: yearEntries.length,
    busiestMonth: busiestMonth,
    busiestMonthCount: busiestMonthCount,
    monthCounts: List<int>.unmodifiable(monthCounts),
    longestStreak: longestStreak,
    entryDates: Set<String>.unmodifiable(entryDates),
    moodCounts: Map<String, int>.unmodifiable(moodCounts),
    topMood: topMood,
    topMoodCount: topMoodCount,
    topWord: topWord,
    topWordCount: topWordCount,
    favoritePhotoEntry: favoritePhoto,
  );
}

String _iso(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

DateTime? _parseDate(String value) {
  final parts = value.split('-');
  if (parts.length != 3) return null;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null) return null;
  final date = DateTime.utc(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return null;
  }
  return date;
}

Iterable<String> _words(String text) sync* {
  for (final raw in text.toLowerCase().split(RegExp(r'[^a-z0-9]+'))) {
    if (raw.isEmpty || _stopwords.contains(raw)) continue;
    yield raw;
  }
}
