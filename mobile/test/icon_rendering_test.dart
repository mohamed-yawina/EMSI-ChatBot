import 'dart:io';

import 'package:emsi_chatbot/theme/app_theme.dart';
import 'package:emsi_chatbot/widgets/chat_shell_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web deployment retains glyphs and revalidates static assets', () {
    final root = File('pubspec.yaml').existsSync() ? '' : 'mobile/';
    expect(File('${root}pubspec.yaml').readAsStringSync(), contains('uses-material-design: true'));
    expect(File('${root}Dockerfile').readAsStringSync(), contains('flutter build web --release --no-tree-shake-icons'));
    final config = File('${root}docker/nginx-spa.conf').readAsStringSync();
    final materialFontLocation = RegExp(
      r'location\s*=\s*/assets/fonts/MaterialIcons-Regular\.otf\s*\{\s*types\s*\{[^}]*\}[^}]*\}',
      dotAll: true,
    ).firstMatch(config)?.group(0);
    expect(materialFontLocation, isNotNull);
    expect(materialFontLocation, contains('font/otf otf;'));
    expect(materialFontLocation, contains('default_type font/otf;'));
    expect(materialFontLocation, contains('try_files \$uri =404;'));
    expect(materialFontLocation, contains('Cache-Control "no-cache"'));
    expect(config, contains('location ^~ /assets/'));
    expect(config, contains('try_files \$uri =404;'));
    expect(config, contains('Cache-Control "no-cache"'));
    expect(config, contains('try_files \$uri \$uri/ /index.html;'));
  });

  for (final theme in [AppTheme.light(), AppTheme.dark()]) {
    testWidgets('composer icons use static Material glyphs in ${theme.brightness}', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller = TextEditingController();
      await tester.pumpWidget(MaterialApp(theme: theme, home: Scaffold(body: ChatComposer(
        controller: controller, isLoading: false, isPickingImage: false,
        includeImages: false, onIncludeImagesChanged: (_) {}, onSend: () {},
        onPickImage: () {}, onRemoveImage: () {}, selectedImage: null,
        showVoice: true, onMicrophone: () {}, showCamera: true, onCaptureImage: () {},
      ))));
      for (final (key, glyph) in [('voice-microphone', Icons.mic), ('attach-image-button', Icons.add_photo_alternate), ('capture-image-button', Icons.photo_camera)]) {
        final target = find.byKey(ValueKey(key));
        final button = tester.widget<IconButton>(target);
        expect((button.icon as Icon).icon, glyph);
        expect(glyph.fontFamily, 'MaterialIcons');
        final renderedGlyph = find.descendant(
          of: target,
          matching: find.byWidgetPredicate((widget) => widget is RichText &&
              widget.text.toPlainText() == String.fromCharCode(glyph.codePoint)),
        );
        expect(renderedGlyph, findsOneWidget);
        final span = tester.widget<RichText>(renderedGlyph).text as TextSpan;
        expect(span.style!.fontFamily, 'MaterialIcons');
        expect(span.style!.color!.a, greaterThan(0));
        expect(button.style!.foregroundColor!.resolve({}), theme.colorScheme.onSecondaryContainer);
        expect(button.style!.backgroundColor!.resolve({}), theme.colorScheme.secondaryContainer);
        expect(target.hitTestable(), findsOneWidget);
        expect(tester.getSize(target).shortestSide, greaterThanOrEqualTo(48));
      }
      expect(find.byTooltip('Dicter en français'), findsOneWidget);
      expect(find.byTooltip('Prendre une photo'), findsOneWidget);
      expect(find.byTooltip('Envoyer'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
    });
  }
}
