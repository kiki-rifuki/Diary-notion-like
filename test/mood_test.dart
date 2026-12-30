import 'package:diary/entry.dart';
import 'package:diary/mood.dart';
import 'package:flutter_test/flutter_test.dart';

Entry _manual(String text, String mood) =>
    Entry(date: '2026-01-01', text: text, mood: mood, moodManual: true);

NaiveBayesMood _readyModel() => NaiveBayesMood.train([
      for (var i = 0; i < 5; i++) _manual('hujan', 'sedih'),
      for (var i = 0; i < 5; i++) _manual('jalan', 'santai'),
      for (var i = 0; i < 5; i++) _manual('kantuk', 'capek'),
      for (var i = 0; i < 5; i++) _manual('tertawa', 'seneng'),
    ]);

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

  test('uses keywords below 20 valid manual entries', () {
    final entries = [
      for (var i = 0; i < 10; i++) _manual('hujan', 'sedih'),
      for (var i = 0; i < 3; i++) _manual('jalan', 'santai'),
      for (var i = 0; i < 3; i++) _manual('kantuk', 'capek'),
      for (var i = 0; i < 3; i++) _manual('tertawa', 'seneng'),
      for (var i = 0; i < 5; i++)
        Entry(
          date: '2026-01-01',
          text: 'hujan',
          mood: 'santai',
          moodManual: false,
        ),
    ];
    final model = NaiveBayesMood.train(entries);

    expect(
      moodFor(text: 'hujan', mood: '', moodManual: false, model: model),
      '',
    );
    expect(
      moodFor(text: 'senang', mood: '', moodManual: false, model: model),
      'seneng',
    );
  });

  test('uses Naive Bayes once 20 manual entries cover all four moods', () {
    final model = _readyModel();

    expect(
      moodFor(text: 'hujannnn', mood: '', moodManual: false, model: model),
      'sedih',
    );
    expect(
      moodFor(text: 'jalan', mood: '', moodManual: false, model: model),
      'santai',
    );
    expect(
      moodFor(text: 'kantuk', mood: '', moodManual: false, model: model),
      'capek',
    );
    expect(
      moodFor(text: 'tertawa', mood: '', moodManual: false, model: model),
      'seneng',
    );
  });

  test('uses keywords when one mood has fewer than 3 entries', () {
    final entries = [
      for (var i = 0; i < 11; i++) _manual('hujan', 'sedih'),
      for (var i = 0; i < 4; i++) _manual('tertawa', 'seneng'),
      for (var i = 0; i < 3; i++) _manual('kantuk', 'capek'),
      for (var i = 0; i < 2; i++) _manual('jalan', 'santai'),
    ];
    final model = NaiveBayesMood.train(entries);

    expect(
      moodFor(text: 'hujan', mood: '', moodManual: false, model: model),
      '',
    );
  });

  test('uses Naive Bayes once every mood has at least 3 entries', () {
    final entries = [
      for (var i = 0; i < 11; i++) _manual('hujan', 'sedih'),
      for (var i = 0; i < 4; i++) _manual('tertawa', 'seneng'),
      for (var i = 0; i < 3; i++) _manual('kantuk', 'capek'),
      for (var i = 0; i < 3; i++) _manual('jalan', 'santai'),
    ];
    final model = NaiveBayesMood.train(entries);

    expect(
      moodFor(text: 'hujan', mood: '', moodManual: false, model: model),
      'sedih',
    );
    expect(
      moodFor(text: 'jalan', mood: '', moodManual: false, model: model),
      'santai',
    );
  });

  test('ignores empty and unknown moods even when manual', () {
    final entries = [
      for (var i = 0; i < 10; i++) _manual('senang', ''),
      for (var i = 0; i < 10; i++) _manual('senang', 'marah'),
    ];
    final model = NaiveBayesMood.train(entries);

    expect(
      moodFor(text: 'senang', mood: '', moodManual: true, model: model),
      'seneng',
    );
  });

  test('manual mood is never overwritten by Naive Bayes', () {
    final model = _readyModel();

    expect(
      moodFor(text: 'hujan', mood: 'seneng', moodManual: true, model: model),
      'seneng',
    );
  });

  test('empty manual mood falls through to Naive Bayes', () {
    final model = _readyModel();

    expect(
      moodFor(text: 'hujan', mood: '', moodManual: true, model: model),
      'sedih',
    );
  });

  test('falls back to keywords when Naive Bayes knows no input tokens', () {
    final model = _readyModel();

    expect(
      moodFor(text: 'senang', mood: '', moodManual: false, model: model),
      'seneng',
    );
    expect(
      moodFor(text: 'zzzz', mood: '', moodManual: false, model: model),
      '',
    );
  });

  test('skips words after negation when training and predicting', () {
    final model = NaiveBayesMood.train([
      for (var i = 0; i < 5; i++) _manual('hujan', 'sedih'),
      for (var i = 0; i < 5; i++) _manual('tidak kopi santai', 'santai'),
      for (var i = 0; i < 5; i++) _manual('kantuk', 'capek'),
      for (var i = 0; i < 5; i++) _manual('tertawa', 'seneng'),
    ]);

    expect(model.guess('kopi'), '');
    expect(model.guess('tidak hujan'), '');
    expect(model.guess('hujan'), 'sedih');
  });
}
