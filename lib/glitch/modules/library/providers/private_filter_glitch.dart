import 'package:mangayomi/glitch/repositories/private_shelf_glitch.dart';
import 'package:mangayomi/repositories/manga_repository.dart';

/// [rows] without those whose work, found by [mangaIdOf], is on the secret
/// shelf.
List<T> withoutPrivateRowsGlitch<T>(
  List<T> rows,
  int? Function(T row) mangaIdOf,
) {
  final shelves = privateShelfIdsGlitch();
  if (shelves.isEmpty) return rows;
  final hidden = {
    for (final work
        in mangaRepository
            .getAllByIds(rows.map(mangaIdOf).nonNulls.toSet().toList())
            .nonNulls)
      if (isPrivateWorkGlitch(work, shelves)) work.id,
  };
  return rows.where((row) => !hidden.contains(mangaIdOf(row))).toList();
}
