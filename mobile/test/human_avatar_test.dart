import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:emsi_chatbot/screens/voice_avatar_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the eight registered portraits are equally sized RGBA PNGs', () {
    final root = File('pubspec.yaml').existsSync() ? '' : 'mobile/';
    final manifest = File('${root}pubspec.yaml').readAsStringSync();
    expect(HumanAvatarFrame.values, hasLength(8));
    for (final frame in HumanAvatarFrame.values) {
      expect(manifest, contains('- ${frame.asset}'));
      final bytes = File('$root${frame.asset}').readAsBytesSync();
      expect(bytes.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
      final header = ByteData.sublistView(bytes);
      expect(header.getUint32(16), 1199);
      expect(header.getUint32(20), 1312);
      expect(bytes[25], 6); // PNG truecolor with alpha.
    }
    expect(manifest, isNot(contains('assets/avatar/Maquette.webp')));
  });

  test('frame selection follows only the current voice phase and reduced motion', () {
    HumanAvatarFrame frame(VoiceAvatarPhase phase, double time, {bool reduced = false}) => humanAvatarFrame(phase, time, reducedMotion: reduced);
    expect(frame(VoiceAvatarPhase.idle, 0), HumanAvatarFrame.idle);
    expect(frame(VoiceAvatarPhase.idle, 0.85), HumanAvatarFrame.blinking);
    expect(frame(VoiceAvatarPhase.idle, 0.85, reduced: true), HumanAvatarFrame.idle);
    expect(frame(VoiceAvatarPhase.listening, 0.5), HumanAvatarFrame.listening);
    expect(frame(VoiceAvatarPhase.thinking, 0.5), HumanAvatarFrame.thinking);
    expect(frame(VoiceAvatarPhase.error, 0.5), HumanAvatarFrame.error);
    expect([0.0, 0.045, 0.09, 0.135].map((time) => frame(VoiceAvatarPhase.speaking, time)), [HumanAvatarFrame.speakingClosed, HumanAvatarFrame.speakingHalf, HumanAvatarFrame.speakingOpen, HumanAvatarFrame.speakingHalf]);
    expect(frame(VoiceAvatarPhase.speaking, 0.09, reduced: true), HumanAvatarFrame.speakingClosed);
  });

  testWidgets('preloaded portraits cycle without layout shifts and honor reduced motion', (tester) async {
    final root = File('pubspec.yaml').existsSync() ? '' : 'mobile/';
    final provider = MemoryImage(File('$root${HumanAvatarFrame.idle.asset}').readAsBytesSync());
    late ImageStream stream;
    late ImageStreamListener listener;
    final decodedSize = await tester.runAsync(() async {
      final loaded = Completer<Size>();
      stream = provider.resolve(ImageConfiguration.empty);
      listener = ImageStreamListener((info, _) {
        final size = Size(info.image.width.toDouble(), info.image.height.toDouble());
        info.dispose();
        if (!loaded.isCompleted) loaded.complete(size);
      }, onError: (error, stack) { if (!loaded.isCompleted) loaded.completeError(error, stack); });
      stream.addListener(listener);
      addTearDown(() => stream.removeListener(listener));
      return loaded.future.timeout(const Duration(seconds: 10));
    });
    expect(decodedSize, const Size(1199, 1312), reason: 'The registered portrait must decode before exercising frame transitions.');
    Future<void> show(VoiceAvatarPhase phase, {bool reduced = false}) async {
      await tester.pumpWidget(MaterialApp(home: MediaQuery(data: MediaQueryData(disableAnimations: reduced), child: Center(child: SizedBox(
        width: 270, height: 300, child: HumanAvatarPortrait(phase: phase, imageProvider: (_) => provider),
      )))));
      await tester.pump();
    }

    await show(VoiceAvatarPhase.speaking);
    expect(find.byType(RawImage), findsOneWidget, reason: 'All eight frames should resolve from the preloaded image before animation assertions.');
    expect(tester.widget<RawImage>(find.byType(RawImage)).debugImageLabel, HumanAvatarFrame.speakingClosed.asset);
    final bounds = tester.getRect(find.byType(RawImage));
    await tester.pump(const Duration(milliseconds: 180));
    expect(tester.widget<RawImage>(find.byType(RawImage)).debugImageLabel, HumanAvatarFrame.speakingHalf.asset);
    expect(tester.getRect(find.byType(RawImage)), bounds);
    await tester.pump(const Duration(milliseconds: 170));
    expect(tester.widget<RawImage>(find.byType(RawImage)).debugImageLabel, HumanAvatarFrame.speakingOpen.asset);
    expect(tester.getRect(find.byType(RawImage)), bounds);
    await show(VoiceAvatarPhase.thinking);
    expect(tester.widget<RawImage>(find.byType(RawImage)).debugImageLabel, HumanAvatarFrame.thinking.asset);
    await show(VoiceAvatarPhase.speaking, reduced: true);
    await tester.pump(const Duration(milliseconds: 350));
    expect(tester.widget<RawImage>(find.byType(RawImage)).debugImageLabel, HumanAvatarFrame.speakingClosed.asset);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable portrait retains the phase-aware V2 robot', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Center(child: SizedBox(width: 200, height: 200, child: HumanAvatarPortrait(
      phase: VoiceAvatarPhase.listening, imageProvider: (_) => throw StateError('Unavailable frame'),
    )))));
    expect(tester.widget<VoiceRobotMascot>(find.byType(VoiceRobotMascot)).phase, VoiceAvatarPhase.listening);
    expect(find.byType(RawImage), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
