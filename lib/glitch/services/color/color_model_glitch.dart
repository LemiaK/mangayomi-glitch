import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/providers/prefetch_amount_glitch.dart';
import 'package:mangayomi/glitch/repositories/title_settings_files_glitch.dart';
import 'package:mangayomi/glitch/services/atomic_json_glitch.dart';
import 'package:mangayomi/glitch/services/file_setting_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';
import 'package:path_provider/path_provider.dart';

/// Whether this device can colour pages; tests can say otherwise.
bool colorSupportedGlitch = Abi.current() == Abi.androidArm64;

/// The models that colour black-and-white pages on this device.
enum ColorModelGlitch {
  off(0, '', ''),
  v6(30, 'Manga Light Colorizer V6', 'Light V6'),
  unet(31, 'ColorUNet Manga 61M', 'ColorUNet'),
  int8(32, 'Manga Colorization INT8', 'INT8');

  const ColorModelGlitch(this.id, this.label, this.short);

  /// Its id in the model store.
  final int id;
  final String label;

  /// The name laid over a page.
  final String short;

  static const models = [v6, unet, int8];

  static ColorModelGlitch? parse(String text) =>
      values.where((model) => model.name == text).firstOrNull;

  String title(bool ko) => this == off ? (ko ? '끄기' : 'Off') : label;

  String subtitle(bool ko) => switch (this) {
    off => ko ? '원본 이미지로 보기' : 'View original images',
    v6 => ko ? '색이 가장 자연스러움 · 비상업적 사용 (CC BY-NC-SA 4.0, sharky172)' : 'Most natural colors · non-commercial use (CC BY-NC-SA 4.0, sharky172)',
    unet =>
      ko ? '옅고 깔끔한 색 · MIT (PianoNic)' : 'Pale, clean colors · MIT (PianoNic)',
    int8 =>
      ko
          ? '용량이 가장 작고 색이 진함 · 라이선스 미확인 (lookx2)'
          : 'Smallest file, strong colors · license not stated (lookx2)',
  };
}

Future<File> _file(String name) async =>
    File('${(await getApplicationSupportDirectory()).path}/$name');

/// The model for every series that has no choice of its own.
final mangaColorProviderGlitch =
    AsyncNotifierProvider<MangaColorSettingGlitch, ColorModelGlitch>(
      MangaColorSettingGlitch.new,
    );

class MangaColorSettingGlitch extends AsyncNotifier<ColorModelGlitch>
    with SerialWritesGlitch<ColorModelGlitch> {
  static const fileName = 'glitch_manga_color';

  @override
  Future<ColorModelGlitch> build() async {
    try {
      return ColorModelGlitch.parse(
            await (await _file(fileName)).readAsString(),
          ) ??
          ColorModelGlitch.off;
    } catch (_) {
      return ColorModelGlitch.off;
    }
  }

  Future<void> set(ColorModelGlitch value) => writeGlitch(() async {
    await writeTextFileGlitch(await _file(fileName), value.name);
    return value;
  });
}

/// One series' own choice; null follows [mangaColorProviderGlitch].
final mangaColorOverrideProviderGlitch =
    AsyncNotifierProvider.family<
      MangaColorOverrideGlitch,
      ColorModelGlitch?,
      int
    >(MangaColorOverrideGlitch.new);

class MangaColorOverrideGlitch extends AsyncNotifier<ColorModelGlitch?> {
  MangaColorOverrideGlitch(this.mangaId);
  final int mangaId;

  static Future<void> resetAll() => mangaUpscaleWritesGlitch.run(() async {
    final folder = Directory((await _file(mangaColorOverridesDirGlitch)).path);
    if (await folder.exists()) await folder.delete(recursive: true);
  });

  Future<File> _own() => _file('$mangaColorOverridesDirGlitch/$mangaId');

  @override
  Future<ColorModelGlitch?> build() async {
    try {
      return ColorModelGlitch.parse(await (await _own()).readAsString());
    } on FileSystemException {
      return null;
    }
  }

  Future<void> set(ColorModelGlitch? value) =>
      mangaUpscaleWritesGlitch.run(() async {
        await future;
        final file = await _own();
        if (value != null) {
          await writeTextFileGlitch(file, value.name);
        } else if (await file.exists()) {
          await file.delete();
        }
        if (ref.mounted) state = AsyncData(value);
      });
}

/// The models to offer wherever one is picked: the downloaded ones. Null
/// until it is known which those are.
final colorModelChoicesProviderGlitch = Provider<List<ColorModelGlitch>?>((
  ref,
) {
  final installed = ref.watch(installedUpscaleModelsProviderGlitch).value;
  if (installed == null) return null;
  return [
    for (final model in ColorModelGlitch.models)
      if (installed.contains(model.id)) model,
  ];
});

/// How many pages after the current one are colored ahead of time.
final colorPrefetchAmountProviderGlitch =
    AsyncNotifierProvider<ColorPrefetchAmountGlitch, int>(
      ColorPrefetchAmountGlitch.new,
    );

class ColorPrefetchAmountGlitch extends PrefetchAmountNotifierGlitch {
  ColorPrefetchAmountGlitch() : super('glitch_color_prefetch', 3);
}

/// What the reader shows about coloring.
enum ColorOptionGlitch {
  label,
  queue;

  bool get defaultValue => this == label;
  String title(bool ko) => switch (this) {
    label => ko ? '컬러화 문구 표시' : 'Show color label',
    queue => ko ? '컬러화 대기 표시' : 'Show color queue',
  };
}

final colorOptionProviderGlitch =
    AsyncNotifierProvider.family<
      ColorOptionSettingGlitch,
      bool,
      ColorOptionGlitch
    >(ColorOptionSettingGlitch.new);

class ColorOptionSettingGlitch extends AsyncNotifier<bool>
    with SerialWritesGlitch<bool> {
  ColorOptionSettingGlitch(this.option);
  final ColorOptionGlitch option;
  String get _name => 'glitch_color_${option.name}';

  @override
  Future<bool> build() async {
    try {
      return switch (await (await _file(_name)).readAsString()) {
        'true' => true,
        'false' => false,
        _ => option.defaultValue,
      };
    } on FileSystemException {
      return option.defaultValue;
    }
  }

  Future<void> set(bool value) => writeGlitch(() async {
    await writeTextFileGlitch(await _file(_name), '$value');
    return value;
  });
}

/// What is chosen for a series, downloaded or not.
final requestedMangaColorProviderGlitch =
    Provider.family<ColorModelGlitch, int?>((ref, mangaId) {
      if (!colorSupportedGlitch) return ColorModelGlitch.off;
      final own = mangaId == null
          ? null
          : ref.watch(mangaColorOverrideProviderGlitch(mangaId)).value;
      return own ??
          ref.watch(mangaColorProviderGlitch).value ??
          ColorModelGlitch.off;
    });

/// The model that colours a series' pages now: off until it is downloaded.
final effectiveMangaColorProviderGlitch =
    Provider.family<ColorModelGlitch, int?>((ref, mangaId) {
      final model = ref.watch(requestedMangaColorProviderGlitch(mangaId));
      if (model == ColorModelGlitch.off) return model;
      final choices = ref.watch(colorModelChoicesProviderGlitch);
      return choices?.contains(model) == true ? model : ColorModelGlitch.off;
    });

/// Whether a series' model is chosen but not on this device.
final mangaColorMissingProviderGlitch = Provider.family<bool, int?>((
  ref,
  mangaId,
) {
  final model = ref.watch(requestedMangaColorProviderGlitch(mangaId));
  if (model == ColorModelGlitch.off) return false;
  final choices = ref.watch(colorModelChoicesProviderGlitch);
  return choices != null && !choices.contains(model);
});
