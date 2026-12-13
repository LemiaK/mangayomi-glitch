import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/anime/video_enhance_tiles_glitch.dart';
import 'package:mangayomi/glitch/modules/anime/video_upscale_choice_glitch.dart';
import 'package:mangayomi/glitch/modules/browse/extension/extension_upscale_tile_glitch.dart';
import 'package:mangayomi/glitch/providers/video_enhance_glitch.dart';
import 'package:mangayomi/modules/more/settings/player/providers/player_decoder_state_provider.dart';
import 'package:material_ui/material_ui.dart';

class _GpuNext extends UseGpuNextState {
  _GpuNext(this.on);
  final bool on;

  @override
  bool build() => on;
}

void main() {
  testWidgets('the ArtCNN note shows only on Android with gpu-next off', (
    tester,
  ) async {
    final note = find.textContaining('turn on gpu-next');
    for (final (platform, gpuNext, shown) in [
      (VideoPlatformGlitch.android, false, true),
      (VideoPlatformGlitch.android, true, false),
      (VideoPlatformGlitch.windows, false, false),
    ]) {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            useGpuNextStateProvider.overrideWith(() => _GpuNext(gpuNext)),
            videoUpscaleChoicesProviderGlitch.overrideWithValue([
              VideoUpscaleModeGlitch.off,
            ]),
          ],
          child: MaterialApp(
            home: Scaffold(body: VideoUpscaleTilesGlitch(platform: platform)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(note, shown ? findsOneWidget : findsNothing);
    }
  });

  test('every video mode has a subtitle, in the extension rows too', () {
    final tile = ExtensionUpscaleTileGlitch<VideoUpscaleModeGlitch>(
      sourceId: 1,
      provider: extensionVideoUpscaleProviderGlitch,
      choices: VideoUpscaleModeGlitch.values,
    );
    for (final ko in [true, false]) {
      for (final mode in VideoUpscaleModeGlitch.values) {
        expect(tile.subtitle(mode, ko), isNotEmpty);
      }
      for (final mode in VideoInterpolationModeGlitch.values) {
        expect(videoChoiceSubtitleGlitch(mode, ko), isNotEmpty);
      }
    }
    String fsr(VideoPlatformGlitch platform) => videoUpscaleModeSubtitleGlitch(
      VideoUpscaleModeGlitch.fsr,
      false,
      platform,
    );
    expect(fsr(VideoPlatformGlitch.android), contains('battery'));
    expect(fsr(VideoPlatformGlitch.windows), isNot(contains('battery')));
  });
}
