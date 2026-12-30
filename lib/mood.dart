const List<String> moodValues = ['seneng', 'santai', 'capek', 'sedih'];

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

String moodFor({
  required String text,
  required String mood,
  required bool moodManual,
}) {
  if (moodManual && mood.isNotEmpty) return mood;
  return guessMood(text);
}
