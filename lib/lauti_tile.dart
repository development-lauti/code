import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show ImageFilter;
import 'card_settings.dart';
import 'l10n/app_localizations.dart';
import 'navidrome/subsonic_cover_cache.dart';
import 'datamodel/lauti.dart';

/// Speed dial entry in the shared neutral style (surfaceContainerHigh), so
/// every dial looks the same and only the main button carries accent colour.
SpeedDialChild lautiSpeedDialChild(
  BuildContext context, {
  required IconData icon,
  required String label,
  required VoidCallback onTap,
}) {
  final scheme = Theme.of(context).colorScheme;
  return SpeedDialChild(
    child: Icon(icon),
    backgroundColor: scheme.surfaceContainerHigh,
    foregroundColor: scheme.onSurface,
    label: label,
    onTap: onTap,
  );
}

class LautiTile extends StatelessWidget {
  final Widget child;
  final String title;
  final Color? backgroundColor;
  const LautiTile(
      {super.key,
      required this.child,
      this.title = 'no_title',
      this.backgroundColor});

  @override
  Widget build(BuildContext context) {
    return Card(
        child: Container(
      color: backgroundColor,
      alignment: Alignment.topLeft,
      padding: EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != 'no_title')
            Text(title,
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          child
        ],
      ),
    ));
  }
}

class LautiSectionHeader extends StatelessWidget {
  final String text;
  const LautiSectionHeader(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, top: 16, bottom: 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.8,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

/// Bottom padding for a list under a FAB: the FAB's height (56), its margin
/// (16) and a small gap, so the last row can scroll fully clear of it.
const double kFabListClearance = 56 + 16 + 16;

class LautiEmptyState extends StatelessWidget {
  final String imageAsset;
  final String? message;
  final Widget? child;

  /// Pinned at the top, e.g. the History tab's lifetime stats. The image
  /// keeps the position it has without a header; if it would run into the
  /// header there, it is left out.
  final Widget? header;

  const LautiEmptyState(
      {super.key,
      required this.imageAsset,
      this.message,
      this.child,
      this.header});

  // Visual whitespace to leave above the FAB (and, when there's a child,
  // between the message and the child, so the two gaps match).
  static const double _fabGap = 36;
  static const double fabClearance = _fabGap + 56 + 16;
  // Bottom padding needed to reserve that much visible space above the FAB:
  // the gap itself plus the extended FAB's own height (56) and its bottom
  // margin (16).
  static const double _bottomGap = _fabGap + 56 + 16;

  @override
  Widget build(BuildContext context) {
    final showImage = Theme.of(context).brightness != Brightness.dark;
    return CustomMultiChildLayout(
      delegate: _EmptyStateLayout(),
      children: [
        if (header != null)
          LayoutId(id: _EmptyStateSlot.header, child: header!),
        if (showImage)
          LayoutId(
            id: _EmptyStateSlot.image,
            child: Image.asset(imageAsset, fit: BoxFit.contain),
          ),
        LayoutId(
          id: _EmptyStateSlot.message,
          child: Padding(
            padding:
                const EdgeInsets.only(bottom: _bottomGap, left: 24, right: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (message != null)
                  Text(message!, textAlign: TextAlign.center),
                if (child != null) const SizedBox(height: _fabGap),
                if (child != null) child!,
              ],
            ),
          ),
        ),
      ],
    );
  }
}

enum _EmptyStateSlot { header, image, message }

/// Lays out [LautiEmptyState]: the message block at the bottom, the header
/// (if any) at the top, and the image box (60 % of the width and of the
/// height above the message) centred in the space above the message — the
/// same place with or without a header. On small screens the image is left
/// out (laid out at zero size): when its box would be shorter than
/// [minImageHeight], or start within [_minGap] of the header's bottom.
class _EmptyStateLayout extends MultiChildLayoutDelegate {
  static const double imageFactor = 0.6;
  static const double minImageHeight = 120;
  static const double _minGap = 8;

  @override
  void performLayout(Size size) {
    // As in a Column: full width at most, as tall as it wants.
    final message = layoutChild(
        _EmptyStateSlot.message, BoxConstraints(maxWidth: size.width));
    final messageTop = size.height - message.height;
    positionChild(_EmptyStateSlot.message,
        Offset((size.width - message.width) / 2, messageTop));

    var headerHeight = 0.0;
    if (hasChild(_EmptyStateSlot.header)) {
      headerHeight = layoutChild(_EmptyStateSlot.header,
              BoxConstraints.tightFor(width: size.width))
          .height;
      positionChild(_EmptyStateSlot.header, Offset.zero);
    }

    if (!hasChild(_EmptyStateSlot.image)) return;
    final area = messageTop.clamp(0.0, double.infinity);
    final box = Size(size.width * imageFactor, area * imageFactor);
    final top = area * (1 - imageFactor) / 2;
    final fits = box.height >= minImageHeight &&
        (headerHeight == 0 || top >= headerHeight + _minGap);
    layoutChild(
        _EmptyStateSlot.image, BoxConstraints.tight(fits ? box : Size.zero));
    positionChild(_EmptyStateSlot.image,
        fits ? Offset((size.width - box.width) / 2, top) : Offset.zero);
  }

  @override
  bool shouldRelayout(_EmptyStateLayout oldDelegate) => false;
}

/// Permanently reserved bottom area of the Cards page that shows the next
/// step of the inline product tour. A short fade zone at its top edge blends
/// it into the content above instead of drawing a hard line.
class TourStepArea extends StatelessWidget {
  final String text;
  const TourStepArea({super.key, required this.text});

  static const double _fadeHeight = 28;

  @override
  Widget build(BuildContext context) {
    final bg = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: -_fadeHeight,
          height: _fadeHeight,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [bg.withValues(alpha: 0), bg],
                ),
              ),
            ),
          ),
        ),
        Container(
          key: const ValueKey('tour-step-area'),
          width: double.infinity,
          color: bg,
          padding: const EdgeInsets.only(
              left: 24,
              right: 24,
              top: 12,
              bottom: LautiEmptyState.fabClearance),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(text, key: ValueKey(text), textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }
}

int _stringToSeed(String input) {
  int hash = 0;
  for (int i = 0; i < input.length; i++) {
    hash = input.codeUnitAt(i) + ((hash << 5) - hash);
  }
  return hash.abs();
}

Color _seedToColor(int seed) {
  final Random random = Random(seed);
  return Color.fromARGB(
    0xFF,
    100 + random.nextInt(156),
    100 + random.nextInt(156),
    100 + random.nextInt(156),
  );
}

List<Color> generateColorPaletteFromString(String input, int count) {
  int seed = _stringToSeed(input);
  Color baseColor = _seedToColor(seed);

  HSLColor baseHsl = HSLColor.fromColor(baseColor);
  final Random random = Random(seed);

  List<Color> colors = [];

  for (int i = 0; i < count; i++) {
    double hueShift = ((random.nextDouble() * 40) - 20);
    double newHue = (baseHsl.hue + hueShift) % 360;

    double saturation = (baseHsl.saturation * (0.7 + 0.6 * random.nextDouble()))
        .clamp(0.4, 1.0);
    double lightness =
        (baseHsl.lightness * (0.7 + 0.6 * random.nextDouble())).clamp(0.3, 0.9);

    colors.add(
      HSLColor.fromAHSL(1.0, newHue, saturation, lightness).toColor(),
    );
  }

  return colors;
}

/// Padding of a settings row on the Extras page. The 8 px side inset matches
/// [LautiListRow], so settings rows line up with the card rows.
const EdgeInsets kSettingsRowPadding =
    EdgeInsets.symmetric(horizontal: 8, vertical: 10);

/// Corner radius of avatars; matches the Material 3 FAB.
const double kAvatarRadius = 16;

/// Faded chevron in a 56×64 box: the "opens a page" cue at the right of card
/// rows and Extras settings rows. With the rows' 8 px right padding its
/// centre sits 36 px from the edge, halfway between the edge and a card
/// row's divider, which lines up with the open trash box of a swiped row. About passes
/// `Icons.open_in_new` instead, so its icon lines up with the chevrons.
/// History rows pass a [height] of 60, the avatar's, to keep their height.
class RowChevron extends StatelessWidget {
  final IconData icon;
  final double? size;
  final double height;
  const RowChevron(
      {super.key,
      this.icon = Icons.chevron_right,
      this.size,
      this.height = 64});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      height: height,
      child: Icon(
        icon,
        size: size,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
      ),
    );
  }
}

/// Gap before a settings row's [RowChevron]: the same as a card row without
/// a divider, so the chevrons line up.
const double kRowChevronGap = 20;

class CardAvatar extends StatelessWidget {
  final String id;

  /// Tint with the theme's icon-square colour (`primaryContainer`, as on the
  /// Extras page) instead of the id-derived hues; used on the set overview.
  final bool tinted;

  /// Base colour for [tinted]; defaults to `primaryContainer`.
  final Color? tintColor;

  /// Box size and corner radius; default to the standard 60×60 avatar. The
  /// pixel pattern is scaled to cover the box, so non-square boxes work.
  final double width;
  final double height;
  final double borderRadius;

  /// Keep the cells at standard-avatar size and add more of them to fill the
  /// box, instead of scaling the 4×4 pattern up (which blurs into a flat
  /// colour on large areas such as the drawer header).
  final bool tiled;

  const CardAvatar(this.id,
      {super.key,
      this.tinted = false,
      this.tintColor,
      this.width = 60,
      this.height = 60,
      this.borderRadius = kAvatarRadius,
      this.tiled = false,
      this.tintVariation = 0.25,
      this.cellSize = _defaultCellSize});

  /// Edge length of one cell on the standard 60×60 avatar.
  static const double _defaultCellSize = 15;

  /// Cell edge length for [tiled]; larger values give wider areas of similar
  /// colour (the blur scales along).
  final double cellSize;

  /// How strongly the per-pixel lightness variation of the generated palette
  /// shows through on a tinted avatar.
  final double tintVariation;

  @override
  Widget build(BuildContext context) {
    final Widget pattern;
    if (tiled) {
      pattern = LayoutBuilder(builder: (context, constraints) {
        final cols = (constraints.maxWidth / cellSize).ceil().clamp(1, 1000);
        final rows = (constraints.maxHeight / cellSize).ceil().clamp(1, 1000);
        return FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
              width: cols * cellSize,
              height: rows * cellSize,
              child: _grid(context, cols, rows,
                  blur: 10 * cellSize / _defaultCellSize)),
        );
      });
    } else {
      pattern = FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
            width: 60, height: 60, child: _grid(context, 4, 4, blur: 10)),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: width,
        height: height,
        color: Colors.black12,
        child: pattern,
      ),
    );
  }

  Widget _grid(BuildContext context, int cols, int rows,
      {required double blur}) {
    var colors = generateColorPaletteFromString(id, cols * rows);
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (tinted) {
      final base = HSLColor.fromColor(
          tintColor ?? Theme.of(context).colorScheme.primaryContainer);
      final lights = [for (final c in colors) HSLColor.fromColor(c).lightness];
      final mean = lights.reduce((a, b) => a + b) / lights.length;
      colors = [
        for (final l in lights)
          base
              .withLightness(
                  (base.lightness + (l - mean) * tintVariation).clamp(0.0, 1.0))
              .toColor()
      ];
    }
    final dim = dark ? 0.6 : 1.0;
    final matrix = <double>[
      dim,
      0,
      0,
      0,
      0,
      0,
      dim,
      0,
      0,
      0,
      0,
      0,
      dim,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ];

    Widget grid = ImageFiltered(
      imageFilter: ImageFilter.blur(
        sigmaX: blur,
        sigmaY: blur,
        tileMode: TileMode.clamp,
      ),
      child: GridView.builder(
        itemCount: colors.length,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
        ),
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        itemBuilder: (context, index) {
          return ColoredBox(
            color: colors[index],
          );
        },
      ),
    );
    if (dark && !tinted) {
      grid =
          ColorFiltered(colorFilter: ColorFilter.matrix(matrix), child: grid);
    }
    return grid;
  }
}

/// Settings-row avatar: the tinted pixel-art avatar for [id] (unique per
/// setting) with the setting's [icon] centred on top.
class SettingsIconAvatar extends StatelessWidget {
  final String id;
  final IconData icon;

  /// Shifts [icon] from the centre, for glyphs whose visual centre is off
  /// (e.g. `phonelink_lock`, whose phone sits right of the glyph's middle).
  final Offset iconOffset;

  const SettingsIconAvatar(this.id, this.icon,
      {super.key, this.iconOffset = Offset.zero});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onPrimaryContainer;
    return Stack(
      alignment: Alignment.center,
      children: [
        CardAvatar(id, tinted: true),
        Transform.translate(
          offset: iconOffset,
          child: Icon(icon, size: 28, color: color),
        ),
      ],
    );
  }
}

/// Rounded-square 60×60 avatar showing an album/podcast cover (music server,
/// feed image or embedded in a local file), falling back to
/// the pixel-art [CardAvatar] for [id] while the cover loads, when there is
/// none ([coverArtId] null/empty), or when it can't be fetched.
class CoverArtAvatar extends StatefulWidget {
  final String id;
  final String? coverArtId;

  final bool tinted;

  const CoverArtAvatar(this.id,
      {super.key, this.coverArtId, this.tinted = false});

  @override
  State<CoverArtAvatar> createState() => _CoverArtAvatarState();
}

class _CoverArtAvatarState extends State<CoverArtAvatar> {
  Future<File?>? _cover;

  @override
  void initState() {
    super.initState();
    _loadCover();
  }

  @override
  void didUpdateWidget(CoverArtAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coverArtId != widget.coverArtId) _loadCover();
  }

  void _loadCover() {
    final id = widget.coverArtId;
    _cover = id == null || id.isEmpty
        ? null
        : SubsonicCoverCache.instance.coverFile(id);
  }

  @override
  Widget build(BuildContext context) {
    final fallback = CardAvatar(widget.id, tinted: widget.tinted);
    if (_cover == null) return fallback;
    return FutureBuilder<File?>(
      future: _cover,
      initialData: SubsonicCoverCache.instance.knownFile(widget.coverArtId!),
      builder: (context, snapshot) {
        final file = snapshot.data;
        if (file == null) return fallback;
        return ClipRRect(
          borderRadius: BorderRadius.circular(kAvatarRadius),
          child: Image.file(
            file,
            width: 60,
            height: 60,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => fallback,
          ),
        );
      },
    );
  }
}

/// Avatar of a set: up to [maxSlices] of its covers, nested in a square in
/// the order of [coverArtIds]: the first takes half of it, the next half of
/// the rest, and so on, so the areas are 1:2:4:8 from the smallest up (the
/// last two are equal, see [nestedCoverRects]). Which side each cover sits on
/// is picked from [id], so every set looks different. A single cover is shown
/// whole. Covers that can't be fetched are skipped; with none left it is the
/// tinted pixel-art [CardAvatar] for [id].
class SetCoverAvatar extends StatefulWidget {
  static const int maxSlices = 5;

  final String id;
  final List<String> coverArtIds;

  const SetCoverAvatar(this.id, {super.key, required this.coverArtIds});

  @override
  State<SetCoverAvatar> createState() => _SetCoverAvatarState();
}

class _SetCoverAvatarState extends State<SetCoverAvatar> {
  final Map<String, File> _files = {};
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    SubsonicCoverCache.instance.revision.addListener(_loadCovers);
    _loadCovers();
  }

  @override
  void didUpdateWidget(SetCoverAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.coverArtIds, widget.coverArtIds)) _loadCovers();
  }

  @override
  void dispose() {
    SubsonicCoverCache.instance.revision.removeListener(_loadCovers);
    super.dispose();
  }

  /// Fetches covers in order until [SetCoverAvatar.maxSlices] are there,
  /// showing each as soon as it arrives.
  Future<void> _loadCovers() async {
    final generation = ++_generation;
    final cache = SubsonicCoverCache.instance;
    final ids = widget.coverArtIds;
    // Covers already seen this session show on the first frame.
    for (final id in ids) {
      final file = cache.knownFile(id);
      if (file != null) _files[id] = file;
    }
    var found = 0;
    var next = 0;
    while (found < SetCoverAvatar.maxSlices && next < ids.length) {
      final batch =
          ids.skip(next).take(SetCoverAvatar.maxSlices - found).toList();
      next += batch.length;
      await Future.wait(batch.map((id) async {
        final file = await cache.coverFile(id);
        if (!mounted || generation != _generation) return;
        if (file != null) found++;
        setState(() {
          if (file != null) {
            _files[id] = file;
          } else {
            _files.remove(id);
          }
        });
      }));
      if (!mounted || generation != _generation) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallback = CardAvatar(widget.id, tinted: true);
    final files = [
      for (final id in widget.coverArtIds)
        if (_files[id] case final file?) file
    ].take(SetCoverAvatar.maxSlices).toList();
    if (files.isEmpty) return fallback;

    Widget cover(File file, double width, double height) => Image.file(
          file,
          width: width,
          height: height,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback,
        );
    const size = Size(60, 60);
    final rects = files.length == 1
        ? const <Rect>[]
        : nestedCoverRects(files.length, size,
            Random(_stringToSeed(widget.id)).nextInt(1 << 30));
    return ClipRRect(
      borderRadius: BorderRadius.circular(kAvatarRadius),
      child: files.length == 1
          ? cover(files.single, size.width, size.height)
          : SizedBox.fromSize(
              size: size,
              child: Stack(
                children: [
                  for (var i = 0; i < files.length; i++)
                    Positioned.fromRect(
                      rect: rects[i],
                      child: cover(files[i], rects[i].width, rects[i].height),
                    ),
                ],
              ),
            ),
    );
  }
}

/// The layout variant of the set [id], for [nestedCoverRects]: the same for
/// the same id, scrambled so similar ids don't look alike.
@visibleForTesting
int coverLayoutVariant(String id) => Random(_stringToSeed(id)).nextInt(1 << 30);

/// The cells of [count] covers (2 or more) nested in a box of [size], the
/// first being the biggest. Each cell but the last takes half of the space
/// left, cutting vertically and horizontally in turn, so the areas are
/// 1/2, 1/4, 1/8, ..., and the last cell takes what remains (as much as the
/// one before it). The cells tile the box without gaps. [variant] picks the
/// direction of the first cut and which side each cell sits on, so equal
/// [variant]s give equal layouts.
@visibleForTesting
List<Rect> nestedCoverRects(int count, Size size, int variant) {
  assert(count >= 2);
  var rest = Offset.zero & size;
  var vertical = variant.isEven;
  var bits = variant >> 1;
  final rects = <Rect>[];
  for (var i = 0; i < count - 1; i++) {
    final first = bits.isEven;
    bits >>= 1;
    final Rect cell;
    if (vertical) {
      final half = rest.width / 2;
      cell = Rect.fromLTWH(
          first ? rest.left : rest.left + half, rest.top, half, rest.height);
      rest = Rect.fromLTWH(
          first ? rest.left + half : rest.left, rest.top, half, rest.height);
    } else {
      final half = rest.height / 2;
      cell = Rect.fromLTWH(
          rest.left, first ? rest.top : rest.top + half, rest.width, half);
      rest = Rect.fromLTWH(
          rest.left, first ? rest.top + half : rest.top, rest.width, half);
    }
    rects.add(cell);
    vertical = !vertical;
  }
  return [...rects, rest];
}

/// Shared row chrome used by cards, sets, and playlist items: an avatar, a
/// gap, then arbitrary [content], inside a fixed-height bordered box.
class LautiListRow extends StatelessWidget {
  final String avatarId;

  /// Music server cover shown instead of the pixel-art avatar, if set.
  final String? coverArtId;
  final bool tinted;

  /// Replaces the avatar built from the three fields above.
  final Widget? avatar;
  final Widget content;
  final VoidCallback? onTap;

  /// Row background; defaults to the theme's surface.
  final Color? color;

  /// Shown after [content], e.g. a separately tappable chevron area.
  final Widget? trailing;

  /// Shows [PlayingIndicator] centred on the avatar.
  final bool playing;

  const LautiListRow({
    super.key,
    required this.avatarId,
    this.coverArtId,
    this.tinted = false,
    this.avatar,
    required this.content,
    this.onTap,
    this.color,
    this.trailing,
    this.playing = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: cardDecoration,
          padding: const EdgeInsets.all(8),
          height: 80,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Stack(
                alignment: Alignment.center,
                children: [
                  avatar ??
                      CoverArtAvatar(avatarId,
                          coverArtId: coverArtId, tinted: tinted),
                  if (playing) const PlayingIndicator(),
                ],
              ),
              const SizedBox(width: 15, height: 0),
              content,
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

/// Play icon on a dark translucent circle, centred on the avatar of the card
/// or playlist item that is playing right now (see [LautiAudio.nowPlaying]).
class PlayingIndicator extends StatelessWidget {
  const PlayingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('playing-indicator'),
      width: 38,
      height: 38,
      decoration: const BoxDecoration(
        color: Colors.black54,
        shape: BoxShape.circle,
      ),
      child: const Icon(Icons.play_arrow, color: Colors.white, size: 26),
    );
  }
}

/// Swipeable list row used for cards, playlist items, and sets.
///
/// Swiping left reveals a trash icon on red, but only slides [child] by a
/// fixed [_revealWidth] — completing the swipe pins it open rather than
/// deleting; [onDelete] only fires when the revealed trash icon is tapped.
/// Swiping right does nothing; rows play on tap instead.
///
/// Only one instance can be pinned open at a time (app-wide): opening a new
/// one automatically slides any previously-open item back closed. While one
/// is open, no item's row takes taps; a tap anywhere but the trash box just
/// slides it shut. Wrap parts of [child] in [SwipeRevealFade] to fade them
/// out as the trash box is revealed.
class SwipeActionListItem extends StatefulWidget {
  final Widget child;
  final VoidCallback onDelete;

  const SwipeActionListItem({
    super.key,
    required this.child,
    required this.onDelete,
  });

  @override
  State<SwipeActionListItem> createState() => _SwipeActionListItemState();

  /// Slides shut whichever [SwipeActionListItem] is currently pinned open, if
  /// any. Called on every navigation event (see [SwipeActionNavigatorObserver])
  /// and by list pages when the user taps a row to navigate away, so a
  /// pinned-open trash icon never lingers when the page is revisited.
  static void closeOpen() =>
      _SwipeActionListItemState._open.value?._forceClose();
}

/// Registered as a [MaterialApp.navigatorObservers] entry so that any
/// navigation — pushing a new page or returning to a previous one — closes
/// whichever [SwipeActionListItem] happens to be pinned open.
class SwipeActionNavigatorObserver extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    SwipeActionListItem.closeOpen();
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    SwipeActionListItem.closeOpen();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    SwipeActionListItem.closeOpen();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    SwipeActionListItem.closeOpen();
  }
}

class _SwipeActionListItemState extends State<SwipeActionListItem> {
  static const double _revealWidth = 72.0;
  static const double _openThresholdFraction = 0.4;
  static const Duration _releaseSnapDuration = Duration(milliseconds: 200);

  // Whichever SwipeActionListItem (across the whole app) is currently pinned
  // open, so opening a new one slides any previously-open item back. While
  // it's set, every item ignores taps on its row (a tap outside the trash box
  // only closes it).
  static final ValueNotifier<_SwipeActionListItemState?> _open =
      ValueNotifier(null);

  double _dragExtent = 0;
  bool _isDragging = false;

  void _forceClose() {
    _clearOpenInstanceIfSelf();
    if (!mounted) return;
    setState(() {
      _dragExtent = 0;
      _isDragging = false;
    });
  }

  void _clearOpenInstanceIfSelf() {
    if (identical(_open.value, this)) _open.value = null;
  }

  void _onDragUpdate(DragUpdateDetails details) {
    final openInstance = _open.value;
    if (openInstance != null && !identical(openInstance, this)) {
      openInstance._forceClose();
    }
    setState(() {
      _isDragging = true;
      _dragExtent = (_dragExtent + details.delta.dx).clamp(-_revealWidth, 0.0);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    setState(() {
      _isDragging = false;
      if (_dragExtent <= -_revealWidth * _openThresholdFraction) {
        _dragExtent = -_revealWidth;
        _open.value = this;
      } else {
        _dragExtent = 0;
        _clearOpenInstanceIfSelf();
      }
    });
  }

  @override
  void dispose() {
    if (identical(_open.value, this)) {
      // Other items listen to _open; notifying them now would setState
      // while the tree is locked, so release them after this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (identical(_open.value, this)) _open.value = null;
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final duration = _isDragging ? Duration.zero : _releaseSnapDuration;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      child: Stack(
        children: [
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: _revealWidth,
            child: TapRegion(
              onTapOutside: (_) {
                if (identical(_open.value, this)) _forceClose();
              },
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _clearOpenInstanceIfSelf();
                  widget.onDelete();
                },
                child: Container(
                  color: Colors.red,
                  alignment: Alignment.center,
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOut,
              transform: Matrix4.translationValues(_dragExtent, 0, 0),
              child: _SwipeReveal(
                fraction: (-_dragExtent / _revealWidth).clamp(0.0, 1.0),
                duration: duration,
                child: ValueListenableBuilder<_SwipeActionListItemState?>(
                  valueListenable: _open,
                  builder: (context, open, child) =>
                      AbsorbPointer(absorbing: open != null, child: child),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// How far the enclosing [SwipeActionListItem]'s trash box is revealed
/// (0 closed, 1 fully open), for [SwipeRevealFade].
class _SwipeReveal extends InheritedWidget {
  final double fraction;
  final Duration duration;
  const _SwipeReveal(
      {required this.fraction, required this.duration, required super.child});

  @override
  bool updateShouldNotify(_SwipeReveal old) =>
      old.fraction != fraction || old.duration != duration;
}

/// Fades [child] out as the enclosing [SwipeActionListItem] is swiped open,
/// e.g. a card row's divider and chevron, which the trash box replaces.
/// Outside a [SwipeActionListItem] it shows [child] unchanged.
class SwipeRevealFade extends StatelessWidget {
  final Widget child;
  const SwipeRevealFade({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final reveal = context.dependOnInheritedWidgetOfExactType<_SwipeReveal>();
    if (reveal == null) return child;
    return AnimatedOpacity(
      opacity: 1 - reveal.fraction,
      duration: reveal.duration,
      curve: Curves.easeOut,
      child: child,
    );
  }
}

/// Rounded info banner: icon (or custom [leading]) plus a bold coloured label.
/// Shared by the music server connection status and the NFC notice.
class LautiStatusBanner extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final Widget? leading;
  const LautiStatusBanner(
      {super.key,
      required this.icon,
      required this.color,
      required this.label,
      this.leading});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          leading ?? Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown only when the device has no (enabled) NFC reader.
class NfcStatusBanner extends StatefulWidget {
  const NfcStatusBanner({super.key});

  @override
  State<NfcStatusBanner> createState() => _NfcStatusBannerState();
}

class _NfcStatusBannerState extends State<NfcStatusBanner> {
  bool _unavailable = false;

  @override
  void initState() {
    super.initState();
    NfcFactory.getInstance().isAvailable().then((ok) {
      if (mounted && !ok) setState(() => _unavailable = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_unavailable) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: LautiStatusBanner(
        icon: Icons.nfc,
        color: Theme.of(context).colorScheme.error,
        label: AppLocalizations.of(context)!.textNfcNotAvailable,
      ),
    );
  }
}
