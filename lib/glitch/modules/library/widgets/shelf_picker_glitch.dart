import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mangayomi/glitch/providers/private_shelf_glitch.dart';
import 'package:mangayomi/glitch/utils/locale_glitch.dart';
import 'package:mangayomi/glitch/utils/toast_glitch.dart';
import 'package:mangayomi/models/category.dart';
import 'package:mangayomi/models/manga.dart';
import 'package:mangayomi/modules/library/widgets/library_entry_utils.dart';
import 'package:mangayomi/modules/more/categories/widgets/custom_textfield.dart';
import 'package:mangayomi/repositories/category_repository.dart';
import 'package:mangayomi/repositories/manga_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// Asks which shelf [works], all of [itemType], go on and puts them there.
/// Nothing is added when the sheet is dismissed. [bulk] is an edit of a
/// selection in the library; [onSaved] runs once that or one work is saved.
/// [unlocked] is for works picked on the secret shelf while it is open.
Future<void> showShelfPickerGlitch(
  BuildContext context, {
  required ItemType itemType,
  required List<Manga> works,
  bool bulk = false,
  bool unlocked = false,
  VoidCallback? onSaved,
}) => showShioriSheet<void>(
  context,
  title: context.koGlitch ? '책장 고르기' : 'Choose a shelf',
  builder: (_) => ShelfPickerGlitch(
    itemType: itemType,
    works: works,
    bulk: bulk,
    unlocked: unlocked,
    onSaved: onSaved,
  ),
);

class ShelfPickerGlitch extends ConsumerStatefulWidget {
  const ShelfPickerGlitch({
    super.key,
    required this.itemType,
    required this.works,
    this.bulk = false,
    this.unlocked = false,
    this.onSaved,
  });

  final ItemType itemType;
  final List<Manga> works;
  final bool bulk;
  final bool unlocked;
  final VoidCallback? onSaved;

  @override
  ConsumerState<ShelfPickerGlitch> createState() => _ShelfPickerGlitchState();
}

class _ShelfPickerGlitchState extends ConsumerState<ShelfPickerGlitch> {
  late final Stream<List<Category>> _shelves = categoryRepository
      .watchByItemType(widget.itemType);
  late final Stream<List<Manga>> _library = mangaRepository.watchFavorites(
    widget.itemType,
  );

  final _selected = <int>{};

  /// The shelves the works are on, or were on before they were made secret.
  final _original = <int>{};
  late final bool _wasSecret;
  late bool _secret;
  late final bool _inLibrary;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _inLibrary = widget.bulk || (widget.works.single.favorite ?? false);
    final privateIds = privateShelfIdsGlitch();
    _wasSecret = widget.works.any(
      (work) => isPrivateWorkGlitch(work, privateIds),
    );
    _secret = _wasSecret;
    if (!_inLibrary) return;
    final shelves = visibleShelvesGlitch(
      categoryRepository.getByItemType(widget.itemType),
    );
    // A selection starts with every shelf any of it is on, so saving puts all
    // of it there; a single work keeps the hidden shelves it is on.
    final kept = widget.bulk ? _listed(shelves) : shelves;
    final on = {for (final work in widget.works) ...?work.categories};
    _original.addAll(kept.map((shelf) => shelf.id!).where(on.contains));
    if (!_secret) _selected.addAll(_original);
  }

  /// A work already in the library is not offered its hidden shelves.
  List<Category> _listed(List<Category> shelves) =>
      (_inLibrary
            ? shelves.where((shelf) => !(shelf.hide ?? false)).toList()
            : [...shelves])
        ..sort((a, b) => (a.pos ?? 0).compareTo(b.pos ?? 0));

  Future<void> _newShelf() async {
    final ko = context.koGlitch;
    final name = await promptCategoryName(
      context,
      title: ko ? '새 책장' : 'New shelf',
      confirmLabel: ko ? '만들기' : 'Create',
      existing: categoryRepository.getByItemType(widget.itemType),
    );
    if (name == null || !mounted) return;
    final id = await createShelfGlitch(widget.itemType, name);
    if (!mounted) return;
    setState(() {
      _secret = false;
      _selected.add(id);
    });
  }

  Future<void> _save() async {
    final ko = context.koGlitch;
    setState(() => _saving = true);
    if (_wasSecret &&
        !_secret &&
        !widget.unlocked &&
        (ref.read(privateShelfNeedsUnlockProviderGlitch).value ?? true)) {
      final passed = await ref.read(authenticateProviderGlitch)(
        ko
            ? '시크릿 책장에서 꺼내려면 잠금을 해제하세요'
            : 'Unlock to move this off the secret shelf',
      );
      if (!mounted) return;
      if (!passed) {
        setState(() => _saving = false);
        return;
      }
    }
    await _commit(
      () => _secret
          ? putOnPrivateShelfGlitch(widget.works, widget.itemType)
          : putOnShelvesGlitch(widget.works, widget.itemType, _selected),
      _savedMessage(ko),
    );
  }

  Future<void> _takeOut() async {
    setState(() => _saving = true);
    await _commit(
      () => mangaRepository.save(
        widget.works.single
          ..favorite = false
          ..dateAdded = 0,
      ),
      context.koGlitch ? '보관함에서 뺐습니다' : 'Removed from the library',
    );
  }

  Future<void> _commit(Future<void> Function() write, String message) async {
    try {
      await write();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      toastSaveFailedGlitch(context);
      return;
    }
    widget.onSaved?.call();
    if (mounted) Navigator.pop(context);
    botToast(message, second: 3);
  }

  String _savedMessage(bool ko) {
    if (_secret) {
      return ko ? '시크릿 책장에 넣었습니다' : 'Added to the secret shelf';
    }
    final names = [
      for (final shelf in categoryRepository.getByItemType(widget.itemType))
        if (_selected.contains(shelf.id)) shelf.name!,
    ];
    final first = names.firstOrNull ?? (ko ? '기본' : 'Default');
    final more = names.length - 1;
    if (ko) {
      return more > 0 ? "'$first' 외 $more개 책장에 넣었습니다" : "'$first' 책장에 넣었습니다";
    }
    return more > 0 ? 'Added to “$first” and $more more' : 'Added to “$first”';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.shiori;
    final ko = context.koGlitch;
    final error = Theme.of(context).colorScheme.error;
    final locked =
        ref.watch(privateShelfNeedsUnlockProviderGlitch).value ?? true;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: StreamBuilder(
            stream: _shelves,
            builder: (context, shelves) => StreamBuilder(
              stream: _library,
              builder: (context, library) {
                final works = withoutPrivateWorksGlitch(library.data ?? []);
                return ListView(
                  shrinkWrap: true,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: ShioriSpace.s8,
                      ),
                      child: Material(
                        color: tokens.color.ink2,
                        borderRadius: BorderRadius.circular(ShioriShape.card),
                        clipBehavior: Clip.antiAlias,
                        child: _row(
                          leading: ShioriIcon(
                            locked
                                ? Symbols.lock_rounded
                                : Symbols.visibility_off_rounded,
                          ),
                          title: ko ? '시크릿 책장' : 'Secret shelf',
                          subtitle: ko
                              ? '메인 화면에 표지가 보이지 않습니다'
                              : 'Covers stay off the main screens',
                          value: _secret,
                          inset: ShioriSpace.s8,
                          onTap: () => setState(() {
                            _secret = !_secret;
                            _selected.clear();
                            if (!_secret) _selected.addAll(_original);
                          }),
                        ),
                      ),
                    ),
                    const SizedBox(height: ShioriSpace.s8),
                    _row(
                      leading: const ShioriIcon(Symbols.home_rounded),
                      title: ko ? '기본' : 'Default',
                      subtitle: ko
                          ? '책장 없이 메인 화면에 보입니다'
                          : 'On the main screen, on no shelf',
                      value: !_secret && _selected.isEmpty,
                      autofocus: true,
                      onTap: () => setState(() {
                        _secret = false;
                        _selected.clear();
                      }),
                    ),
                    for (final shelf in _listed(shelves.data ?? []))
                      _shelfRow(shelf, [
                        for (final work in works)
                          if (work.categories?.contains(shelf.id) ?? false)
                            work,
                      ]),
                    ListTile(
                      leading: const SizedBox(
                        width: _Covers.width,
                        child: ShioriIcon(Symbols.add_rounded),
                      ),
                      title: Text(ko ? '새 책장 만들기' : 'New shelf'),
                      onTap: _newShelf,
                    ),
                    ListTile(
                      leading: const SizedBox(
                        width: _Covers.width,
                        child: ShioriIcon(Symbols.edit_rounded),
                      ),
                      title: Text(ko ? '책장 편집' : 'Edit shelves'),
                      onTap: () {
                        context.push(
                          '/categories',
                          extra: (true, widget.itemType.index),
                        );
                        Navigator.pop(context);
                      },
                    ),
                    if (_inLibrary && !widget.bulk)
                      ListTile(
                        leading: SizedBox(
                          width: _Covers.width,
                          child: ShioriIcon(
                            Symbols.heart_minus_rounded,
                            color: error,
                          ),
                        ),
                        title: Text(
                          ko ? '보관함에서 빼기' : 'Remove from library',
                          style: TextStyle(color: error),
                        ),
                        onTap: _saving ? null : _takeOut,
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(ShioriSpace.s16),
          child: ShioriButton(
            label: _inLibrary ? (ko ? '저장' : 'Save') : (ko ? '넣기' : 'Add'),
            onPressed: _saving ? null : _save,
          ),
        ),
      ],
    );
  }

  Widget _shelfRow(Category shelf, List<Manga> works) => _row(
    key: ValueKey(shelf.id),
    leading: _Covers(works.take(3).toList()),
    title: shelf.name!,
    subtitle: context.koGlitch
        ? '작품 ${works.length}개'
        : '${works.length} ${works.length == 1 ? 'title' : 'titles'}',
    value: _selected.contains(shelf.id),
    onTap: () => setState(() {
      _secret = false;
      if (!_selected.remove(shelf.id)) _selected.add(shelf.id!);
    }),
  );

  /// [inset] is how far the row already sits from the sheet's edge, so that
  /// every row's content lines up.
  Widget _row({
    Key? key,
    required Widget leading,
    required String title,
    required String subtitle,
    required bool value,
    required VoidCallback onTap,
    bool autofocus = false,
    double inset = 0,
  }) => CheckboxListTile(
    key: key,
    autofocus: autofocus,
    contentPadding: EdgeInsets.symmetric(horizontal: ShioriSpace.s16 - inset),
    secondary: SizedBox(width: _Covers.width, child: leading),
    title: Text(title),
    subtitle: Text(subtitle),
    value: value,
    onChanged: _saving ? null : (_) => onTap(),
  );
}

/// Up to three covers of the works on a shelf, overlapping.
class _Covers extends ConsumerWidget {
  const _Covers(this.works);

  static const width = 56.0;
  static const _coverWidth = 32.0;
  static const _step = (width - _coverWidth) / 2;

  final List<Manga> works;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (works.isEmpty) return const ShioriIcon(Symbols.folder_rounded);
    final color = context.shiori.color;
    return ExcludeSemantics(
      child: SizedBox(
        height: _coverWidth / coverAspect,
        child: Stack(
          children: [
            // The first work is drawn last, on top.
            for (var i = works.length - 1; i >= 0; i--)
              Positioned(
                left: i * _step,
                top: 0,
                bottom: 0,
                width: _coverWidth,
                child: Container(
                  foregroundDecoration: BoxDecoration(
                    border: Border.all(color: color.ink1),
                    borderRadius: BorderRadius.circular(ShioriShape.cover),
                  ),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: color.ink3,
                    borderRadius: BorderRadius.circular(ShioriShape.cover),
                  ),
                  child: Image(
                    image: resolveCoverImage(works[i], ref),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.expand(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
