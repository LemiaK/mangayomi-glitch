import 'package:material_ui/material_ui.dart';
import 'package:shiori/shiori.dart';

/// Bar, that appears at the bottom of the screen when long-pressing (selecting)
/// a Manga/Anime/Novel or Chapter/Episode
class BottomSelectBar extends StatelessWidget {
  final bool isVisible;
  final List<BottomSelectButton> actions;

  const BottomSelectBar({
    super.key,
    required this.isVisible,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.shiori;
    final c = tokens.color;
    final height = tokens.density.rowHeight + ShioriSpace.s16;
    final inset = MediaQuery.paddingOf(context).bottom; // GLITCH: the system navigation bar
    return AnimatedContainer(
      curve: ShioriMotion.standardCurve,
      duration: ShioriMotion.of(context, ShioriMotion.standard),
      height: isVisible ? height + inset : 0, // GLITCH
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.ink3,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(ShioriShape.sheet),
        ),
        border: Border(top: BorderSide(color: c.hairline)),
      ),
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: height,
        maxHeight: height,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: actions,
        ),
      ),
    );
  }
}

/// Button for the BottomSelectBar
class BottomSelectButton extends StatelessWidget {
  final Widget icon;
  final VoidCallback onPressed;

  /// Names the action for screen readers and on hover.
  final String? tooltip;
  final String? label; // GLITCH: shown under the icon

  const BottomSelectButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.label, // GLITCH
  });

  @override
  Widget build(BuildContext context) {
    final c = context.shiori.color;
    return Expanded(
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        color: c.fg,
        icon: label == null // GLITCH
            ? icon
            : Column( // GLITCH
                mainAxisSize: MainAxisSize.min, // GLITCH
                children: [ // GLITCH
                  icon, // GLITCH
                  Text(label!, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.shiori.text.meta.copyWith(color: c.fg)), // GLITCH
                ], // GLITCH
              ), // GLITCH
        style: IconButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ShioriShape.card),
          ),
          minimumSize: Size.fromHeight(context.shiori.density.rowHeight),
        ),
      ),
    );
  }
}
