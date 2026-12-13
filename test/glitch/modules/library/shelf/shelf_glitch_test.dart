import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:isar_community/isar.dart';
import 'package:mangayomi/glitch/modules/library/providers/library_counts_glitch.dart';
import 'package:mangayomi/glitch/modules/library/providers/library_stream_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/private_shelf_screen_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/shelf_view_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/shelf_view_setting_glitch.dart';
import 'package:mangayomi/glitch/providers/private_shelf_glitch.dart';
import 'package:mangayomi/l10n/generated/app_localizations.dart';
import 'package:mangayomi/l10n/l10n_delegates.dart';
import 'package:mangayomi/main.dart' as app;
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/chapter.dart';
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
      home: child,
    ),
  );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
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
