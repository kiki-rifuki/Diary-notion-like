import 'package:diary/entry.dart';
import 'package:diary/mood.dart';
import 'package:flutter_test/flutter_test.dart';

Entry _manual(String text, String mood) =>
    Entry(date: '2026-01-01', text: text, mood: mood, moodManual: true);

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

  test('uses keywords until enough manual entries exist', () {
    final entries = [
      for (var i = 0; i < 9; i++) _manual('hujan', 'sedih'),
      for (var i = 0; i < 10; i++) _manual('senang', 'seneng'),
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

  test('uses Naive Bayes once 20 manual entries across moods exist', () {
    final entries = [
      for (var i = 0; i < 10; i++) _manual('hujannnn', 'sedih'),
      for (var i = 0; i < 10; i++) _manual('jalan', 'santai'),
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

  test('needs at least two moods before using Naive Bayes', () {
    final entries = [
      for (var i = 0; i < 20; i++) _manual('senang', 'sedih'),
    ];
    final model = NaiveBayesMood.train(entries);

    expect(
      moodFor(text: 'senang', mood: '', moodManual: false, model: model),
      'seneng',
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
    final model = NaiveBayesMood.train([
      for (var i = 0; i < 10; i++) _manual('senang', 'sedih'),
      for (var i = 0; i < 10; i++) _manual('jalan', 'santai'),
    ]);

    expect(
      moodFor(text: 'senang', mood: 'seneng', moodManual: true, model: model),
      'seneng',
    );
  });

  test('empty manual mood falls through to Naive Bayes', () {
    final model = NaiveBayesMood.train([
      for (var i = 0; i < 10; i++) _manual('hujan', 'sedih'),
      for (var i = 0; i < 10; i++) _manual('jalan', 'santai'),
    ]);

    expect(
      moodFor(text: 'hujan', mood: '', moodManual: true, model: model),
      'sedih',
    );
  });

  test('falls back to keywords when Naive Bayes knows no input tokens', () {
    final model = NaiveBayesMood.train([
      for (var i = 0; i < 10; i++) _manual('hujan', 'sedih'),
      for (var i = 0; i < 10; i++) _manual('jalan', 'santai'),
    ]);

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
      for (var i = 0; i < 10; i++) _manual('hujan', 'sedih'),
      for (var i = 0; i < 10; i++) _manual('tidak kopi santai', 'santai'),
    ]);

    expect(model.guess('kopi'), '');
    expect(model.guess('tidak hujan'), '');
    expect(model.guess('hujan'), 'sedih');
  });
}
