import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/modules/manga/reader/crop_rect_glitch.dart';
import 'package:mangayomi/glitch/modules/manga/reader/decoded_page_cache_glitch.dart';
import 'package:mangayomi/glitch/modules/manga/reader/page_curl_glitch.dart';
import 'package:mangayomi/glitch/modules/manga/reader/upscale_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_engine_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/modules/manga/reader/subsampling_scale_image_view/subsampling_scale_image_view.dart';
import 'package:mangayomi/services/http/custom_extended_image_provider.dart';
import 'package:mangayomi/services/reader/u_chap_data_preload.dart';
import 'package:mangayomi/utils/extensions/others.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

final colorEngineProviderGlitch = Provider<ColorEngineGlitch>(
  (ref) => ColorEngineGlitch.instance,
);

/// A reader page that swaps its black-and-white image for a coloured one when
/// the series asks for it, and only then lets [MangaUpscaleGlitch] enlarge it.
class MangaColorGlitch extends ConsumerStatefulWidget {
  const MangaColorGlitch({
    super.key,
    required this.data,
    required this.image,
    required this.builder,
    this.visible = true,
    this.cropBorders = false,
    this.controller,
  });
  final UChapDataPreload data;
  final ImageProvider image;
  final UpscaleBuilderGlitch builder;
  final bool visible;
  final bool cropBorders;
  final SubsamplingScaleImageViewController? controller;

  @override
  ConsumerState<MangaColorGlitch> createState() => _MangaColorGlitchState();
}

class _MangaColorGlitchState extends ConsumerState<MangaColorGlitch> {
  late final ColorEngineGlitch _engine = ref.read(colorEngineProviderGlitch);
  ColorModelGlitch _model = ColorModelGlitch.off;
  ColorRequestGlitch? _request;
  ColorOutcomeGlitch? _outcome;
  UChapDataPreload? _colored;

  bool get _working => _request != null && _outcome == null;

  @override
  void didUpdateWidget(covariant MangaColorGlitch old) {
    super.didUpdateWidget(old);
    if (widget.data != old.data || widget.cropBorders != old.cropBorders) {
      _clear();
    } else if (widget.visible != old.visible) {
      if (widget.visible && _outcome == ColorOutcomeGlitch.noMemory) {
        _clear();
      } else if (_working) {
        widget.visible
            ? _engine.promote(_request!)
            : _request!.background = true;
      }
    }
  }

  void _clear() {
    if (_request case final request?) _engine.cancel(request);
    releaseDecodedPageGlitch(_colored);
    _request = null;
    _outcome = null;
    _colored = null;
  }

  Future<void> _start() async {
    final request = ColorRequestGlitch(background: !widget.visible);
    _request = request;
    final data = widget.data;
    final crop = widget.cropBorders && data.srcRect == null;
    var outcome = ColorOutcomeGlitch.failed;
    UChapDataPreload? colored;
    try {
      final path =
          await data.getLocalFilePath ??
          (await loadImageFileGlitch(widget.image))?.path;
      if (path != null && !request.cancelled) {
        final result = await _engine.run(request, path, _model);
        if (result.path case final file?) {
          // Borders are found on the page as published: colours tint them.
          final rect = crop
              ? await cropRectGlitch(path, normalized: false)
              : null;
          if (!crop || rect != null) {
            colored = upscaledPageGlitch(data, file, cropRect: rect, scale: 1);
            outcome = result.outcome;
          }
        } else {
          outcome = result.outcome;
        }
      }
    } catch (error) {
      debugPrint('[GlitchColor] source ${error.runtimeType}');
    }
    if (!mounted || request.cancelled) return;
    setState(() {
      _outcome = outcome;
      _colored = colored;
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = ref.watch(
      effectiveMangaColorProviderGlitch(widget.data.chapter?.mangaId),
    );
    if (model != _model) {
      _clear();
      _model = model;
    }
    if (model != ColorModelGlitch.off &&
        _request == null &&
        !widget.data.isTransitionPage) {
      unawaited(_start());
    }
    final ko = context.koGlitch;
    final status = switch (_outcome) {
      ColorOutcomeGlitch.failed => ko ? '컬러화 실패' : 'Could not color',
      ColorOutcomeGlitch.noMemory =>
        ko ? '메모리가 부족해 컬러화하지 못함' : 'Not enough memory to color',
      null when _working => ko ? '컬러화 중' : 'Coloring',
      _ => null,
    };
    return Stack(
      fit: StackFit.passthrough,
      children: [
        MangaUpscaleGlitch(
          data: _colored ?? widget.data,
          original: widget.data,
          hold: _working,
          image: widget.image,
          builder: widget.builder,
          visible: widget.visible,
          cropBorders: widget.cropBorders,
          controller: widget.controller,
        ),
        if (status != null)
          Positioned(
            left: ShioriSpace.s12,
            bottom: ShioriSpace.s8,
            child: PageCurlOverlayGlitch(
              child: ShioriStatusPill(
                children: [
                  Text(
                    status,
                    style: context.shiori.text.badge.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }
}
