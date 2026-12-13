import 'package:mangayomi/glitch/repositories/private_shelf_glitch.dart';
import 'package:mangayomi/repositories/manga_repository.dart';

/// [rows] without those whose work, found by [mangaIdOf], is on the secret
/// shelf, or only those with [secret].
List<T> withoutPrivateRowsGlitch<T>(
  List<T> rows,
  int? Function(T row) mangaIdOf, {
  bool secret = false,
}) {
  final shelves = privateShelfIdsGlitch();
  if (shelves.isEmpty) return secret ? [] : rows;
  final private = {
    for (final work
        in mangaRepository
            .getAllByIds(rows.map(mangaIdOf).nonNulls.toSet().toList())
            .nonNulls)
      if (isPrivateWorkGlitch(work, shelves)) work.id,
  };
  return rows
      .where((row) => private.contains(mangaIdOf(row)) == secret)
      .toList();
}

/// [all] with [shown], some of it in a new order, put back into the places
/// those ids had, so that what a list leaves out keeps its own place.
List<int> mergeOrderGlitch(List<int> all, List<int> shown) {
  final next = shown.iterator;
  final moved = shown.toSet();
  return [
    for (final id in all)
      if (moved.contains(id) && next.moveNext()) next.current else id,
  ];
}
