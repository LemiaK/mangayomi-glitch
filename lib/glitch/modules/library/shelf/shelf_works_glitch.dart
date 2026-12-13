import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/modules/library/providers/library_counts_glitch.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/modules/library/providers/isar_providers.dart';
import 'package:mangayomi/modules/library/providers/library_filter_provider.dart';
import 'package:mangayomi/modules/library/providers/library_state_provider.dart';
import 'package:mangayomi/modules/more/providers/downloaded_only_state_provider.dart';

/// The library of [itemType] as its grid lists it, with the filters and the
/// sort applied. There is no search: a search shows the normal grid.
AsyncValue<List<Manga>> shelfWorksGlitch(
  WidgetRef ref,
  ItemType itemType,
  Settings settings,
) {
  final all = ref.watch(
    getAllMangaStreamProvider(categoryId: null, itemType: itemType),
  );
  return all.whenData((works) {
    const none = <Manga>[];
    final sort = ref.watch(
      sortLibraryMangaStateProvider(itemType: itemType, settings: settings),
    );
    final sortType = sort.index ?? 0;
    final entries = ref.watch(
      filteredLibraryMangaProvider(
        data: works,
        downloadFilterType: ref.watch(
          mangaFilterDownloadedStateProvider(
            itemType: itemType,
            mangaList: none,
            settings: settings,
          ),
        ),
        unreadFilterType: ref.watch(
          mangaFilterUnreadStateProvider(
            itemType: itemType,
            mangaList: none,
            settings: settings,
          ),
        ),
        startedFilterType: ref.watch(
          mangaFilterStartedStateProvider(
            itemType: itemType,
            mangaList: none,
            settings: settings,
          ),
        ),
        bookmarkedFilterType: ref.watch(
          mangaFilterBookmarkedStateProvider(
            itemType: itemType,
            mangaList: none,
            settings: settings,
          ),
        ),
        completedFilterType: ref.watch(
          mangaFilterCompletedStateProvider(
            itemType: itemType,
            mangaList: none,
            settings: settings,
          ),
        ),
        trackingFilterType: ref.watch(
          mangaFilterTrackingStateProvider(
            itemType: itemType,
            mangaList: none,
            settings: settings,
          ),
        ),
        sortType: sortType,
        downloadedOnly: ref.watch(downloadedOnlyStateProvider),
        searchQuery: '',
        ignoreFiltersOnSearch: false,
        sourceIds: ref
            .watch(
              mangaFilterSourceStateProvider(
                mangaList: works,
                itemType: itemType,
                settings: settings,
              ),
            )
            .$2,
        settings: settings,
      ),
    );
    if (!(sort.reverse ?? false)) return entries;
    if (sortType != 3) return entries.reversed.toList();
    return sortByUnreadCount(
      entries,
      unreadCountOf: (work) => libraryUnreadCountGlitch(ref, work, settings),
      descending: true,
    );
  });
}
