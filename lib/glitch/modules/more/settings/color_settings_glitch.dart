import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/modules/more/settings/model_settings_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/glitch/utils/toast_glitch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// Which model colours pages: for every series, or for [mangaId] alone.
class MangaColorTileGlitch extends ConsumerWidget {
  const MangaColorTileGlitch({super.key, this.mangaId});
  final int? mangaId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ko = context.koGlitch;
    final id = mangaId;
    final global = ref.watch(mangaColorProviderGlitch);
    final own = id == null
        ? null
        : ref.watch(mangaColorOverrideProviderGlitch(id));
    final model = own?.value ?? global.value ?? ColorModelGlitch.off;
    final inherits = id != null && own?.value == null;
    final installed = ref.watch(installedUpscaleModelsProviderGlitch).value;
    final title = id == null
        ? (ko ? '컬러화 모델' : 'Color model')
        : (ko ? '이 작품의 컬러화 모델' : 'Color model for this series');
    final label = model.title(ko);
    return ShioriSettingRow(
      title: title,
      subtitle:
          model == ColorModelGlitch.off ||
              installed == null ||
              installed.contains(model.id)
          ? null
          : id == null
          ? (ko ? '아래 목록에서 이 모델을 다운로드합니다.' : 'Download this model below.')
          : (ko
                ? '컬러화 설정에서 이 모델을 다운로드합니다.'
                : 'Download this model in Color settings.'),
      trailing: Text(inherits ? '${ko ? '기본값' : 'Default'} · $label' : label),
      onTap: !global.hasValue || own?.hasValue == false
          ? null
          : () async {
              final picked = await showShioriChoice<String>(
                context,
                title: title,
                selected: inherits ? 'default' : model.name,
                options: [
                  if (id != null)
                    ShioriChoice('default', ko ? '기본값 따르기' : 'Follow default'),
                  for (final option in ColorModelGlitch.values)
                    ShioriChoice(
                      option.name,
                      option.title(ko),
                      subtitle: option.subtitle(ko),
                    ),
                ],
              );
              if (picked == null || !context.mounted) return;
              final choice = ColorModelGlitch.parse(picked);
              try {
                await (id == null
                    ? ref
                          .read(mangaColorProviderGlitch.notifier)
                          .set(choice ?? ColorModelGlitch.off)
                    : ref
                          .read(mangaColorOverrideProviderGlitch(id).notifier)
                          .set(choice));
              } catch (_) {
                if (context.mounted) toastSaveFailedGlitch(context);
              }
            },
    );
  }
}

/// Glitch › Color: the model for every series, and the models themselves to
/// download and delete.
class ColorSettingsGlitch extends ConsumerWidget {
  const ColorSettingsGlitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ko = context.koGlitch;
    final selected = ref.watch(mangaColorProviderGlitch).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ShioriSettingsGroup(
          footer: ko
              ? '흑백 만화를 읽을 때 이 기기에서 색을 입힙니다. 이미 색이 있는 페이지와 세로로 긴 페이지는 원본 그대로 보입니다. 작품별 설정은 리더의 글리치 설정에서 바꿉니다.'
              : 'Colors black-and-white manga on this device as you read. Pages '
                    'that already have color and long strips stay as they are. '
                    'Change it for one series in the reader\'s Glitch settings.',
          children: const [MangaColorTileGlitch()],
        ),
        ShioriSettingsGroup(
          title: ko ? '모델 관리' : 'Models',
          footer: ko
              ? '모델 파일은 제작자가 공개한 곳(Hugging Face)에서 받습니다.'
              : 'Model files come from where their authors publish them '
                    '(Hugging Face).',
          children: [
            for (final model in ColorModelGlitch.models)
              ModelDownloadRowGlitch(
                id: model.id,
                label: model.label,
                description: model.subtitle(ko),
                selectionStatus: model == selected
                    ? (ko ? '선택됨' : 'Selected')
                    : null,
              ),
          ],
        ),
      ],
    );
  }
}

String? colorSummaryGlitch(WidgetRef ref, bool ko) =>
    ref.watch(mangaColorProviderGlitch).value?.title(ko);
