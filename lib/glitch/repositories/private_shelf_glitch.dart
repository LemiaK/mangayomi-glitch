import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:isar_community/isar.dart';
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/repositories/category_repository.dart';
import 'package:mangayomi/repositories/db.dart';
import 'package:mangayomi/repositories/manga_repository.dart';

/// A shelf is a library category. The private shelf is the category with this
/// reserved name, one per item type, so sync and backups carry it like any
/// other. It is also saved as a hidden category, for builds that do not know
/// the name. Never show the name: the interface has its own label for it.
const privateShelfNameGlitch = 'glitch:private';

bool isPrivateShelfGlitch(Category category) =>
    category.name == privateShelfNameGlitch;

/// [shelves] without the private one.
List<Category> visibleShelvesGlitch(List<Category> shelves) =>
    shelves.where((shelf) => !isPrivateShelfGlitch(shelf)).toList();

/// The ids of the private shelves. Two devices that each made one before they
/// synced leave more than one per item type.
Set<int> privateShelfIdsGlitch() => isar.categorys
    .filter()
    .nameEqualTo(privateShelfNameGlitch)
    .idProperty()
    .findAllSync()
    .toSet();

bool isPrivateWorkGlitch(Manga work, Set<int> privateShelfIds) =>
    work.categories?.any(privateShelfIds.contains) ?? false;

List<Manga> withoutPrivateWorksGlitch(List<Manga> works) {
  final ids = privateShelfIdsGlitch();
  if (ids.isEmpty) return works;
  return works.where((work) => !isPrivateWorkGlitch(work, ids)).toList();
}

/// The library works on the private shelf of [itemType].
Stream<List<Manga>> watchPrivateWorksGlitch(ItemType itemType) =>
    mangaRepository.watchFavorites(itemType).map((works) {
      final ids = privateShelfIdsGlitch();
      return works.where((work) => isPrivateWorkGlitch(work, ids)).toList();
    });

Future<int> createShelfGlitch(ItemType itemType, String name) async {
  final shelf = Category(
    forItemType: itemType,
    name: name,
    hide: name == privateShelfNameGlitch ? true : null,
    updatedAt: DateTime.now().millisecondsSinceEpoch,
  );
  await categoryRepository.create(shelf);
  return shelf.id!;
}

/// Counts the moves between shelves. A screen that filters rows of its own
/// watches it, so a work leaves the screen the moment it is made private.
final shelfMovesGlitch = ValueNotifier<int>(0);

/// Puts [works], all of [itemType], on the shelves [shelfIds] and adds those
/// not in the library to it.
Future<void> putOnShelvesGlitch(
  List<Manga> works,
  ItemType itemType,
  Iterable<int> shelfIds,
) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  for (final work in works) {
    if (!(work.favorite ?? false)) {
      work
        ..favorite = true
        ..dateAdded = now;
    }
    work
      ..categories = shelfIds.toList()
      ..updatedAt = now;
  }
  await mangaRepository.putAll(works);
  shelfMovesGlitch.value++;
}

/// Moves [works], all of [itemType], to the private shelf and off every other
/// one, making the private shelf first if there is none.
Future<void> putOnPrivateShelfGlitch(
  List<Manga> works,
  ItemType itemType,
) async {
  final existing = categoryRepository
      .getByItemType(itemType)
      .where(isPrivateShelfGlitch)
      .firstOrNull;
  final id =
      existing?.id ?? await createShelfGlitch(itemType, privateShelfNameGlitch);
  await putOnShelvesGlitch(works, itemType, [id]);
}
