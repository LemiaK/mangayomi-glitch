import 'dart:async';
import 'dart:io';

import 'package:bot_toast/bot_toast.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/glitch/modules/library/providers/library_counts_glitch.dart';
import 'package:mangayomi/glitch/modules/library/providers/library_stream_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/private_shelf_screen_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/shelf_view_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/shelf_view_setting_glitch.dart';
import 'package:mangayomi/glitch/modules/more/settings/downloaded_works_glitch.dart';
import 'package:mangayomi/glitch/providers/private_shelf_glitch.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/chapter.dart';
import 'package:mangayomi/models/download.dart';
import 'package:mangayomi/models/history.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/models/settings.dart';
import 'package:mangayomi/models/source.dart';
import 'package:mangayomi/modules/library/providers/isar_providers.dart';
import 'package:mangayomi/modules/more/categories/providers/isar_providers.dart';
import 'package:mangayomi/providers/security_state_provider.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

Manga _work(int id, String name, [List<int>? shelves]) => Manga(
  id: id,
  name: name,
  favorite: true,
  categories: shelves,
  source: null,
  lang: null,
  author: '',
  artist: '',
  genre: const [],
  imageUrl: '',
  link: '',
  status: Status.unknown,
  description: '',
  sourceId: null,
);

Category _shelf(int id, String name, int pos, {bool hide = false}) => Category(
  id: id,
  name: name,
  forItemType: ItemType.manga,
  pos: pos,
  hide: hide,
);

class _Lock extends PrivateShelfLockGlitch {
  _Lock(this.value);
  final bool value;

  @override
  Future<bool> build() async => value;
}

void main() {
  late Directory directory;
  late Isar database;
  setUpAll(() async {
    // The binding blocks HTTP, which fetching the Isar library needs.
    HttpOverrides.global = null;
    await Isar.initializeIsarCore(download: true);
  });
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('shelf-test');
    database = await Isar.open([
      MangaSchema,
      ChapterSchema,
      CategorySchema,
      SettingsSchema,
      SourceSchema,
      DownloadSchema,
      HistorySchema,
    ], directory: directory.path);
    database.writeTxnSync(() => database.settings.putSync(Settings()));
    app.isar = database;
  });
  tearDown(() async {
    await database.close(deleteFromDisk: true);
    await directory.delete(recursive: true);
  });

  Widget host(
    Widget child, {
    bool lock = true,
    Future<bool> Function(String)? authenticate,
    List<Manga> works = const [],
    List<Category> shelves = const [],
  }) => ProviderScope(
    overrides: [
      privateShelfLockProviderGlitch.overrideWith(() => _Lock(lock)),
      deviceLockAvailableProviderGlitch.overrideWith((ref) async => true),
      authenticateProviderGlitch.overrideWithValue(
        authenticate ?? (_) async => false,
      ),
      privateWorksProviderGlitch(ItemType.manga)
          .overrideWith((ref) => Stream.value(works)),
      secureScreenOnProvider.overrideWithValue(false),
      librarySettingsStreamGlitchProvider.overrideWith(
        (ref) => Stream.value(Settings()),
      ),
      libraryCountsGlitchProvider.overrideWith(
        (ref) => Stream.value(const LibraryCountsGlitch({}, 1)),
      ),
      getAllMangaStreamProvider(
        categoryId: null,
        itemType: ItemType.manga,
      ).overrideWith((ref) => Stream.value(works)),
      getMangaCategorieStreamProvider(itemType: ItemType.manga)
          .overrideWith((ref) => Stream.value(shelves)),
    ],
    child: MaterialApp(
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('ko'),
      builder: BotToastInit(),
      home: child,
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  // The database answers on real time, the widgets on the test clock.
  Future<void> settleLive(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  const screen = PrivateShelfScreenGlitch(itemType: ItemType.manga);

  testWidgets('locked shows no work and no count, and asks once', (
    tester,
  ) async {
    var asked = 0;
    await tester.pumpWidget(
      host(
        screen,
        works: [_work(1, 'Hidden work')],
        authenticate: (_) async {
          asked++;
          return false;
        },
      ),
    );
    await settle(tester);
    expect(asked, 1);
    expect(find.text('시크릿 책장'), findsOneWidget);
    expect(find.text('열기'), findsOneWidget);
    expect(find.text('Hidden work'), findsNothing);
    expect(find.textContaining('1'), findsNothing);
  });

  testWidgets('unlock shows covers and the background locks again', (
    tester,
  ) async {
    final prompt = Completer<bool>();
    await tester.pumpWidget(
      host(
        screen,
        works: [_work(1, 'Hidden work')],
        authenticate: (_) => prompt.future,
      ),
    );
    await settle(tester);
    // The prompt itself takes the app off screen.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    prompt.complete(true);
    await settle(tester);
    expect(find.text('Hidden work'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text('Hidden work'), findsNothing);
    expect(find.text('열기'), findsOneWidget);
  });

  testWidgets('a work returns to its shelf, and back with undo', (
    tester,
  ) async {
    final work = _work(1, 'Hidden work', [9, 2]);
    database.writeTxnSync(() {
      database.categorys.putAllSync([
        _shelf(9, privateShelfNameGlitch, 0, hide: true),
        _shelf(2, '액션', 1),
      ]);
      database.mangas.putSync(work);
    });
    List<int>? saved() => database.mangas.getSync(1)!.categories;
    await tester.pumpWidget(host(screen, lock: false, works: [work]));
    await settle(tester);
    await tester.longPress(find.text('Hidden work'));
    await settle(tester);
    expect(find.text('다른 책장으로 옮기기'), findsOneWidget);
    expect(find.text('액션'), findsOneWidget);

    await tester.tap(find.text('원래 책장으로 되돌리기'));
    await settleLive(tester);
    expect(saved(), [2]);
    await tester.tap(find.text('실행 취소'));
    await settleLive(tester);
    expect(saved(), [9, 2]);
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
  });

  testWidgets('the downloads opened from the shelf close when it locks', (
    tester,
  ) async {
    await tester.pumpWidget(host(screen, authenticate: (_) async => true));
    await settleLive(tester);
    await tester.tap(find.byIcon(Symbols.more_vert_rounded));
    await settleLive(tester);
    await tester.tap(find.text('다운로드 작품 정리'));
    await settleLive(tester);
    expect(find.byType(DownloadedWorksScreenGlitch), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settleLive(tester);
    expect(find.byType(DownloadedWorksScreenGlitch), findsNothing);
    expect(find.text('열기'), findsOneWidget);
  });

  testWidgets('with the lock off it opens without asking', (tester) async {
    var asked = 0;
    await tester.pumpWidget(
      host(
        screen,
        lock: false,
        works: [_work(1, 'Hidden work')],
        authenticate: (_) async {
          asked++;
          return true;
        },
      ),
    );
    await settle(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(asked, 0);
    expect(find.text('Hidden work'), findsOneWidget);
  });

  testWidgets('shelf view: secret first, by position, then the unshelved', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        Scaffold(
          body: ShelfViewGlitch(itemType: ItemType.manga, settings: Settings()),
        ),
        works: [
          _work(1, 'On second', [20]),
          _work(2, 'Loose'),
        ],
        shelves: [
          _shelf(20, 'Second', 2),
          _shelf(10, 'First', 1),
          _shelf(30, 'Gone', 0, hide: true),
        ],
      ),
    );
    await settle(tester);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(find.text('Gone'), findsNothing);
    expect(top('시크릿 책장'), lessThan(top('First')));
    expect(top('First'), lessThan(top('Second')));
    expect(top('Second'), lessThan(top('책장 없음')));
    expect(find.text('작품이 없습니다'), findsOneWidget);
    expect(find.byIcon(Symbols.lock_rounded), findsOneWidget);
  });

  test('the shelf view is off by default', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => directory.path);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(await container.read(shelfViewProviderGlitch.future), false);
  });
}
