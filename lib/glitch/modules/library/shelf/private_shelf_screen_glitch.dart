import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mangayomi/glitch/modules/library/providers/library_stream_glitch.dart';
import 'package:mangayomi/glitch/modules/library/shelf/shelf_grid_glitch.dart';
import 'package:mangayomi/glitch/modules/more/settings/downloaded_works_glitch.dart';
import 'package:mangayomi/glitch/providers/private_shelf_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/more/download_queue/download_queue_screen.dart';
import 'package:mangayomi/modules/widgets/error_state.dart';
import 'package:mangayomi/providers/l10n_providers.dart';
import 'package:mangayomi/providers/security_state_provider.dart';
import 'package:mangayomi/router/router.dart';
import 'package:mangayomi/services/secure_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// Opens the secret shelf of [itemType] over the whole app.
void openPrivateShelfGlitch(BuildContext context, ItemType itemType) {
  Navigator.of(
    context,
    rootNavigator: true,
  ).push(createRoute(page: PrivateShelfScreenGlitch(itemType: itemType)));
}

/// Names the pages that close with the shelf.
const _overShelf = 'glitchOverPrivateShelf';

String privateShelfTitleGlitch(BuildContext context) =>
    context.koGlitch ? '시크릿 책장' : 'Secret shelf';

/// The secret shelf of one item type. It opens locked unless the lock is off.
class PrivateShelfScreenGlitch extends ConsumerStatefulWidget {
  const PrivateShelfScreenGlitch({super.key, required this.itemType});

  final ItemType itemType;

  @override
  ConsumerState<PrivateShelfScreenGlitch> createState() =>
      _PrivateShelfScreenGlitchState();
}

class _PrivateShelfScreenGlitchState
    extends ConsumerState<PrivateShelfScreenGlitch>
    with WidgetsBindingObserver {
  late final ProviderContainer _container;
  bool _unlocked = false;
  bool _authenticating = false;
  bool _asked = false;

  @override
  void initState() {
    super.initState();
    _container = ProviderScope.containerOf(context, listen: false);
    WidgetsBinding.instance.addObserver(this);
    SecureScreen.apply(true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SecureScreen.apply(_container.read(secureScreenOnProvider));
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The system's unlock prompt takes the app off screen too.
    if (_authenticating ||
        (state != AppLifecycleState.hidden &&
            state != AppLifecycleState.paused)) {
      return;
    }
    if (!(ref.read(privateShelfNeedsUnlockProviderGlitch).value ?? true)) {
      return;
    }
    // What is left open over the shelf would sit on the locked screen.
    Navigator.of(context).popUntil(
      (route) => route is! PopupRoute && route.settings.name != _overShelf,
    );
    setState(() => _unlocked = false);
  }

  /// Opens [page], which names the works on the shelf, until the shelf locks.
  void _openOver(Widget page) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: _overShelf),
      builder: (_) => page,
    ),
  );

  Future<bool> _authenticate(String reason) async {
    if (_authenticating) return false;
    _authenticating = true;
    try {
      return await ref.read(authenticateProviderGlitch)(reason);
    } finally {
      _authenticating = false;
    }
  }

  Future<void> _unlock() async {
    final passed = await _authenticate(
      context.koGlitch ? '시크릿 책장 열기' : 'Open the secret shelf',
    );
    if (passed && mounted) setState(() => _unlocked = true);
  }

  Future<void> _setLock(bool value) async {
    final passed = await _authenticate(
      context.koGlitch ? '시크릿 책장 잠금 바꾸기' : 'Change the secret shelf lock',
    );
    if (!mounted) return;
    if (!passed) {
      // Whoever could not pass does not keep the open shelf either.
      setState(() => _unlocked = false);
      return;
    }
    // Open already, so turning the lock on does not lock the screen at once.
    setState(() => _unlocked = true);
    await ref.read(privateShelfLockProviderGlitch.notifier).set(value);
  }

  @override
  Widget build(BuildContext context) {
    final needsUnlock = ref.watch(privateShelfNeedsUnlockProviderGlitch);
    final locks = needsUnlock.value ?? true;
    final open = !locks || _unlocked;
    if (!_asked && needsUnlock.hasValue) {
      _asked = true;
      if (locks) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _unlock();
        });
      }
    }
    final title = privateShelfTitleGlitch(context);
    return Scaffold(
      appBar: AppBar(
        title: open ? Text(title) : null,
        actions: [if (open) _ShelfMenu(onLock: _setLock, onOpen: _openOver)],
      ),
      body: open
          ? _works()
          : ShioriEmptyState(
              icon: Symbols.lock_rounded,
              title: title,
              actionLabel: context.koGlitch ? '열기' : 'Open',
              onAction: _unlock,
            ),
    );
  }

  // Watched only while open: a locked screen reads nothing about the shelf.
  Widget _works() => Consumer(
    builder: (context, ref, _) {
      final works = ref.watch(privateWorksProviderGlitch(widget.itemType));
      final settings = ref.watch(librarySettingsStreamGlitchProvider).value;
      if (works.hasError) return ErrorState(detail: works.error.toString());
      final entries = works.value;
      if (entries == null || settings == null) {
        return const Center(child: ShioriLoading());
      }
      if (entries.isEmpty) {
        return ShioriEmptyState(
          icon: Symbols.shelves,
          title: context.koGlitch
              ? '시크릿 책장이 비어 있습니다'
              : 'The secret shelf is empty',
          message: context.koGlitch
              ? '보관함에서 작품을 길게 누르고 "책장"을 고르면 여기로 옮길 수 있습니다.'
              : 'Long-press a work in the library and choose "Shelf" to move it here.',
        );
      }
      return ShelfGridGlitch(
        works: entries,
        itemType: widget.itemType,
        settings: settings,
      );
    },
  );
}

/// The open shelf's menu: the downloads of its works, which the download
/// screens leave out, and whether it asks for the device lock.
class _ShelfMenu extends ConsumerStatefulWidget {
  const _ShelfMenu({required this.onLock, required this.onOpen});

  final ValueChanged<bool> onLock;
  final ValueChanged<Widget> onOpen;

  @override
  ConsumerState<_ShelfMenu> createState() => _ShelfMenuState();
}

class _ShelfMenuState extends ConsumerState<_ShelfMenu> {
  final _menu = MenuController();

  Widget _page({
    required IconData icon,
    required String title,
    required Widget page,
  }) => SizedBox(
    width: 300,
    child: ShioriSettingRow(
      icon: icon,
      title: title,
      onTap: () {
        _menu.close();
        widget.onOpen(page);
      },
    ),
  );

  @override
  Widget build(BuildContext context) {
    final hasLock = ref.watch(deviceLockAvailableProviderGlitch).value ?? false;
    final wanted = ref.watch(privateShelfLockProviderGlitch).value ?? true;
    return MenuAnchor(
      controller: _menu,
      menuChildren: [
        _page(
          icon: Symbols.download_rounded,
          title: context.l10n.download_queue,
          page: const DownloadQueueScreen(secret: true),
        ),
        _page(
          icon: Symbols.folder_delete_rounded,
          title: context.koGlitch ? '다운로드 작품 정리' : 'Downloaded works',
          page: DownloadedWorksScreenGlitch(
            openWork: (id) =>
                widget.onOpen(DownloadedChaptersScreenGlitch(mangaId: id)),
          ),
        ),
        SizedBox(
          width: 300,
          child: ShioriSwitchRow(
            title: context.koGlitch ? '기기 잠금으로 보호' : 'Protect with device lock',
            subtitle: hasLock
                ? null
                : context.koGlitch
                ? '기기 화면 잠금을 설정하면 쓸 수 있습니다'
                : 'Set up a screen lock on this device to use it',
            value: hasLock && wanted,
            onChanged: hasLock
                ? (value) {
                    _menu.close();
                    widget.onLock(value);
                  }
                : null,
          ),
        ),
      ],
      builder: (context, controller, _) => IconButton(
        tooltip: MaterialLocalizations.of(context).moreButtonTooltip,
        icon: const Icon(Symbols.more_vert_rounded),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}
