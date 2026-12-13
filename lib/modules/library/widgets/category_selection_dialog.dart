import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/modules/library/widgets/shelf_picker_glitch.dart'; // GLITCH
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/library/providers/library_state_provider.dart';
import 'package:mangayomi/modules/manga/detail/providers/state_providers.dart';

void showCategorySelectionDialog({
  required BuildContext context,
  required WidgetRef ref,
  required ItemType itemType,
  Manga? singleManga,
  List<Manga>? bulkMangas,
}) {
  assert(
    (singleManga != null) ^ (bulkMangas != null),
    "Provide either singleManga or bulkMangas, not both.",
  );
  final bool isBulk = bulkMangas != null;
  showShelfPickerGlitch( // GLITCH
    context, // GLITCH
    itemType: itemType, // GLITCH
    works: bulkMangas ?? [singleManga!], // GLITCH
    bulk: isBulk, // GLITCH
    onSaved: () { // GLITCH
      if (isBulk) { // GLITCH
        ref.read(mangasListStateProvider.notifier).clear();
        ref.read(isLongPressedStateProvider.notifier).update(false);
      } // GLITCH
    }, // GLITCH
  ); // GLITCH
}
