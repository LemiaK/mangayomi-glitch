@Timeout(Duration(minutes: 5))
library;

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/glitch/modules/history/providers/history_data_glitch.dart';
import 'package:mangayomi/glitch/modules/library/providers/private_filter_glitch.dart';
import 'package:mangayomi/glitch/repositories/private_shelf_glitch.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/models/sync_preference.dart';
import 'package:mangayomi/modules/library/providers/isar_providers.dart';
import 'package:mangayomi/repositories/category_repository.dart';

void main() {
  late Isar database;
  late Directory directory;

  setUpAll(() async {
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    try {
      await Isar.initializeIsarCore(download: true);
    } finally {
      HttpOverrides.global = overrides;
    }
  });

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('mangayomi-shelf-');
    database = await Isar.open(
      [
        MangaSchema,
        ChapterSchema,
        CategorySchema,
        HistorySchema,
        SettingsSchema,
        SourceSchema,
        SyncPreferenceSchema,
      ],
      directory: directory.path,
      name: 'private_shelf_glitch_test',
    );
    app.isar = database;
  });

  tearDown(() async {
    await database.close(deleteFromDisk: true);
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Manga work(String name) => Manga(
    source: 'Source',
    author: '',
    artist: '',
    genre: const [],
    imageUrl: null,
    lang: 'en',
    link: '/$name',
    name: name,
    status: Status.ongoing,
    description: '',
    sourceId: 1,
    favorite: true,
  );

  Future<(Manga, Manga)> seed() async {
    final open = work('open');
    final secret = work('secret');
    await database.writeTxn(() => database.mangas.putAll([open, secret]));
    await putOnPrivateShelfGlitch([secret], ItemType.manga);
    return (open, secret);
  }

  test('a work returns from the secret shelf to where it was', () async {
    final shelf = await createShelfGlitch(ItemType.manga, 'Reading');
    final gone = await createShelfGlitch(ItemType.manga, 'Gone');
    final moved = work('moved')..categories = [shelf, gone];
    await database.writeTxn(() => database.mangas.put(moved));

    await putOnPrivateShelfGlitch([moved], ItemType.manga);
    // A second time must not lose where it was.
    await putOnPrivateShelfGlitch([moved], ItemType.manga);
    await database.writeTxn(() => database.categorys.delete(gone));

    final saved = (await database.mangas.get(moved.id!))!;
    expect(isPrivateWorkGlitch(saved, privateShelfIdsGlitch()), isTrue);
    expect(originalShelvesGlitch(saved).map((s) => s.name), ['Reading']);

    await takeOffPrivateShelfGlitch(saved);

    expect((await database.mangas.get(moved.id!))!.categories, [shelf]);
  });

  test('lists split into secret rows and the others', () async {
    final (open, secret) = await seed();
    final ids = [open.id!, secret.id!];

    expect(withoutPrivateRowsGlitch(ids, (id) => id), [open.id]);
    expect(withoutPrivateRowsGlitch(ids, (id) => id, secret: true), [
      secret.id,
    ]);
  });

  test('reordering a list keeps the places of what it leaves out', () {
    expect(mergeOrderGlitch([1, 2, 3, 4], [4, 1, 3]), [4, 2, 1, 3]);
  });

  test('the secret shelf is made once per item type and not listed', () async {
    await putOnPrivateShelfGlitch([work('a')], ItemType.manga);
    await putOnPrivateShelfGlitch([work('b')], ItemType.manga);
    await putOnPrivateShelfGlitch([
      work('c')..itemType = ItemType.anime,
    ], ItemType.anime);

    expect(privateShelfIdsGlitch(), hasLength(2));
    expect(
      await categoryRepository.watchByItemType(ItemType.manga).first,
      isEmpty,
    );
  });

  test('withoutPrivateWorksGlitch leaves secret works out', () async {
    final (open, secret) = await seed();

    expect(withoutPrivateWorksGlitch([open, secret]), [open]);
  });

  test('the library stream leaves secret works out', () async {
    await seed();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final provider = getAllMangaWithoutCategoriesStreamProvider(
      itemType: ItemType.manga,
    );
    final all = getAllMangaStreamProvider(
      categoryId: null,
      itemType: ItemType.manga,
    );
    container.listen(provider, (_, _) {});
    container.listen(all, (_, _) {});

    expect((await container.read(all.future)).map((m) => m.name), ['open']);
    expect((await container.read(provider.future)).map((m) => m.name), [
      'open',
    ]);
  });

  test('the history list leaves secret works out', () async {
    final (open, secret) = await seed();
    for (final manga in [open, secret]) {
      await database.writeTxn(() async {
        final chapter = Chapter(mangaId: manga.id, name: '1')
          ..manga.value = manga;
        await database.chapters.put(chapter);
        await chapter.manga.save();
        final history = History(
          itemType: ItemType.manga,
          chapterId: chapter.id,
          mangaId: manga.id,
          date: '1',
        )..chapter.value = chapter;
        await database.historys.put(history);
        await history.chapter.save();
      });
    }
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final provider = historyDataGlitchProvider((ItemType.manga, ''));
    container.listen(provider, (_, _) {});

    final data = await container.read(provider.future);
    expect(data.entries.map((h) => h.mangaId), [open.id]);
    expect(data.mangas.keys, [open.id]);
  });
}
