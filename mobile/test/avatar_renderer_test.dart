import 'dart:async';

import 'package:emsi_chatbot/widgets/avatar_renderer.dart';
import 'package:emsi_chatbot/screens/voice_avatar_screen.dart' show VoiceAvatarScreen, HumanAvatarPortrait;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeRenderer implements AvatarRenderer {
  final readiness = Completer<bool>();
  final states = <AvatarAnimationState>[];
  VoidCallback? fail;
  int disposalCount = 0;

  @override
  Future<bool> initialize({required VoidCallback onFailure}) {
    fail = onFailure;
    return readiness.future;
  }

  @override
  void update(AvatarAnimationState state) => states.add(state);

  @override
  Widget buildView(BuildContext context) => const Text('3D renderer');

  @override
  void dispose() {
    disposalCount++;
  }
}

class _FakePreloadRenderer extends _FakeRenderer implements AvatarPreloadRenderer {}

void main() {
  test('renderer bridge carries only bounded camera and shared animation data', () {
    final payload = const AvatarAnimationState(
      phase: VoiceAvatarPhase.speaking, active: true, reducedMotion: false,
      camera: AvatarCameraPose(yaw: 4, pitch: -2, zoom: 10),
    ).toJson();
    expect(payload, {
      'phase': 'speaking', 'active': true, 'reducedMotion': false,
      'camera': {'yaw': 0.8, 'pitch': -0.35, 'zoom': 1.4},
    });
  });

  testWidgets('native preload surface stays mounted through readiness', (tester) async {
    final renderer = _FakePreloadRenderer();
    await tester.pumpWidget(MaterialApp(home: AvatarRendererHost(
      phase: VoiceAvatarPhase.idle, factory: (_) => renderer,
      probe: () async => AvatarRenderPlatform.android, fallback: const Text('V4.5 portrait'),
    )));
    await tester.pump();
    await tester.pump();
    final surface = tester.element(find.text('3D renderer'));
    expect(find.text('V4.5 portrait'), findsOneWidget);
    renderer.readiness.complete(true);
    await tester.pumpAndSettle();
    expect(tester.element(find.text('3D renderer')), same(surface));
    expect(find.text('V4.5 portrait'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(renderer.disposalCount, 1);
  });

  testWidgets('voice screen exposes only the personalized V4.5 portrait', (tester) async {
    final controller = TextEditingController();
    Future<void> show(VoiceAvatarPhase phase) async {
      await tester.pumpWidget(MaterialApp(home: VoiceAvatarScreen(
        phase: phase, controller: controller, messages: const [], voiceSupported: true,
        onMicrophone: () {}, onStop: () {}, onSend: () {}, onRead: (_) {}, onClose: () {},
      )));
      await tester.pump();
    }
    await show(VoiceAvatarPhase.idle);
    final portrait = find.byType(HumanAvatarPortrait);
    final state = tester.state(portrait);
    expect(tester.widget<HumanAvatarPortrait>(portrait).reliefDepth, isTrue);
    expect(find.byType(AvatarRendererHost), findsNothing);
    for (final key in ['avatar-3d-mode', 'avatar-camera-controls', 'avatar-depth-mode', 'avatar-relief-mode']) {
      expect(find.byKey(ValueKey(key)), findsNothing);
    }
    await show(VoiceAvatarPhase.speaking);
    expect(tester.state(portrait), same(state));
    expect(tester.widget<HumanAvatarPortrait>(portrait).phase, VoiceAvatarPhase.speaking);
    expect(find.text('3D renderer'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });
  testWidgets('renderer receives current phase and visibility; context loss restores portrait', (tester) async {
    final renderer = _FakeRenderer();
    AvatarRenderer? factory(AvatarRenderPlatform platform) => renderer;
    Future<AvatarRenderPlatform?> probe() async => AvatarRenderPlatform.webGL2;
    Future<void> show(VoiceAvatarPhase phase, {bool visible = true}) async {
      await tester.pumpWidget(MaterialApp(home: TickerMode(enabled: visible, child: AvatarRendererHost(
        phase: phase, factory: factory, probe: probe, fallback: const Text('V4.5 portrait'),
      ))));
      await tester.pump();
    }

    await show(VoiceAvatarPhase.idle);
    expect(find.text('V4.5 portrait'), findsOneWidget);
    await show(VoiceAvatarPhase.thinking);
    renderer.readiness.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('3D renderer'), findsOneWidget);
    expect(renderer.states.last.phase, VoiceAvatarPhase.thinking);
    await show(VoiceAvatarPhase.speaking);
    expect(renderer.states.last.phase, VoiceAvatarPhase.speaking);
    await show(VoiceAvatarPhase.speaking, visible: false);
    expect(renderer.states.last.active, isFalse);
    await show(VoiceAvatarPhase.listening);
    expect(renderer.states.last.active, isTrue);
    expect(renderer.states.last.phase, VoiceAvatarPhase.listening);
    renderer.fail!();
    await tester.pumpAndSettle();
    expect(find.text('V4.5 portrait'), findsOneWidget);
    expect(renderer.disposalCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(renderer.disposalCount, 1);
  });

  testWidgets('reduced motion skips the engine and late initialization cannot revive it', (tester) async {
    final renderer = _FakeRenderer();
    var creates = 0;
    AvatarRenderer? factory(AvatarRenderPlatform platform) {
      creates++;
      return renderer;
    }
    Future<AvatarRenderPlatform?> probe() async => AvatarRenderPlatform.android;
    Future<void> show(bool reduced) async {
      await tester.pumpWidget(MaterialApp(home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced), child: AvatarRendererHost(
          phase: VoiceAvatarPhase.idle, factory: factory, probe: probe, fallback: const Text('V4.5 portrait'),
        ),
      )));
      await tester.pump();
    }
    await show(true);
    expect(creates, 0);
    await show(false);
    expect(creates, 1);
    await show(true);
    expect(renderer.disposalCount, 1);
    renderer.readiness.complete(true);
    renderer.fail!();
    await tester.pumpAndSettle();
    expect(find.text('V4.5 portrait'), findsOneWidget);
    expect(renderer.states, isEmpty);
    expect(renderer.disposalCount, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('unsupported or unconfigured platform never creates a renderer', (tester) async {
    var probes = 0;
    var creates = 0;
    Future<AvatarRenderPlatform?> probe() async {
      probes++;
      return null;
    }
    AvatarRenderer? factory(AvatarRenderPlatform platform) {
      creates++;
      return _FakeRenderer();
    }
    Future<void> show(AvatarRendererFactory? candidate) async {
      await tester.pumpWidget(MaterialApp(home: AvatarRendererHost(
        phase: VoiceAvatarPhase.idle, factory: candidate, probe: probe, fallback: const Text('V4.5 portrait'),
      )));
      await tester.pumpAndSettle();
    }
    await show(null);
    expect(probes, 0);
    await show(factory);
    expect(probes, 1);
    expect(creates, 0);
    expect(find.text('V4.5 portrait'), findsOneWidget);
  });

  testWidgets('initialization timeout cleans up once and ignores late completion', (tester) async {
    final renderer = _FakeRenderer();
    await tester.pumpWidget(MaterialApp(home: AvatarRendererHost(
      phase: VoiceAvatarPhase.idle, factory: (_) => renderer,
      probe: () async => AvatarRenderPlatform.webGL2, fallback: const Text('V4.5 portrait'),
    )));
    await tester.pump();
    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    expect(renderer.disposalCount, 1);
    renderer.readiness.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('V4.5 portrait'), findsOneWidget);
    expect(renderer.states, isEmpty);
    expect(renderer.disposalCount, 1);
  });
}
