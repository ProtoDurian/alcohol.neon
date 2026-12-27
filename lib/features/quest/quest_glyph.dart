import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'quest_style.dart';

/// The friend quest mockup's own line icons, drawn from its SVG symbols so
/// the screens match it stroke for stroke.
enum QuestGlyphKind {
  check,
  today,
  group,
  bell,
  back,
  plus,
  share,
  paste,
  leaf,
  leafEmpty,
  sliders,
  chat,
  link,
  nfc,
  pen,
  addFriend,
}

const _paths = <QuestGlyphKind, String>{
  QuestGlyphKind.check:
      '<path d="M5 13.5c1.6 1 3 2.6 4 4.7C11.5 12 14.8 8 20 5" fill="none" stroke="#C" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/>',
  QuestGlyphKind.today:
      '<path d="M20 11.5V12a8 8 0 1 1-4.5-7.2M8.5 11.5l3 3L20.5 5.5" fill="none" stroke="#C" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>',
  QuestGlyphKind.group:
      '<g fill="#C"><circle cx="8.5" cy="8" r="3.5"/><circle cx="16.5" cy="8.5" r="3"/><path d="M1.5 19c0-4 3-6 7-6s7 2 7 6zM17 19c0-2.6-.8-4.6-2.2-6 4-.5 7.7 1.5 7.7 6z"/></g>',
  QuestGlyphKind.bell:
      '<path d="M4 13l2.5-8h11L20 13v6H4zM4 13h5c0 4 6 4 6 0h5" fill="none" stroke="#C" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>',
  QuestGlyphKind.back:
      '<path d="M15 5l-7 7 7 7" fill="none" stroke="#C" stroke-width="2.3" stroke-linecap="round" stroke-linejoin="round"/>',
  QuestGlyphKind.plus:
      '<path d="M12 5v14M5 12h14" fill="none" stroke="#C" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>',
  QuestGlyphKind.share:
      '<path d="M12 15V3.5M7.5 7.5L12 3.5l4.5 4M6 11.5H5v9h14v-9h-1" fill="none" stroke="#C" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
  QuestGlyphKind.paste:
      '<path d="M8 5H5.5v15.5h13V5H16M8.5 3.5h7v4h-7z" fill="none" stroke="#C" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
  QuestGlyphKind.leaf:
      '<path d="M5 18C3.5 9 10 4 20.5 3.5 21 14 15 20.5 6.5 18.5z" fill="#C"/><path d="M3.5 21C7 15 10.5 11.5 15 9" fill="none" stroke="#G" stroke-width="1.5" stroke-linecap="round"/>',
  QuestGlyphKind.leafEmpty:
      '<path d="M5 18C3.5 9 10 4 20.5 3.5 21 14 15 20.5 6.5 18.5z" fill="none" stroke="#C" stroke-width="1.6" stroke-dasharray="2.5 2.5"/>',
  QuestGlyphKind.sliders:
      '<g fill="none" stroke="#C" stroke-width="2" stroke-linecap="round"><path d="M4 8h7M17 8h3M4 16h3M13 16h7"/><circle cx="14" cy="8" r="3"/><circle cx="10" cy="16" r="3"/></g>',
  QuestGlyphKind.chat:
      '<path d="M12 4c5 0 9 3.2 9 7.2s-4 7.2-9 7.2c-1 0-2-.1-2.9-.4L4.5 20l1-3.5C4 15.2 3 13.3 3 11.2 3 7.2 7 4 12 4z" fill="#C"/>',
  QuestGlyphKind.link:
      '<path d="M10 14a4 4 0 0 0 5.7 0l3-3A4 4 0 0 0 13 5.3l-1 1M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1" fill="none" stroke="#C" stroke-width="2" stroke-linecap="round"/>',
  QuestGlyphKind.nfc:
      '<g fill="none" stroke="#C" stroke-width="2" stroke-linecap="round"><path d="M6 8c1.3 2.5 1.3 5.5 0 8M10 6c2 3.7 2 8.3 0 12M14 4c2.7 5 2.7 11 0 16"/></g>',
  QuestGlyphKind.pen:
      '<path d="M5 19l1-4L16 5l3 3L9 18zM14 7l3 3" fill="none" stroke="#C" stroke-width="2" stroke-linejoin="round"/>',
  QuestGlyphKind.addFriend:
      '<g fill="none" stroke="#C" stroke-width="2" stroke-linecap="round"><circle cx="10" cy="8" r="3.5"/><path d="M3.5 19c0-3.5 2.7-5.5 6.5-5.5 1.5 0 2.8.3 3.9.9M18 13v6M15 16h6"/></g>',
};

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

/// One mockup icon. Decorative unless [label] is given. [color] defaults to
/// the accent; the empty leaf always uses the dashed ink.
class QuestGlyph extends StatelessWidget {
  final QuestGlyphKind kind;
  final double size;
  final Color? color;
  final String? label;
  const QuestGlyph(
    this.kind, {
    super.key,
    this.size = 24,
    this.color,
    this.label,
  });

  @override
  Widget build(BuildContext context) {
    final k = QuestInk.of(context);
    final ink = kind == QuestGlyphKind.leafEmpty
        ? k.dash
        : (color ?? (kind == QuestGlyphKind.leaf ? k.amberInk : k.acc));
    final svg =
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">'
        '${_paths[kind]!.replaceAll('#C', _hex(ink)).replaceAll('#G', _hex(k.glass))}'
        '</svg>';
    final art = SvgPicture.string(svg, width: size, height: size);
    return label == null
        ? ExcludeSemantics(child: art)
        : Semantics(
            label: label,
            child: ExcludeSemantics(child: art),
          );
  }
}

/// Strava's official "Compatible with Strava" logo, unchanged: orange on
/// paper, white on Moonlit (developers.strava.com/guidelines).
class StravaMark extends StatelessWidget {
  final double height;
  const StravaMark({super.key, this.height = 16});

  @override
  Widget build(BuildContext context) {
    final dark = QuestInk.of(context).dark;
    return Semantics(
      label: 'Compatible with Strava',
      child: ExcludeSemantics(
        child: SvgPicture.asset(
          dark
              ? 'assets/brand/strava/compatible_white.svg'
              : 'assets/brand/strava/compatible_orange.svg',
          height: height,
        ),
      ),
    );
  }
}
