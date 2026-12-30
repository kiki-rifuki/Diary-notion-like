import 'dart:math' as math;

import 'entry.dart';

const List<String> moodValues = ['seneng', 'santai', 'capek', 'sedih'];
const int naiveBayesMinManualEntries = 20;
const int naiveBayesMinMoods = 2;

const Map<String, List<String>> _moodKeywords = {
  'seneng': [
    'senang',
    'seneng',
    'bahagia',
    'gembira',
    'suka',
    'cinta',
    'ketawa',
    'tertawa',
    'tawa',
    'senyum',
    'tersenyum',
    'hore',
    'seru',
    'asik',
    'asyik',
    'lega',
    'menang',
    'berhasil',
  ],
  'santai': [
    'santai',
    'tenang',
    'damai',
    'nyaman',
    'adem',
    'sejuk',
    'rileks',
    'relax',
    'libur',
    'liburan',
    'rehat',
    'istirahat',
  ],
  'capek': [
    'capek',
    'cape',
    'lelah',
    'letih',
    'lemas',
    'penat',
    'pusing',
    'stres',
    'suntuk',
    'bosan',
    'jenuh',
    'ngantuk',
    'mengantuk',
    'sibuk',
  ],
  'sedih': [
    'sedih',
    'nangis',
    'menangis',
    'tangis',
    'kecewa',
    'murung',
    'hancur',
    'patah',
    'sepi',
    'kesepian',
    'galau',
    'susah',
    'duka',
    'hampa',
  ],
};

String _squashRepeats(String token) =>
    token.replaceAllMapped(RegExp(r'(.)\1+'), (match) => match[1]!);

String? _moodOf(String token) {
  for (final entry in _moodKeywords.entries) {
    if (entry.value.contains(token)) return entry.key;
  }
  return null;
}

String guessMood(String text) {
  final tokens = text.toLowerCase().split(RegExp(r'[^a-z0-9]+'));
  final scores = <String, int>{};
  String? last;
  var skipNext = false;
  for (var i = 0; i < tokens.length; i++) {
    final rawToken = tokens[i];
    if (rawToken.isEmpty) continue;
    final token = _squashRepeats(rawToken);
    if (skipNext) {
      skipNext = false;
      continue;
    }
    if (token == 'gak' || token == 'tidak' || token == 'bukan') {
      skipNext = true;
      continue;
    }
    final mood = _moodOf(token);
    if (mood == null) continue;
    var score = (scores[mood] ?? 0) + 1;
    if (i + 1 < tokens.length && _squashRepeats(tokens[i + 1]) == 'banget') {
      score++;
    }
    scores[mood] = score;
    last = mood;
  }
  var best = '';
  var bestScore = 0;
  for (final mood in moodValues) {
    final score = scores[mood] ?? 0;
    if (score > bestScore || (score == bestScore && score > 0 && mood == last)) {
      best = mood;
      bestScore = score;
    }
  }
  return best;
}

List<String> _bayesTokens(String text) {
  final tokens = <String>[];
  var skipNext = false;
  for (final raw in text.toLowerCase().split(RegExp(r'[^a-z0-9]+'))) {
    if (raw.isEmpty) continue;
    final token = _squashRepeats(raw);
    if (skipNext) {
      skipNext = false;
      continue;
    }
    if (token == 'gak' || token == 'tidak' || token == 'bukan') {
      skipNext = true;
      continue;
    }
    tokens.add(token);
  }
  return tokens;
}

class NaiveBayesMood {
  NaiveBayesMood._({
    required bool ready,
    required int total,
    required Map<String, int> moodCounts,
    required Map<String, int> tokenTotals,
    required Map<String, Map<String, int>> tokenCounts,
    required Set<String> vocabulary,
  })  : _ready = ready,
        _total = total,
        _moodCounts = moodCounts,
        _tokenTotals = tokenTotals,
        _tokenCounts = tokenCounts,
        _vocabulary = vocabulary;

  factory NaiveBayesMood.train(Iterable<Entry> entries) {
    final moodCounts = <String, int>{
      for (final mood in moodValues) mood: 0,
    };
    final tokenTotals = <String, int>{
      for (final mood in moodValues) mood: 0,
    };
    final tokenCounts = <String, Map<String, int>>{
      for (final mood in moodValues) mood: <String, int>{},
    };
    final vocabulary = <String>{};
    var total = 0;
    for (final entry in entries) {
      final mood = entry.mood;
      if (!entry.moodManual || !moodValues.contains(mood)) continue;
      total++;
      moodCounts[mood] = moodCounts[mood]! + 1;
      for (final token in _bayesTokens(entry.text)) {
        tokenCounts[mood]![token] = (tokenCounts[mood]![token] ?? 0) + 1;
        tokenTotals[mood] = tokenTotals[mood]! + 1;
        vocabulary.add(token);
      }
    }
    final moodsWithData =
        moodCounts.values.where((count) => count > 0).length;
    final ready = total >= naiveBayesMinManualEntries &&
        moodsWithData >= naiveBayesMinMoods;
    return NaiveBayesMood._(
      ready: ready,
      total: total,
      moodCounts: moodCounts,
      tokenTotals: tokenTotals,
      tokenCounts: tokenCounts,
      vocabulary: vocabulary,
    );
  }

  final bool _ready;
  final int _total;
  final Map<String, int> _moodCounts;
  final Map<String, int> _tokenTotals;
  final Map<String, Map<String, int>> _tokenCounts;
  final Set<String> _vocabulary;

  String guess(String text) {
    if (!_ready) return '';
    final tokens = _bayesTokens(text)
        .where(_vocabulary.contains)
        .toList(growable: false);
    if (tokens.isEmpty) return '';
    var best = '';
    var bestScore = double.negativeInfinity;
    for (final mood in moodValues) {
      final classCount = _moodCounts[mood]!;
      if (classCount == 0) continue;
      var score = math.log(classCount / _total);
      final classTokens = _tokenTotals[mood]!;
      for (final token in tokens) {
        final count = _tokenCounts[mood]![token] ?? 0;
        score += math.log((count + 1) / (classTokens + _vocabulary.length));
      }
      if (score > bestScore) {
        bestScore = score;
        best = mood;
      }
    }
    return best;
  }
}

String moodFor({
  required String text,
  required String mood,
  required bool moodManual,
  NaiveBayesMood? model,
}) {
  if (moodManual && mood.isNotEmpty) return mood;
  final predicted = model?.guess(text) ?? '';
  if (predicted.isNotEmpty) return predicted;
  return guessMood(text);
}
