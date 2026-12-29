class Entry {
  final String date;
  final String text;
  final String mood;
  final bool moodManual;
  final String? photo;
  final bool favorite;

  const Entry({
    required this.date,
    required this.text,
    this.mood = '',
    this.moodManual = false,
    this.photo,
    this.favorite = false,
  });

  factory Entry.fromJson(Map<String, dynamic> json) {
    final mood = json['mood'] as String? ?? '';
    return Entry(
      date: json['date'] as String? ?? '',
      text: json['text'] as String? ?? '',
      mood: mood,
      moodManual: mood.isEmpty ? false : json['moodManual'] as bool? ?? false,
      photo: json['photo'] as String?,
      favorite: json['favorite'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'date': date,
        'text': text,
        'mood': mood,
        'moodManual': moodManual,
        'photo': photo,
        'favorite': favorite,
      };
}
