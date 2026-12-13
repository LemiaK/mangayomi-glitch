import 'package:mangayomi/glitch/repositories/private_shelf_glitch.dart'; // GLITCH
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
part 'calendar_provider.g.dart';

@riverpod
Stream<List<Manga>> getCalendarStream(Ref ref, {ItemType? itemType}) async* {
  if (itemType == null) {
    yield const [];
    return;
  }
  yield* mangaRepository.watchCalendarFavorites(itemType).map(withoutPrivateWorksGlitch); // GLITCH
}
