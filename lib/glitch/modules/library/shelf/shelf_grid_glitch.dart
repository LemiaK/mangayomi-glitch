import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/library/providers/library_source_badge_provider.dart';
import 'package:mangayomi/modules/library/providers/library_state_provider.dart';
import 'package:mangayomi/modules/library/widgets/category_selection_dialog.dart';
import 'package:mangayomi/modules/library/widgets/continue_reader_button.dart';
import 'package:mangayomi/modules/library/widgets/library_entry_utils.dart';
import 'package:mangayomi/modules/widgets/bottom_text_widget.dart';
import 'package:mangayomi/modules/widgets/cover_hero.dart';
import 'package:mangayomi/modules/widgets/cover_view_widget.dart';
import 'package:mangayomi/modules/widgets/gridview_widget.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// Offers to move [work] to another shelf.
void showShelfMoveGlitch(
  BuildContext context,
  WidgetRef ref,
  Manga work,
  ItemType itemType,
) {
  showShioriSheet<void>(
    context,
    title: work.name,
    builder: (sheet) => ShioriSettingRow(
      icon: Symbols.drive_file_move_rounded,
      title: context.koGlitch ? '책장 옮기기' : 'Move to shelf',
      onTap: () {
        Navigator.pop(sheet);
        showCategorySelectionDialog(
          context: context,
          ref: ref,
          itemType: itemType,
          singleManga: work,
        );
      },
    ),
  );
}

/// A library card, as the library's grid draws it.
class ShelfCardGlitch extends ConsumerWidget {
  const ShelfCardGlitch({
    super.key,
    required this.work,
    required this.itemType,
    required this.settings,
    required this.onLongPress,
    this.autofocus = false,
    this.hero = false,
  });

  final Manga work;
  final ItemType itemType;
  final Settings settings;
  final VoidCallback onLongPress;
  final bool autofocus;

  /// Only one card per series on a screen may fly to the detail page.
  final bool hero;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final display = ref.watch(
      libraryDisplayTypeStateProvider(itemType: itemType, settings: settings),
    );
    final comfortable = display == DisplayType.comfortableGrid;
    final showLanguage = ref.watch(
      libraryLanguageStateProvider(itemType: itemType, settings: settings),
    );
    final continueButton = ref.watch(
      libraryShowContinueReadingButtonStateProvider(
        itemType: itemType,
        settings: settings,
      ),
    );
    final source = ref.watch(librarySourceBadgeProvider)
        ? work.source ?? ''
        : '';
    final name = work.name ?? '';
    return Padding(
      padding: const EdgeInsets.all(ShioriSpace.s4 / 2),
      child: Semantics(
        label: name,
        button: true,
        child: CoverViewWidget(
          autofocus: autofocus,
          heroTag: hero && work.id != null ? coverHeroTag(work.id!) : null,
          isComfortableGrid: comfortable,
          bottomTextWidget: BottomTextWidget(
            maxLines: 1,
            text: name,
            isComfortableGrid: comfortable,
          ),
          image: resolveCoverImage(work, ref),
          onTap: () => onTapEntry(
            isLongPressed: false,
            ref: ref,
            context: context,
            entry: work,
          ),
          onLongPress: onLongPress,
          onSecondaryTap: onLongPress,
          children: [
            Stack(
              children: [
                PositionedDirectional(
                  top: ShioriSpace.s4,
                  start: ShioriSpace.s4,
                  child: LibraryBadgeWidget(
                    entry: work,
                    showLocal: ref.watch(
                      libraryLocalSourceStateProvider(
                        itemType: itemType,
                        settings: settings,
                      ),
                    ),
                    showDownloaded: ref.watch(
                      libraryDownloadedChaptersStateProvider(
                        itemType: itemType,
                        settings: settings,
                      ),
                    ),
                    settings: settings,
                  ),
                ),
                if (showLanguage && (work.lang?.isNotEmpty ?? false))
                  PositionedDirectional(
                    top: ShioriSpace.s4,
                    end: ShioriSpace.s4,
                    child: EntryBadgeChip(label: work.lang!.toUpperCase()),
                  ),
              ],
            ),
            if (display == DisplayType.compactGrid ||
                display == DisplayType.list)
              BottomTextWidget(text: name),
            if (continueButton)
              PositionedDirectional(
                bottom: ShioriSpace.s8,
                end: ShioriSpace.s8,
                child: ContinueReaderButton(entry: work, settings: settings),
              ),
            if (source.isNotEmpty)
              PositionedDirectional(
                bottom: ShioriSpace.s4,
                start: ShioriSpace.s4,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: EntryBadgeChip(label: source),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The library's grid of [works], with a long press that moves a work.
class ShelfGridGlitch extends ConsumerWidget {
  const ShelfGridGlitch({
    super.key,
    required this.works,
    required this.itemType,
    required this.settings,
  });

  final List<Manga> works;
  final ItemType itemType;
  final Settings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final display = ref.watch(
      libraryDisplayTypeStateProvider(itemType: itemType, settings: settings),
    );
    return GridViewWidget(
      gridSize: ref.watch(libraryGridSizeStateProvider(itemType: itemType)),
      childAspectRatio: display == DisplayType.comfortableGrid ? 0.642 : 0.69,
      itemCount: works.length,
      itemBuilder: (_, index) {
        final work = works[index];
        return ShelfCardGlitch(
          key: ValueKey(work.id),
          work: work,
          itemType: itemType,
          settings: settings,
          autofocus: isTv && index == 0,
          hero: true,
          // The grid's context and ref outlive a card that moves away.
          onLongPress: () => showShelfMoveGlitch(context, ref, work, itemType),
        );
      },
    );
  }
}
