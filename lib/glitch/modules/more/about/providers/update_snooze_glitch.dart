import 'dart:io';

import 'package:mangayomi/glitch/services/atomic_json_glitch.dart';
import 'package:path_provider/path_provider.dart';

/// "Not today" on the update prompt that opens by itself: the local day it was
/// pressed, kept in a small file. It holds for any version.
Future<File> _fileGlitch() async => File(
  '${(await getApplicationSupportDirectory()).path}/glitch_update_snooze',
);

String _dayGlitch(DateTime time) => '${time.year}-${time.month}-${time.day}';

Future<void> snoozeUpdatePromptGlitch({DateTime? now}) async =>
    writeTextFileGlitch(await _fileGlitch(), _dayGlitch(now ?? DateTime.now()));

/// Whether to show the update prompt. A check the user starts is not
/// [automatic] and always shows it.
Future<bool> showsUpdatePromptGlitch({
  required bool automatic,
  DateTime? now,
}) async {
  if (!automatic) return true;
  try {
    final day = await (await _fileGlitch()).readAsString();
    return day != _dayGlitch(now ?? DateTime.now());
  } on FileSystemException {
    return true;
  }
}
