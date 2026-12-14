import 'dart:io';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/glitch/providers/private_shelf_glitch.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/library/providers/library_state_provider.dart';
import 'package:mangayomi/modules/library/widgets/category_selection_dialog.dart';
import 'package:mangayomi/modules/manga/detail/providers/state_providers.dart';
import 'package:mangayomi/providers/storage_provider.dart';
import 'package:mangayomi/repositories/category_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

import 'package:mangayomi/l10n/generated/app_localizations.dart';

void main() {
  late Directory directory;
  late Isar db;
  var locked = true;
  var passes = false;
  var asked = 0;

  setUpAll(() async {
    // Before the test binding, which blocks the download.
    await Isar.initializeIsarCore(download: true);
    TestWidgetsFlutterBinding.ensureInitialized();
  });
  setUp(() async {
    directory = Directory.systemTemp.createTempSync('shelf_picker');
    db = await StorageProvider().initDB(directory.path);
    app.isar = db;
    locked = true;
    passes = false;
    asked = 0;
  });
  tearDown(() async {
    await db.close(deleteFromDisk: true);
    directory.deleteSync(recursive: true);
  });

  Category shelf(String name) {
    final category = Category(
      forItemType: ItemType.manga,
      name: name,
      updatedAt: 0,
    );
    db.writeTxnSync(() => db.categorys.putSync(category));
    return category;
  }

  Manga work(String link, {List<int>? categories, bool favorite = false}) {
    final manga = Manga(
      source: null,
      author: '',
      artist: '',
      genre: const [],
      imageUrl: '',
      lang: null,
      link: link,
      name: link,
      status: Status.unknown,
      description: '',
      sourceId: 1,
      categories: categories,
      favorite: favorite,
    );
    db.writeTxnSync(() => db.mangas.putSync(manga));
    return manga;
  }

  // The database answers on real time, the widgets on the test clock.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  late ProviderContainer container;

  Future<void> open(
    WidgetTester tester, {
    Manga? single,
    List<Manga>? bulk,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          privateShelfNeedsUnlockProviderGlitch.overrideWith(
            (ref) async => locked,
          ),
          authenticateProviderGlitch.overrideWithValue((reason) async {
            asked++;
            return passes;
          }),
        ],
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: BotToastInit(),
          home: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              ref.watch(mangasListStateProvider);
              ref.watch(isLongPressedStateProvider);
              return TextButton(
                onPressed: () => showCategorySelectionDialog(
                  context: context,
                  ref: ref,
                  itemType: ItemType.manga,
                  singleManga: single,
                  bulkMangas: bulk,
                ),
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  bool checked(WidgetTester tester, String title) => tester
      .widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, title))
      .value!;

  Future<void> tap(WidgetTester tester, String text) async {
    // On real time, so that the app's one database write queue never belongs
    // to a finished test's clock.
    await tester.runAsync(() => tester.tap(find.text(text)));
    await settle(tester);
  }

  // Lets the toast's timer run out.
  Future<void> finish(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('the secret shelf excludes the others', (tester) async {
    shelf('액션');
    await open(tester, single: work('a'));
    expect(checked(tester, '기본'), isTrue);
    expect(find.byIcon(Symbols.lock_rounded), findsOneWidget);

    await tap(tester, '액션');
    await tap(tester, '시크릿 책장');
    expect(checked(tester, '시크릿 책장'), isTrue);
    expect(checked(tester, '액션'), isFalse);
    expect(checked(tester, '기본'), isFalse);

    await tap(tester, '액션');
    expect(checked(tester, '시크릿 책장'), isFalse);
    expect(checked(tester, '액션'), isTrue);
  });

  testWidgets('leaving the locked secret shelf needs the unlock', (
    tester,
  ) async {
    final secret = shelf(privateShelfNameGlitch);
    final manga = work('a', categories: [secret.id!], favorite: true);
    await open(tester, single: manga);
    expect(checked(tester, '시크릿 책장'), isTrue);
    expect(find.text(privateShelfNameGlitch), findsNothing);

    await tap(tester, '기본');
    await tap(tester, '저장');
    expect(asked, 1);
    expect(db.mangas.getSync(manga.id!)!.categories, [secret.id]);

    passes = true;
    await tap(tester, '저장');
    expect(asked, 2);
    expect(db.mangas.getSync(manga.id!)!.categories, isEmpty);
    expect(find.text("'기본' 책장에 넣었습니다"), findsOneWidget);
    await finish(tester);
  });

  testWidgets('off the secret shelf a work is on its old shelves', (
    tester,
  ) async {
    locked = false;
    final secret = shelf(privateShelfNameGlitch);
    final action = shelf('액션');
    final manga = work(
      'a',
      categories: [secret.id!, action.id!],
      favorite: true,
    );
    await open(tester, single: manga);
    expect(checked(tester, '액션'), isFalse);

    await tap(tester, '시크릿 책장');
    expect(checked(tester, '액션'), isTrue);
    await tap(tester, '저장');
    expect(db.mangas.getSync(manga.id!)!.categories, [action.id]);
    await finish(tester);
  });

  testWidgets('without the lock the secret shelf opens freely', (tester) async {
    locked = false;
    final secret = shelf(privateShelfNameGlitch);
    final manga = work('a', categories: [secret.id!], favorite: true);
    await open(tester, single: manga);
    expect(find.byIcon(Symbols.visibility_off_rounded), findsOneWidget);

    await tap(tester, '기본');
    await tap(tester, '저장');
    expect(asked, 0);
    expect(db.mangas.getSync(manga.id!)!.categories, isEmpty);
    await finish(tester);
  });

  testWidgets('a work is taken out of the library from here', (tester) async {
    final manga = work('a', favorite: true);
    await open(tester, single: manga);
    await tester.ensureVisible(find.text('보관함에서 빼기'));
    await tester.pumpAndSettle();
    await tap(tester, '보관함에서 빼기');
    expect(db.mangas.getSync(manga.id!)!.favorite, isFalse);
    expect(find.text('책장 고르기'), findsNothing);
    await finish(tester);
  });

  testWidgets('a new shelf is selected', (tester) async {
    final manga = work('a');
    await open(tester, single: manga);
    await tap(tester, '시크릿 책장');
    await tap(tester, '새 책장 만들기');
    await tester.enterText(find.byType(TextField), '액션');
    await settle(tester);
    await tap(tester, '만들기');
    expect(checked(tester, '액션'), isTrue);
    expect(checked(tester, '시크릿 책장'), isFalse);

    await tap(tester, '넣기');
    final saved = db.mangas.getSync(manga.id!)!;
    expect(saved.favorite, isTrue);
    expect(saved.categories, [
      categoryRepository.getByItemType(ItemType.manga).single.id,
    ]);
    expect(find.text("'액션' 책장에 넣었습니다"), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a bulk save clears the selection', (tester) async {
    final action = shelf('액션');
    final works = [
      work('a', categories: [action.id!], favorite: true),
      work('b', favorite: true),
    ];
    await open(tester, bulk: works);
    container.read(mangasListStateProvider.notifier).update(works.first);
    container.read(isLongPressedStateProvider.notifier).update(true);
    // A shelf only some of them are on starts selected.
    expect(checked(tester, '액션'), isTrue);

    await tap(tester, '저장');
    expect(container.read(mangasListStateProvider), isEmpty);
    expect(container.read(isLongPressedStateProvider), isFalse);
    for (final manga in works) {
      expect(db.mangas.getSync(manga.id!)!.categories, [action.id]);
    }
    await finish(tester);
  });
}
