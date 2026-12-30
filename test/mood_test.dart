import 'package:diary/mood.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('guesses each mood from keywords', () {
    expect(guessMood('Hari ini senang banget'), 'seneng');
    expect(guessMood('Akhirnya santai juga'), 'santai');
    expect(guessMood('Badan capek banget'), 'capek');
    expect(guessMood('Aku sedih'), 'sedih');
  });

  test('guesses capek from shortened cape', () {
    expect(guessMood('Auah cape banget hari ini'), 'capek');
  });

  test('guesses words with repeated letters', () {
    expect(guessMood('capekkkkk banget'), 'capek');
  });

  test('empty or blank text has no mood', () {
    expect(guessMood(''), '');
    expect(guessMood('   ... '), '');
  });

  test('skips the word after gak, tidak, bukan', () {
    expect(guessMood('gak senang'), '');
    expect(guessMood('tidak capek'), '');
    expect(guessMood('bukan sedih'), '');
    expect(guessMood('tidak capek, malah senang'), 'seneng');
  });

  test('keeps manual mood over keyword guess', () {
    expect(
      moodFor(text: 'aku sedih', mood: 'seneng', moodManual: true),
      'seneng',
    );
  });

  test('empty mood is never treated as manual', () {
    expect(
      moodFor(text: 'aku sedih', mood: '', moodManual: true),
      'sedih',
    );
  });

  test('uses last matching mood on a tie', () {
    expect(guessMood('capek tapi senang'), 'seneng');
  });

  test('counts banget after a mood word twice', () {
    expect(guessMood('sedih banget hari ini seneng'), 'sedih');
  });
}
