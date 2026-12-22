import 'package:emsi_chatbot/services/voice_playback.dart';
import 'package:emsi_chatbot/widgets/avatar_lip_sync.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('body and portrait share a playback pose until a same-time cue invalidates it', () {
    final timing = AvatarLipSync()..start();
    timing.accept(wordBoundaryCue('ou', 0)!, 0);
    final pose = timing.poseAt(0.08);
    expect(pose.aperture, greaterThan(0));
    expect(timing.apertureAt(0.08), pose.aperture);
    expect(timing.poseAt(0.08), same(pose));
    timing.accept(const VoicePlaybackCue.paused(), 0.08);
    expect(timing.poseAt(0.08), same(AvatarSpeechPose.rest));
    timing.stop();
    expect(timing.poseAt(0.08).aperture, 0);
  });
  test('French spelling produces distinct bounded visual targets without text', () {
    expect(frenchVisemes('maman'), [FrenchViseme.closed, FrenchViseme.open, FrenchViseme.closed, FrenchViseme.open]);
    expect(frenchVisemes('bonjour'), contains(FrenchViseme.rounded));
    expect(frenchVisemes('oui'), [FrenchViseme.rounded, FrenchViseme.spread]);
    expect(frenchVisemes(List.filled(100, 'a').join()), hasLength(24));
    final cue = wordBoundaryCue('Moi, oui.', 0, end: 3)!;
    expect(cue.visemes, [FrenchViseme.closed, FrenchViseme.rounded, FrenchViseme.open]);
    expect(cue.pauseAfter, isTrue);
  });

  test('French boundary targets close, round and open with continuous transitions', () {
    final timing = AvatarLipSync()..start();
    timing.accept(wordBoundaryCue('ma', 0)!, 0);
    expect(timing.apertureAt(0.035), 0);
    expect(timing.apertureAt(0.12), greaterThan(0.4));
    final entry = timing.poseAt(0.12);
    timing.accept(wordBoundaryCue('ou', 0)!, 0.12);
    expect(timing.poseAt(0.12).aperture, closeTo(entry.aperture, 0.000001));
    expect(timing.poseAt(0.20).rounding, greaterThan(0.5));
    expect(timing.poseAt(0.8).aperture, 0);
    timing.stop();
    expect(timing.poseAt(0.20).rounding, 0);
  });

  test('estimated speech plan pauses, resumes, ends and yields to real boundaries', () {
    final timing = AvatarLipSync()..start();
    final plan = speechPlanCue('ma, oui');
    expect(plan.visemes, [FrenchViseme.closed, FrenchViseme.open, FrenchViseme.pause, FrenchViseme.pause, FrenchViseme.rounded, FrenchViseme.spread]);
    timing.accept(plan, 0);
    expect(timing.apertureAt(0.15), greaterThan(0.6));
    expect(timing.apertureAt(0.28), 0);
    timing.accept(const VoicePlaybackCue.paused(), 0.15);
    expect(timing.apertureAt(1), 0);
    timing.accept(const VoicePlaybackCue.resumed(), 1);
    expect(timing.apertureAt(1), greaterThan(0.6));
    expect(timing.apertureAt(2), 0);
    timing.accept(wordBoundaryCue('ou', 0)!, 2);
    expect(timing.poseAt(2.08).rounding, greaterThan(0.5));
    expect(timing.apertureAt(3), 0);
  });

  test('valid word ranges produce numeric timing hints and reject synthetic ranges', () {
    const text = 'Bonjour, école !';
    final first = wordBoundaryCue(text, 0, end: 7)!;
    expect(first.characters, 7);
    expect(first.pauseAfter, isTrue);
    final next = wordBoundaryCue(text, 9)!;
    expect(next.characters, 5);
    expect(next.pauseAfter, isTrue);
    expect(wordBoundaryCue(text, 0, end: text.length), isNull);
    expect(wordBoundaryCue(text, -1), isNull);
    expect(wordBoundaryCue(text, 7), isNull);
    expect(wordBoundaryCue(text, 9, end: 90), isNull);
  });

  test('rhythm is bounded and only active during playback', () {
    final timing = AvatarLipSync();
    expect(timing.apertureAt(0.14), 0);
    timing.start();
    expect(timing.apertureAt(0.14), inExclusiveRange(0, 1));
    expect(timing.apertureAt(1.8), 0);
    timing.stop();
    timing.accept(const VoicePlaybackCue.word(characters: 6), 2);
    expect(timing.apertureAt(2.1), 0);
  });

  test('boundaries drive smooth envelopes, overdue gaps and explicit pauses close the mouth', () {
    final timing = AvatarLipSync()..start();
    const word = VoicePlaybackCue.word(characters: 6, pauseAfter: true);
    timing.accept(word, 0.2);
    expect(timing.hasBoundary, isTrue);
    expect(timing.apertureAt(0.28), greaterThan(0));
    final before = timing.apertureAt(0.3);
    timing.accept(const VoicePlaybackCue.word(characters: 4), 0.3);
    expect(timing.apertureAt(0.3), closeTo(before, 0.000001));
    expect(timing.apertureAt(0.95), 0);
    timing.accept(word, 1);
    expect(timing.apertureAt(1.09), greaterThan(0));
    timing.accept(const VoicePlaybackCue.paused(), 1.1);
    expect(timing.apertureAt(1.1), 0);
    timing.accept(word, 1.2);
    expect(timing.apertureAt(1.3), 0);
    timing.accept(const VoicePlaybackCue.resumed(), 1.5);
    expect(timing.apertureAt(1.6), 0);
    timing.accept(word, 1.7);
    expect(timing.apertureAt(1.8), greaterThan(0));
    timing.stop();
    expect(timing.apertureAt(1.8), 0);
  });

  test('closed, half and open interpolate with complementary texture weights', () {
    expect(avatarMouthWeights(0), (half: 0.0, open: 0.0));
    expect(avatarMouthWeights(0.5), (half: 1.0, open: 0.0));
    expect(avatarMouthWeights(1), (half: 0.0, open: 1.0));
    for (var i = 0; i <= 100; i++) {
      final weights = avatarMouthWeights(i / 100);
      expect(weights.half + weights.open, inInclusiveRange(0, 1));
    }
  });
}
