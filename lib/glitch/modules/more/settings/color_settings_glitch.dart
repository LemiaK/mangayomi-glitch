import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/modules/manga/reader/prefetch_amount_glitch.dart';
import 'package:mangayomi/glitch/modules/more/settings/model_settings_glitch.dart';
import 'package:mangayomi/glitch/modules/more/settings/settings_link_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_engine_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/glitch/utils/toast_glitch.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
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
    final choices = ref.watch(colorModelChoicesProviderGlitch);
    final title = id == null
        ? (ko ? '컬러화 모델' : 'Color model')
        : (ko ? '이 작품의 컬러화 모델' : 'Color model for this series');
    final label = model.title(ko);
    final off = model == ColorModelGlitch.off;
    final none = choices != null && choices.isEmpty;
    final missing = !off && choices != null && !choices.contains(model);
    return ShioriSettingRow(
      title: title,
      subtitle: missing
          ? (ko
                ? '이 기기에 없는 모델입니다. 다운로드해야 컬러화됩니다.'
                : 'Not on this device. Download it to color pages.')
          : none
          ? (ko ? '먼저 모델을 다운로드합니다.' : 'Download a model first.')
          : null,
      trailing: Text(inherits ? '${ko ? '기본값' : 'Default'} · $label' : label),
      onTap:
          !global.hasValue ||
              own?.hasValue == false ||
              choices == null ||
              (none && off && inherits == (id != null))
          ? null
          : () async {
              final picked = await showShioriChoice<String>(
                context,
                title: title,
                selected: inherits ? 'default' : model.name,
                options: [
                  if (id != null)
                    ShioriChoice('default', ko ? '기본값 따르기' : 'Follow default'),
                  for (final option in [ColorModelGlitch.off, ...choices])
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
    final models = ref.watch(installedUpscaleModelsProviderGlitch);
    final choices = ref.watch(colorModelChoicesProviderGlitch);
    Widget row(ColorModelGlitch model) => ModelDownloadRowGlitch(
      id: model.id,
      label: model.label,
      description: model.subtitle(ko),
      selectionStatus: model == selected ? (ko ? '선택됨' : 'Selected') : null,
    );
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
        if (choices == null)
          if (models.hasError)
            ShioriSettingRow(
              title: ko ? '모델 목록을 불러오지 못했습니다' : 'Could not load models',
              subtitle: ko ? '다시 시도' : 'Try again',
              onTap: () => ref.invalidate(installedUpscaleModelsProviderGlitch),
            )
          else
            const Center(child: CircularProgressIndicator())
        else ...[
          ShioriSettingsGroup(
            title: ko ? '설치된 모델' : 'Installed models',
            footer: ko ? '설치된 모델만 위의 컬러화 모델에서 고를 수 있습니다.' : 'Only installed models can be chosen under Color model above.',
            children: [
              for (final model in choices) row(model),
              if (choices.isEmpty)
                ShioriSettingRow(
                  title: ko ? '설치된 모델 없음' : 'No installed models',
                ),
            ],
          ),
          if (choices.length < ColorModelGlitch.models.length)
            ShioriSettingsGroup(
              title: ko ? '다운로드 가능한 모델' : 'Available to download',
              footer: ko
                  ? '모델 파일은 제작자가 공개한 곳(Hugging Face)에서 받습니다.'
                  : 'Model files come from where their authors publish them '
                        '(Hugging Face).',
              children: [
                for (final model in ColorModelGlitch.models)
                  if (!choices.contains(model)) row(model),
              ],
            ),
        ],
        ShioriSettingsGroup(
          title: ko ? '미리 처리' : 'Ahead of reading',
          children: [
            PrefetchAmountTileGlitch(
              provider: colorPrefetchAmountProviderGlitch,
              title: ko ? '미리 컬러화할 수량' : 'Color ahead',
              fallback: 3,
            ),
          ],
        ),
        ShioriSettingsGroup(
          title: ko ? '표시' : 'Display',
          children: [
            for (final option in ColorOptionGlitch.values)
              _ColorOptionTileGlitch(option),
          ],
        ),
        ShioriSettingsGroup(
          title: ko ? '기록 및 저장공간' : 'Activity and storage',
          children: [
            GlitchSettingsLinkRowGlitch(
              route: '/glitchUpscaleLog',
              title: ko ? '모델 로그' : 'Model log',
              subtitle: ko
                  ? '페이지마다 성공 여부와 걸린 시간을 확인합니다.'
                  : 'See whether each page succeeded and how long it took.',
              icon: Symbols.history_rounded,
            ),
            const _ColorCacheTileGlitch(),
          ],
        ),
      ],
    );
  }
}

class _ColorOptionTileGlitch extends ConsumerWidget {
  const _ColorOptionTileGlitch(this.option);
  final ColorOptionGlitch option;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = colorOptionProviderGlitch(option);
    final setting = ref.watch(provider);
    return ShioriSwitchRow(
      title: option.title(context.koGlitch),
      value: setting.value ?? option.defaultValue,
      onChanged: !setting.hasValue
          ? null
          : (value) async {
              try {
                await ref.read(provider.notifier).set(value);
              } catch (_) {
                if (context.mounted) toastSaveFailedGlitch(context);
              }
            },
    );
  }
}

class _ColorCacheTileGlitch extends StatelessWidget {
  const _ColorCacheTileGlitch();

  @override
  Widget build(BuildContext context) {
    final ko = context.koGlitch;
    final title = ko ? '컬러화 캐시 삭제' : 'Delete color cache';
    return ShioriSettingRow(
      destructive: true,
      title: title,
      onTap: () async {
        final confirmed = await showShioriConfirm(
          context,
          title: title,
          message: ko
              ? '컬러화해 둔 페이지를 삭제합니다. 모델과 설정은 유지됩니다.'
              : 'Deletes every colored page. Models and settings are kept.',
          confirmLabel: context.l10n.delete,
          cancelLabel: context.l10n.cancel,
          destructive: true,
        );
        if (confirmed == true) await ColorEngineGlitch.instance.clearCache();
      },
    );
  }
}

String? colorSummaryGlitch(WidgetRef ref, bool ko) =>
    ref.watch(mangaColorProviderGlitch).value?.title(ko);
