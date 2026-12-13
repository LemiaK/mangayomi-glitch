import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/modules/library/providers/library_stream_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/private_shelf_screen_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/shelf_grid_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/shelf_works_glitch.dart';
import 'package:mangayomi/glitch/providers/private_shelf_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/library/providers/library_state_provider.dart';
import 'package:mangayomi/modules/library/widgets/library_entry_utils.dart';
import 'package:mangayomi/modules/more/categories/providers/isar_providers.dart';
import 'package:mangayomi/modules/widgets/error_state.dart';
import 'package:mangayomi/router/router.dart';
import 'package:mangayomi/utils/platform_utils.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// The shelves that show, in the order they show: by position, without the
/// hidden and the private ones.
List<Category> orderedShelvesGlitch(List<Category> shelves) =>
    visibleShelvesGlitch(shelves).where((s) => !(s.hide ?? false)).toList()
      ..sort((a, b) => (a.pos ?? 0).compareTo(b.pos ?? 0));

bool _isUnshelved(Manga work) => work.categories?.isEmpty ?? true;

/// The library as shelves: the secret one, closed, then each category as a row
/// of covers, then the works without one.
class ShelfViewGlitch extends ConsumerWidget {
  const ShelfViewGlitch({
    super.key,
    required this.itemType,
    required this.settings,
  });

  final ItemType itemType;
  final Settings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final works = shelfWorksGlitch(ref, itemType, settings);
    final shelves = ref.watch(
      getMangaCategorieStreamProvider(itemType: itemType),
    );
    final error = works.error ?? shelves.error;
    if (error != null) return ErrorState(detail: error.toString());
    final entries = works.value;
    final categories = shelves.value;
    if (entries == null || categories == null) {
      return const Center(child: ShioriLoading());
    }

    // One pass over the library, however many shelves there are.
    final byShelf = <int, List<Manga>>{};
    final unshelved = <Manga>[];
    for (final work in entries) {
      if (_isUnshelved(work)) unshelved.add(work);
      for (final id in work.categories ?? const <int>[]) {
        (byShelf[id] ??= []).add(work);
      }
    }
    final rows = <({int? id, String name, List<Manga> works})>[
      for (final shelf in orderedShelvesGlitch(categories))
        (
          id: shelf.id,
          name: shelf.name ?? '',
          works: byShelf[shelf.id] ?? const [],
        ),
      if (unshelved.isNotEmpty)
        (
          id: null,
          name: context.koGlitch ? '책장 없음' : 'No shelf',
          works: unshelved,
        ),
    ];

    return ListView.builder(
      key: PageStorageKey('shelves-${itemType.name}'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: ShioriSpace.s8)
          .add(pageBottomInsets(context)),
      itemCount: rows.length + 1 + (rows.isEmpty ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == 0) return _SecretRow(itemType: itemType);
        // Nothing but the secret shelf: say so rather than end there.
        if (rows.isEmpty) {
          return ShioriEmptyState(
            compact: true,
            icon: Symbols.shelves,
            title: context.koGlitch ? '작품이 없습니다' : 'No works',
          );
        }
        final row = rows[index - 1];
        return _Shelf(
          key: ValueKey(row.id),
          shelfId: row.id,
          name: row.name,
          works: row.works,
          itemType: itemType,
          settings: settings,
        );
      },
    );
  }
}

/// The secret shelf, always closed here: no covers and no count.
class _SecretRow extends ConsumerWidget {
  const _SecretRow({required this.itemType});

  final ItemType itemType;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locked =
        ref.watch(privateShelfNeedsUnlockProviderGlitch).value ?? true;
    return ListTile(
      autofocus: isTv,
      minTileHeight: context.shiori.density.minTarget,
      leading: Icon(
        locked ? Symbols.lock_rounded : Symbols.visibility_off_rounded,
        semanticLabel: locked ? (context.koGlitch ? '잠김' : 'Locked') : null,
      ),
      title: Text(
        privateShelfTitleGlitch(context),
        style: context.shiori.text.row,
      ),
      trailing: const Icon(Symbols.chevron_right_rounded),
      onTap: () => openPrivateShelfGlitch(context, itemType),
    );
  }
}

/// One shelf: its name, how many works it holds, and their covers in a row.
class _Shelf extends ConsumerWidget {
  const _Shelf({
    super.key,
    required this.shelfId,
    required this.name,
    required this.works,
    required this.itemType,
    required this.settings,
  });

  final int? shelfId;
  final String name;
  final List<Manga> works;
  final ItemType itemType;
  final Settings settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.shiori;
    final muted = tokens.text.row.copyWith(color: tokens.color.fgMuted);
    final comfortable =
        ref.watch(
          libraryDisplayTypeStateProvider(
            itemType: itemType,
            settings: settings,
          ),
        ) ==
        DisplayType.comfortableGrid;
    final width = isTv ? 150.0 : 112.0;
    // The title under a comfortable cover grows with the text size.
    final height =
        width / 0.69 +
        (comfortable ? MediaQuery.textScalerOf(context).scale(20) : 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          minTileHeight: tokens.density.minTarget,
          title: Text(name, style: tokens.text.row),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${works.length}',
                semanticsLabel: context.koGlitch
                    ? '작품 ${works.length}개'
                    : '${works.length} works',
                style: muted,
              ),
              const Icon(Symbols.chevron_right_rounded),
            ],
          ),
          onTap: () => Navigator.of(context, rootNavigator: true).push(
            createRoute(
              page: ShelfScreenGlitch(
                itemType: itemType,
                shelfId: shelfId,
                name: name,
              ),
            ),
          ),
        ),
        if (works.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: ShioriSpace.s16,
              vertical: ShioriSpace.s8,
            ),
            child: Text(
              context.koGlitch ? '작품이 없습니다' : 'No works',
              style: muted,
            ),
          )
        else
          SizedBox(
            height: height,
            // A mouse drags the row, as a finger does.
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context)
                  .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
              child: ListView.builder(
                key: PageStorageKey('shelf-${itemType.name}-$shelfId'),
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: ShioriSpace.s8),
                itemExtent: width,
                itemCount: works.length,
                itemBuilder: (_, index) {
                  final work = works[index];
                  return ShelfCardGlitch(
                    key: ValueKey(work.id),
                    work: work,
                    itemType: itemType,
                    settings: settings,
                    // Selecting brings back the normal grid, with its actions.
                    onLongPress: () =>
                        handleLongOrSecondaryTap(false, ref, work),
                  );
                },
              ),
            ),
          ),
        const SizedBox(height: ShioriSpace.s16),
      ],
    );
  }
}

/// All the works of one shelf, or of none when [shelfId] is null.
class ShelfScreenGlitch extends ConsumerWidget {
  const ShelfScreenGlitch({
    super.key,
    required this.itemType,
    required this.shelfId,
    required this.name,
  });

  final ItemType itemType;
  final int? shelfId;
  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(librarySettingsStreamGlitchProvider).value;
    final works = settings == null
        ? null
        : shelfWorksGlitch(ref, itemType, settings).value
              ?.where(
                (work) => shelfId == null
                    ? _isUnshelved(work)
                    : work.categories?.contains(shelfId) ?? false,
              )
              .toList();
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: works == null
          ? const Center(child: ShioriLoading())
          : works.isEmpty
          ? ShioriEmptyState(
              icon: Symbols.shelves,
              title: context.koGlitch ? '작품이 없습니다' : 'No works',
            )
          : ShelfGridGlitch(
              works: works,
              itemType: itemType,
              settings: settings!,
            ),
    );
  }
}
