import 'dart:math' as math;

import 'mood.dart';

const String crisisReply =
    'Gw turut prihatin lu lagi berat banget. Kalau lu dalam bahaya atau '
    'berpikir buat nyakitin diri, sekarang hubungi 112 atau layanan darurat '
    'setempat, dan cari orang yang lu percaya atau tenaga kesehatan. '
    'Lu sekarang lagi di mana, ada orang di dekat lu?';

const List<String> _crisisPhrases = [
  'bunuh diri',
  'ingin mati',
  'pengen mati',
  'pingin mati',
  'pengen ilang aja',
  'mau mati',
  'menyakiti diri',
  'nyakitin diri',
  'melukai diri',
  'self harm',
  'mengakhiri hidup',
  'akhiri hidup',
  'gak kuat hidup',
  'tidak kuat hidup',
  'gak mau hidup',
  'ga mau hidup',
  'nggak mau hidup',
  'tidak ingin hidup',
  'gak sanggup hidup',
];

const Map<String, List<String>> _topicKeywords = {
  'kerja': [
    'kerja',
    'kerjaan',
    'pekerjaan',
    'kantor',
    'rapat',
    'bos',
    'atasan',
    'lembur',
    'deadline',
    'proyek',
    'meeting',
    'gaji',
    'resign',
  ],
  'belajar': [
    'belajar',
    'kuliah',
    'sekolah',
    'kelas',
    'ujian',
    'tugas',
    'dosen',
    'guru',
    'skripsi',
    'pr',
  ],
  'cinta': [
    'pacar',
    'pacaran',
    'gebetan',
    'putus',
    'mantan',
    'ditolak',
    'jadian',
    'kekasih',
  ],
  'keluarga': [
    'keluarga',
    'ibu',
    'mama',
    'ayah',
    'papa',
    'adik',
    'kakak',
    'orang tua',
    'nenek',
    'kakek',
  ],
  'teman': [
    'teman',
    'temen',
    'sahabat',
    'circle',
    'tongkrongan',
  ],
  'kesehatan': [
    'sakit',
    'demam',
    'batuk',
    'pilek',
    'obat',
    'dokter',
    'rumah sakit',
    'tidur',
    'ngantuk',
    'insomnia',
  ],
  'hiburan': [
    'film',
    'lagu',
    'musik',
    'game',
    'buku',
    'baca',
    'liburan',
    'jalan-jalan',
    'konser',
    'olahraga',
    'lari',
  ],
  'makanan': [
    'makan',
    'masak',
    'kopi',
    'teh',
    'lapar',
    'nasi',
    'kue',
    'jajan',
    'warung',
    'resto',
  ],
  'cuaca': [
    'hujan',
    'panas',
    'gerimis',
    'banjir',
    'mendung',
    'angin',
    'cuaca',
  ],
};

const Map<String, List<String>> _generalReplies = {
  'seneng': [
    'Wah, lu lagi seneng ya? Ada apa tuh?',
    'Kelihatannya lagi happy nih? Apa yang bikin gitu?',
    'Lagi banyak hal seru ya? Gw mau denger.',
    'Apa nih yang bikin mood lu bagus hari ini?',
    'Lagi seneng banget ya? Ceritain ke gw dong?',
    'Hari ini ada momen seru apa? Gw penasaran.',
  ],
  'santai': [
    'Lagi santai ya? Lagi ngapain tuh?',
    'Suasananya adem nih? Lu lagi di mana sekarang?',
    'Lagi pengen slow down ya? Cerita dong?',
    'Hari ini terasa ringan ya? Ada apa tuh?',
    'Lagi santai ngapain? Gw dengerin nih?',
    'Lagi pengen tenang ya? Sekarang lagi ngapain?',
  ],
  'capek': [
    'Lu lagi capek ya? Bagian mana yang paling bikin terkuras?',
    'Lagi berat banget ya hari ini? Mau cerita?',
    'Energi lu lagi habis ya? Dari tadi ngapain aja?',
    'Lagi banyak yang dikerjain ya? Gimana rasanya sekarang?',
    'Lu kelihatan capek banget? Ada apa tuh?',
    'Lagi pengen istirahat ya? Dari tadi ngapain aja?',
  ],
  'sedih': [
    'Lu lagi sedih ya? Mau cerita apa yang bikin gitu?',
    'Hati lu lagi berat ya? Mau cerita ke gw?',
    'Ada yang bikin lu kecewa? Cerita dong ke gw?',
    'Lagi ngerasa down ya? Sekarang lu lagi di mana?',
    'Apa yang lagi bikin lu sedih? Gw penasaran.',
    'Lu lagi ngerasa sendu ya? Mau cerita ke gw?',
  ],
  '': [
    'Lagi ada apa tuh?',
    'Hari lu gimana? Ada yang mau lu ceritain?',
    'Sekarang lu lagi pengen cerita soal apa?',
    'Ada kejadian apa hari ini? Gw penasaran.',
    'Lagi kepikiran sesuatu ya? Mau cerita ke gw?',
    'Gimana kabar lu sekarang? Ada yang lagi dirasain?',
  ],
};

const Map<String, Map<String, String>> _topicReplies = {
  'kerja': {
    'seneng': 'Kerjaan lu lagi seru ya? Ada apa tuh?',
    'santai': 'Lagi santai di kerjaan ya? Lagi ngapain tuh?',
    'capek': 'Lagi banyak kerjaan ya? Bagian mana yang paling bikin lu capek?',
    'sedih': 'Ada masalah di kerjaan ya? Mau cerita ke gw?',
    '': 'Gimana ceritanya soal kerjaan lu hari ini?',
  },
  'belajar': {
    'seneng': 'Belajarnya lagi seru ya? Ada apa tuh?',
    'santai': 'Lagi santai belajar ya? Lagi bahas apa tuh?',
    'capek': 'Belajarnya lagi berat ya? Gimana rasanya sekarang?',
    'sedih': 'Ada yang bikin lu kecewa soal belajar? Mau cerita?',
    '': 'Lagi ada cerita apa soal belajar atau kampus?',
  },
  'cinta': {
    'seneng': 'Ada yang bikin hati lu berbunga-bunga ya? Cerita dong?',
    'santai': 'Lagi cerita soal hubungan ya? Gimana tuh sekarang?',
    'capek': 'Soal hubungan lagi bikin capek hati ya? Mau cerita?',
    'sedih': 'Hati lu lagi perih ya? Mau cerita kejadiannya?',
    '': 'Lagi ada cerita apa soal hubungan atau gebetan?',
  },
  'keluarga': {
    'seneng': 'Ada momen seru sama keluarga ya? Ceritain dong?',
    'santai': 'Lagi adem sama keluarga ya? Lagi ngapain tuh?',
    'capek': 'Soal keluarga lagi bikin lu capek hati ya? Mau cerita?',
    'sedih': 'Ada masalah di keluarga ya? Mau cerita ke gw?',
    '': 'Gimana ceritanya soal keluarga lu?',
  },
  'teman': {
    'seneng': 'Seru banget sama temen-temen ya? Ada kejadian apa?',
    'santai': 'Lagi nongkrong atau cerita soal temen ya? Gimana tuh?',
    'capek': 'Ada drama sama temen ya? Mau cerita?',
    'sedih': 'Lagi ada masalah sama temen ya? Cerita dong?',
    '': 'Lagi ada cerita apa soal temen-temen lu?',
  },
  'kesehatan': {
    'seneng': 'Ada kabar baik soal kesehatan ya? Cerita dong?',
    'santai': 'Lagi santai ya? Gimana kondisi lu sekarang?',
    'capek': 'Badan lu lagi nggak enak ya? Sekarang gimana kondisinya?',
    'sedih': 'Lagi ngerasa nggak enak badan atau hati ya? Mau cerita?',
    '': 'Gimana kondisi kesehatan lu sekarang? Ada keluhan?',
  },
  'hiburan': {
    'seneng': 'Lagi seneng banget sama hiburan itu ya? Ada apa tuh?',
    'santai': 'Lagi santai nonton atau dengerin sesuatu ya? Lagi apa tuh?',
    'capek': 'Lagi nyari hiburan buat ngisi tenaga ya? Mau nonton atau '
        'dengerin apa?',
    'sedih': 'Lagi pengen hiburan ya? Ada yang lagi lu ikutin?',
    '': 'Lagi suka hiburan apa belakangan ini?',
  },
  'makanan': {
    'seneng': 'Lagi seneng sama makanan apa tuh? Cerita dong?',
    'santai': 'Lagi santai sambil ngopi atau ngemil ya? Enak nggak?',
    'capek': 'Lagi gimana selera makan lu? Udah makan belum?',
    'sedih': 'Lagi pengen makanan tertentu ya? Apa tuh?',
    '': 'Lagi makan apa atau pengen makan apa nih?',
  },
  'cuaca': {
    'seneng': 'Cuacanya bikin suasana seru ya? Lagi ngapain tuh?',
    'santai': 'Cuaca kayak gini bikin lu santai ya? Lagi di mana?',
    'capek': 'Cuaca kayak gini bikin makin capek ya? Gimana hari lu?',
    'sedih': 'Hujan dan suasana gelap bikin lu makin sendu ya? '
        'Lagi di rumah?',
    '': 'Cuaca di tempat lu sekarang gimana?',
  },
};

const Map<String, List<String>> _reactionReplies = {
  'seneng': [
    'Wah, seru banget kelihatannya.',
    'Mantap, gw ikut seneng dengerinnya.',
    'Enak banget suasana hatinya lagi bagus.',
    'Asik, kabar itu bikin ringan.',
  ],
  'santai': [
    'Adem banget suasananya.',
    'Enak juga tuh, santai.',
    'Gw ikut tenang dengerinnya.',
    'Ringan banget rasanya.',
  ],
  'capek': [
    'Berat juga ya, capek banget rasanya.',
    'Gw paham, energi bisa terkuras banget.',
    'Kedengerannya melelahkan.',
    'Capek banget kalau energi habis kayak gitu.',
  ],
  'sedih': [
    'Berat banget rasanya, gw di sini.',
    'Sedih kayak gitu memang nggak enak.',
    'Gw turut ngerasain beratnya.',
    'Nggak apa-apa kalau lagi sedih.',
  ],
  '': [
    'Gw ngerti.',
    'Oke, gw dengerin.',
    'Terima kasih udah cerita.',
    'Gw di sini, santai aja.',
  ],
};

final math.Random _random = math.Random();

final List<List<String>> _crisisPhraseTokens = [
  for (final phrase in _crisisPhrases) _tokens(phrase, squash: true),
];

final Map<String, List<List<String>>> _topicKeywordTokens = {
  for (final topic in _topicKeywords.entries)
    topic.key: [
      for (final keyword in topic.value) _tokens(keyword),
    ],
};

List<String> _tokens(String text, {bool squash = false}) {
  final tokens = <String>[];
  for (final raw in text.toLowerCase().split(RegExp(r'[^a-z0-9]+'))) {
    if (raw.isEmpty) continue;
    tokens.add(squash ? _squashRepeats(raw) : raw);
  }
  return tokens;
}

String _squashRepeats(String token) =>
    token.replaceAllMapped(RegExp(r'(.)\1+'), (match) => match[1]!);

bool _containsPhrase(List<String> tokens, List<String> phrase) {
  if (phrase.isEmpty || phrase.length > tokens.length) return false;
  for (var i = 0; i <= tokens.length - phrase.length; i++) {
    var match = true;
    for (var j = 0; j < phrase.length; j++) {
      if (tokens[i + j] != phrase[j]) {
        match = false;
        break;
      }
    }
    if (match) return true;
  }
  return false;
}

bool _isCrisis(List<String> tokens) {
  for (final phrase in _crisisPhraseTokens) {
    if (_containsPhrase(tokens, phrase)) return true;
  }
  return false;
}

String? _detectTopic(List<String> tokens) {
  String? best;
  var bestScore = 0;
  for (final topic in _topicKeywordTokens.entries) {
    var score = 0;
    for (final keyword in topic.value) {
      if (_containsPhrase(tokens, keyword)) score++;
    }
    if (score > bestScore) {
      bestScore = score;
      best = topic.key;
    }
  }
  return best;
}

String replyFor(
  String text, {
  NaiveBayesMood? model,
  Iterable<String> recent = const [],
  bool afterCrisis = false,
}) {
  if (_isCrisis(_tokens(text, squash: true))) return crisisReply;
  if (afterCrisis) return crisisReply;

  final tokens = _tokens(text);
  final topic = _detectTopic(tokens);
  final mood = moodFor(
    text: text,
    mood: '',
    moodManual: false,
    model: model,
  );
  final moodKey = moodValues.contains(mood) ? mood : '';

  final questions = <String>[
    ..._generalReplies[moodKey]!,
    if (topic != null) _topicReplies[topic]![moodKey]!,
  ];
  final reactions = _reactionReplies[moodKey]!;
  final recentList = recent.toList(growable: false);
  final recentSet = recentList
      .skip(recentList.length > 5 ? recentList.length - 5 : 0)
      .toSet();
  final wantsReaction =
      recentList.isNotEmpty && recentList.last.contains('?');
  final primary = wantsReaction ? reactions : questions;
  final secondary = wantsReaction ? questions : reactions;

  List<String> fresh(List<String> pool) =>
      pool.where((reply) => !recentSet.contains(reply)).toList(growable: false);
  final primaryFresh = fresh(primary);
  if (primaryFresh.isNotEmpty) {
    return primaryFresh[_random.nextInt(primaryFresh.length)];
  }
  final secondaryFresh = fresh(secondary);
  if (secondaryFresh.isNotEmpty) {
    return secondaryFresh[_random.nextInt(secondaryFresh.length)];
  }
  return primary[_random.nextInt(primary.length)];
}
