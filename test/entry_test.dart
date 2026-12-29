import 'package:diary/entry.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('missing or empty mood stays empty and not manual', () {
    final missing = Entry.fromJson({'date': '2026-12-30', 'text': 'x'});
    expect(missing.mood, '');
    expect(missing.moodManual, isFalse);

    final empty = Entry.fromJson({
      'date': '2026-12-30',
      'text': 'x',
      'mood': '',
      'moodManual': true,
    });
    expect(empty.mood, '');
    expect(empty.moodManual, isFalse);
  });

  test('keeps manual mood flag when mood is set', () {
    final entry = Entry.fromJson({
      'date': '2026-12-30',
      'text': 'x',
      'mood': 'seneng',
      'moodManual': true,
    });
    expect(entry.mood, 'seneng');
    expect(entry.moodManual, isTrue);
  });
}
