import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/services/atomic_json_glitch.dart';
import 'package:mangayomi/glitch/services/file_setting_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shiori/shiori.dart';

/// Whether the libraries show shelves instead of tabs and a grid. One switch
/// for all three, off until turned on.
final shelfViewProviderGlitch =
    AsyncNotifierProvider<ShelfViewSettingGlitch, bool>(
      ShelfViewSettingGlitch.new,
    );

class ShelfViewSettingGlitch extends AsyncNotifier<bool>
    with SerialWritesGlitch<bool> {
  Future<File> _file() async => File(
    '${(await getApplicationSupportDirectory()).path}/glitch_shelf_view',
  );

  @override
  Future<bool> build() async {
    try {
      return await (await _file()).readAsString() == 'true';
    } on FileSystemException {
      return false;
    }
  }

  Future<void> set(bool value) => writeGlitch(() async {
    await writeTextFileGlitch(await _file(), '$value');
    return value;
  });
}

class ShelfViewSwitchGlitch extends ConsumerWidget {
  const ShelfViewSwitchGlitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ShioriSwitchRow(
      title: context.koGlitch ? '책장으로 보기' : 'View as shelves',
      value: ref.watch(shelfViewProviderGlitch).value ?? false,
      onChanged: (value) =>
          ref.read(shelfViewProviderGlitch.notifier).set(value),
    );
  }
}
