import 'package:diary/mood.dart';
import 'package:diary/reply.dart';
import 'package:flutter_test/flutter_test.dart';

Set<String> _sample(String text) =>
    {for (var i = 0; i < 200; i++) replyFor(text)};

void main() {
  test('crisis phrases always return the fixed safe message', () {
    const phrases = [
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
    for (final phrase in phrases) {
      expect(replyFor(phrase), crisisReply, reason: phrase);
    }
    expect(replyFor('PENGEN MATIII'), crisisReply);
    expect(replyFor('pengen matiii', recent: const [crisisReply]), crisisReply);
  });

  test('crisis message wins over mood and stays fixed', () {
    expect(
      replyFor('senang banget soal kerjaan tapi pengen ilang aja'),
      crisisReply,
    );
    expect(replyFor('sedih banget gak sanggup hidup'), crisisReply);
    expect(crisisReply, contains('gw'));
    expect(crisisReply, contains('lu'));
    expect(crisisReply, contains('112'));
    expect(crisisReply, isNot(contains('kamu')));
  });

  test('mood from mood.dart selects a different reply pool', () {
    final seneng = _sample('senang banget');
    final sedih = _sample('sedih banget');

    expect(seneng, isNotEmpty);
    expect(sedih, isNotEmpty);
    expect(seneng.intersection(sedih), isEmpty);
  });

  test('matches multi-word topic keywords as phrases', () {
    final rumahSakit = _sample('rumah sakit');
    expect(rumahSakit.any((reply) => reply.contains('kesehatan')), isTrue);

    final orangTua = _sample('orang tua');
    expect(orangTua.any((reply) => reply.contains('keluarga')), isTrue);

    final rumah = _sample('rumah');
    expect(rumah.any((reply) => reply.contains('kesehatan')), isFalse);
  });

  test('never repeats any of the last 5 replies', () {
    final recent = <String>[];
    for (var i = 0; i < 40; i++) {
      final reply = replyFor('rumah sakit senang', recent: recent);
      expect(recent, isNot(contains(reply)));
      recent.add(reply);
      if (recent.length > 5) recent.removeAt(0);
    }
  });

  test('handles empty text and existing model', () {
    expect(replyFor(''), isNotEmpty);
    expect(replyFor(''), isNot(crisisReply));
    expect(replyFor('semangat', model: NaiveBayesMood.train(const [])),
        isNotEmpty);
  });

  test('replies use gw/lu casual style and avoid other pronouns', () {
    final banned = RegExp(r'\b(kamu|aku|gue|lo)\b');
    for (final input in [
      'senang banget',
      'santai',
      'capek banget',
      'sedih banget',
      'kerja',
      'belajar',
      'pacar',
      'keluarga',
      'teman',
      'sakit',
      'film',
      'makan',
      'hujan',
    ]) {
      for (var i = 0; i < 30; i++) {
        expect(replyFor(input), isNot(matches(banned)), reason: input);
      }
    }
  });
}
