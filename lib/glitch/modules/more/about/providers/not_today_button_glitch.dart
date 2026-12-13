import 'package:material_ui/material_ui.dart';
import 'package:mangayomi/glitch/modules/more/about/providers/update_snooze_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/utils/error_toast.dart';
import 'package:shiori/shiori.dart';

/// Closes the update prompt and keeps it away for the rest of the day.
class NotTodayButtonGlitch extends StatelessWidget {
  const NotTodayButtonGlitch({super.key});

  @override
  Widget build(BuildContext context) => ShioriButton.quiet(
    label: context.koGlitch ? '오늘 그만보기' : 'Not today',
    onPressed: () async {
      final navigator = Navigator.of(context);
      try {
        await snoozeUpdatePromptGlitch();
      } catch (error, stackTrace) {
        recordError(error, stack: stackTrace, source: 'update_snooze');
      }
      if (context.mounted) navigator.pop();
    },
  );
}
