import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mangayomi/glitch/modules/more/about/providers/update_snooze_glitch.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';

class _Paths extends PathProviderPlatform {
  _Paths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  test(
    'the prompt stays away for the day, but not from a manual check',
    () async {
      final directory = await Directory.systemTemp.createTemp('update-snooze-');
      final previous = PathProviderPlatform.instance;
      PathProviderPlatform.instance = _Paths(directory.path);
      addTearDown(() async {
        PathProviderPlatform.instance = previous;
        await directory.delete(recursive: true);
      });
      final today = DateTime(2026, 12, 14, 9);

      Future<bool> shows(DateTime now, {bool automatic = true}) =>
          showsUpdatePromptGlitch(automatic: automatic, now: now);

      expect(await shows(today), isTrue);
      await snoozeUpdatePromptGlitch(now: today);
      expect(await shows(DateTime(2026, 12, 14, 23, 59)), isFalse);
      expect(await shows(DateTime(2026, 12, 15)), isTrue);
      expect(await shows(today, automatic: false), isTrue);
    },
  );
}
