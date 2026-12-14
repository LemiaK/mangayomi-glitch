import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

import 'package:mangayomi/glitch/services/upscale/upscale_glitch.dart';
import 'package:mangayomi/glitch/services/color/color_model_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/upscale_log_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/glitch/utils/toast_glitch.dart';
import 'package:mangayomi/utils/platform_utils.dart';

class UpscaleLogScreenGlitch extends StatefulWidget {
  const UpscaleLogScreenGlitch({super.key, this.store});

  final UpscaleLogStoreGlitch? store;

  @override
  State<UpscaleLogScreenGlitch> createState() => _UpscaleLogScreenGlitchState();
}

class _UpscaleLogScreenGlitchState extends State<UpscaleLogScreenGlitch> {
  late final _store = widget.store ?? UpscaleLogStoreGlitch.instance;
  late Future<void> _loading = _store.load();
  bool _saving = false;

  Future<void> _save(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
    } catch (_) {
      if (mounted) toastSaveFailedGlitch(context);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clear() async {
    final ko = context.koGlitch;
    final confirmed = await showShioriConfirm(
      context,
      title: ko ? '모델 로그를 모두 삭제할까요?' : 'Delete all model logs?',
      message: ko
          ? '이 기기에 저장된 업스케일 기록이 삭제됩니다.'
          : 'The upscale history saved on this device will be deleted.',
      confirmLabel: ko ? '로그 삭제' : 'Delete logs',
      destructive: true,
    );
    if (confirmed && mounted) await _save(_store.clear);
  }

  @override
  Widget build(BuildContext context) {
    final ko = context.koGlitch;
    return Scaffold(
      appBar: AppBar(title: Text(ko ? '모델 로그' : 'Model log')),
      body: FutureBuilder<void>(
        future: _loading,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return ListView(
              padding: pageInsets(context),
              children: [
                ShioriSettingRow(
                  title: ko ? '로그를 불러오지 못했습니다' : 'Could not load logs',
                  subtitle: ko ? '다시 시도' : 'Try again',
                  icon: Symbols.refresh_rounded,
                  onTap: () => setState(() => _loading = _store.load()),
                ),
              ],
            );
          }
          return ListenableBuilder(
            listenable: _store,
            builder: (context, child) {
              final entries = _store.entries;
              return ListView.builder(
                padding: pageInsets(context),
                itemCount: entries.isEmpty ? 2 : entries.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return ShioriSettingsGroup(
                      children: [
                        CheckboxListTile(
                          title: Text(
                            ko ? '모델 로그 기록' : 'Record model activity',
                          ),
                          subtitle: Text(
                            ko ? '체크한 동안 업스케일과 컬러화 결과를 이 기기에 저장합니다.' : 'Save upscale and color results on this device while checked.',
                          ),
                          value: _store.enabled,
                          onChanged: _saving
                              ? null
                              : (value) => _save(
                                  () => _store.setEnabled(value == true),
                                ),
                        ),
                        if (entries.isNotEmpty)
                          ShioriSettingRow(
                            title: ko ? '로그 모두 삭제' : 'Delete all logs',
                            icon: Symbols.delete_rounded,
                            destructive: true,
                            enabled: !_saving,
                            onTap: _saving ? null : _clear,
                          ),
                      ],
                    );
                  }
                  if (entries.isEmpty) {
                    return ShioriSettingRow(
                      title: ko ? '저장된 로그 없음' : 'No saved logs',
                      subtitle: _store.enabled
                          ? (ko
                                ? '다음 처리 결과부터 여기에 표시됩니다.'
                                : 'Results appear here after the next page.')
                          : (ko
                                ? '모델 로그 기록을 켜면 결과가 저장됩니다.'
                                : 'Turn on Record model activity to save results.'),
                      icon: Symbols.history_rounded,
                    );
                  }
                  return _UpscaleLogRow(entries[index - 1]);
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _UpscaleLogRow extends StatelessWidget {
  const _UpscaleLogRow(this.entry);

  final UpscaleLogEntryGlitch entry;

  @override
  Widget build(BuildContext context) {
    final ko = context.koGlitch;
    final scheme = Theme.of(context).colorScheme;
    final success = entry.failure == null;
    final mode = MangaUpscaleModeGlitch.fromNative(entry.mode);
    final color = ColorModelGlitch.models
        .where((model) => model.id == entry.mode)
        .firstOrNull;
    final model =
        color?.label ??
        (mode == MangaUpscaleModeGlitch.off
            ? (ko ? '알 수 없는 모델' : 'Unknown model')
            : mode.title(ko));
    final backend = switch (entry.backend) {
      'assistant' => ko ? '글리치 어시스턴트' : 'Glitch Assistant',
      'npu' => 'NPU',
      'metalfx' => 'MetalFX',
      'not_started' => ko ? '처리 시작 전' : 'Before processing',
      _ => ko ? '이 기기' : 'This device',
    };
    final time = entry.time.toLocal();
    final locale = Localizations.localeOf(context).toLanguageTag();
    final format = DateFormat.yMd(locale);
    final timestamp = MediaQuery.alwaysUse24HourFormatOf(context)
        ? format.add_Hms().format(time)
        : format.add_jms().format(time);
    final status = success ? (ko ? '성공' : 'Success') : (ko ? '실패' : 'Failed');
    final reason = switch (entry.failure) {
      null => null,
      'model_missing' => ko ? '모델 파일 없음' : 'Model files missing',
      'size_limit' => ko ? '이미지 크기 제한' : 'Image size limit',
      'unsupported' => ko ? '지원하지 않는 이미지 또는 모델' : 'Unsupported image or model',
      'remote' => ko ? '서버 처리 실패' : 'Server processing failed',
      'remote_only' => ko ? '서버 연결 필요' : 'Server connection needed',
      'source' => ko ? '원본 이미지가 없거나 변경됨' : 'Source image missing or changed',
      'memory' => ko ? '메모리 부족' : 'Not enough memory',
      'color' => ko ? '컬러화 처리 실패' : 'Coloring failed',
      _ => ko ? '업스케일 처리 실패' : 'Upscale processing failed',
    };
    final requested = MangaUpscaleModeGlitch.fromNative(
      entry.requestedMode ?? 0,
    );
    return ListTile(
      leading: Icon(
        success ? Symbols.check_circle_rounded : Symbols.error_rounded,
        color: success ? scheme.onSurfaceVariant : scheme.error,
      ),
      title: Text('$model · $status'),
      subtitle: Text(
        [
          '$backend · ${entry.elapsed.inMilliseconds} ms',
          timestamp,
          if (requested != mode && requested.nativeMode > 0)
            '${ko ? '요청한 모델' : 'Requested model'} · ${requested.title(ko)}',
          ?reason,
        ].join('\n'),
      ),
    );
  }
}
