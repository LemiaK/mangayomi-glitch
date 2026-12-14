import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/modules/manga/reader/upscale_status_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/upscale_engine_glitch.dart'
    show UpscaleStageGlitch;
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// How far the pages after the current one are.
final colorQueueStatusGlitch = ValueNotifier<List<UpscaleStageGlitch>>([]);

/// What coloring does to the page under it, in words with a dot of the state's
/// color, and a dot for each page being prepared after it.
class ColorStatusGlitch extends ConsumerWidget {
  const ColorStatusGlitch({required this.label, this.stage, super.key});
  final String label;

  /// Null when the page stays as it is on purpose.
  final UpscaleStageGlitch? stage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    bool enabled(ColorOptionGlitch option) =>
        ref.watch(colorOptionProviderGlitch(option)).value ??
        option.defaultValue;
    final showLabel = enabled(ColorOptionGlitch.label);
    final showQueue = enabled(ColorOptionGlitch.queue);
    if (!showLabel && !showQueue) return const SizedBox.shrink();
    final ko = context.koGlitch;
    return ValueListenableBuilder(
      valueListenable: colorQueueStatusGlitch,
      builder: (context, stages, _) {
        final dots = showQueue && stages.isNotEmpty;
        final ready = stages
            .where((stage) => stage == UpscaleStageGlitch.ready)
            .length;
        if (!showLabel && !dots && stage == null) {
          return const SizedBox.shrink();
        }
        return ShioriStatusPill(
          children: [
            if (stage case final stage?)
              Semantics(
                label: showLabel ? null : label,
                child: ShioriStatusDot(
                  upscaleStageColorGlitch(stage),
                  key: const ValueKey('color-current-stage'),
                ),
              ),
            if (showLabel)
              Text(
                label,
                style: context.shiori.text.badge.copyWith(color: Colors.white),
              ),
            if (dots)
              Semantics(
                label: ko
                    ? '컬러화 ${stages.length}개 중 $ready개 완료'
                    : '$ready of ${stages.length} pages colored',
                child: ShioriStatusDots([
                  for (final stage in stages) upscaleStageColorGlitch(stage),
                ]),
              ),
          ],
        );
      },
    );
  }
}
