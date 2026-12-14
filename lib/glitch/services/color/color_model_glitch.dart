import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/repositories/title_settings_files_glitch.dart';
import 'package:mangayomi/glitch/services/atomic_json_glitch.dart';
import 'package:mangayomi/glitch/services/file_setting_glitch.dart';
import 'package:mangayomi/glitch/services/upscale/model_store_glitch.dart';
import 'package:path_provider/path_provider.dart';

/// Whether this device can colour pages; tests can say otherwise.
bool colorSupportedGlitch = Abi.current() == Abi.androidArm64;

/// The models that colour black-and-white pages on this device.
enum ColorModelGlitch {
  off(0, ''),
  v6(30, 'Manga Light Colorizer V6'),
  unet(31, 'ColorUNet Manga 61M'),
  int8(32, 'Manga Colorization INT8');

  const ColorModelGlitch(this.id, this.label);

  /// Its id in the model store.
  final int id;
  final String label;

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
      final installed = ref.watch(installedUpscaleModelsProviderGlitch).value;
      return installed?.contains(model.id) == true
          ? model
          : ColorModelGlitch.off;
    });
