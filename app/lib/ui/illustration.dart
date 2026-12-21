// The owner's own illustrations, and the "comfort buddy" animals.
//
// The pieces come in mixed styles (gouache, watercolour, flat stickers, soft
// 3D), so every one is shown the same way to read as one family: a square
// crop in a rounded tile (the same radius everywhere), on a soft tint, with a
// hairline edge. Each is assigned to one emotional moment only. Fluent 3D
// emoji stay for small UI icons.
//
// Files are 600 px square WebP (buddy sprites 256 px with transparency),
// decoded at the size drawn.
// Four pieces contain lettering ("It's my period", "Self care", "i am happy",
// part of "Empower"). Lettering is never the only carrier of meaning: each
// image has a spoken description, and the message beside it is real text.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'scope.dart';
import 'tokens.dart';

enum Artwork {
  itsMyPeriod('its_my_period', 'A crying kitten holding a calendar marked "today", with the words "It\'s my period"'),
  cramps('cramps', 'A woman hugging her knees, a flower glowing where it aches'),
  hotWaterBottle('hot_water_bottle', 'A woman resting on a cushion with a hot water bottle'),
  selfCare('self_care', 'A smiling girl with her eyes closed, with the words "Self care"'),
  mirror('mirror_kiss', 'A woman kissing her own reflection in a hand mirror'),
  selfLove('selflove_heart', 'A woman watering a heart full of flowers'),
  water('drinking_water', 'A girl drinking from a big water bottle'),
  recall('recall_calendar', 'A woman thinking about calendar dates while writing in a notebook'),
  heart('heart_gift', 'A girl with bright pink curls holding out a heart'),
  twirl('happy_twirl', 'A girl in a green dress twirling happily'),
  body('body', 'A woman sitting cross-legged, surrounded by period products and a calendar');

  final String file;
  final String description;
  const Artwork(this.file, this.description);
  String get asset => 'assets/art/$file.webp';

  /// The ids used in assets/care/care-messages.json (the original 01–12
  /// numbering; 07, the animal grid, became the buddies below).
  static Artwork? byId(String? id) => switch (id) {
    '01' => selfLove,
    '02' => recall,
    '03' => mirror,
    '04' => water,
    '05' => twirl,
    '06' => heart,
    '08' => itsMyPeriod,
    '09' => selfCare,
    '10' => cramps,
    '11' => body,
    '12' => hotWaterBottle,
    _ => null,
  };
}

/// The 15 animals cut from the owner's animal grid. One of them is the
/// user's comfort buddy: it signs the caring notes that have no picture of
/// their own, and the user picks it in Settings.
enum Buddy {
  cat('Cat'),
  bunny('Bunny'),
  hen('Hen'),
  pony('Pony'),
  horse('Horse'),
  cow('Cow'),
  frog('Frog'),
  robin('Robin'),
  piglet('Piglet'),
  pig('Pig'),
  dove('Dove'),
  lamb('Lamb'),
  sheep('Sheep'),
  fox('Fox'),
  pup('Pup');

  final String label;
  const Buddy(this.label);

  /// Cut out of the owner's animal grid (background removed with the U2-Net
  /// model, holes filled, edges cleaned): a transparent 256 px character.
  String get asset => 'assets/art/sprites/$name.webp';

  /// Colour of the little feet drawn under the character (hand-picked to
  /// match each animal: hooves, bird feet, paws).
  Color get foot => switch (this) {
    cat => const Color(0xFFC2551C),
    bunny => const Color(0xFFD8C9CF),
    hen => const Color(0xFFF0A33A),
    pony => const Color(0xFF5A3418),
    horse => const Color(0xFF4A2A1A),
    cow => const Color(0xFF6B4A3A),
    frog => const Color(0xFF4E9A4F),
    robin => const Color(0xFFE89A5A),
    piglet => const Color(0xFFD97A8A),
    pig => const Color(0xFFD97A8A),
    dove => const Color(0xFFE08A6B),
    lamb => const Color(0xFF6B5A55),
    sheep => const Color(0xFF5C4A44),
    fox => const Color(0xFF3F5E86),
    pup => const Color(0xFF8A4A22),
  };

  static Buddy from(Map<String, dynamic> settings) => values.where((b) => b.name == settings['buddy']).firstOrNull ?? cat;
}

ImageProvider _sized(String asset, double size, double dpr, int max) {
  final px = math.min(max, (size * dpr).round());
  return ResizeImage(AssetImage(asset), width: px, height: px, allowUpscaling: false);
}

/// The shared frame: square, [Radii.md]-ish radius scaled to size, tint and
/// hairline. [label] null makes it decorative.
class _Frame extends StatelessWidget {
  final ImageProvider image;
  final double size;
  final String? label;
  const _Frame({required this.image, required this.size, this.label});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final radius = BorderRadius.circular(math.max(12, size * .22));
    final img = ClipRRect(
      borderRadius: radius,
      child: Image(
        image: image,
        width: size,
        height: size,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        // Bright paper backgrounds are toned down a touch at night.
        color: t.dark ? Colors.black.withValues(alpha: .1) : null,
        colorBlendMode: t.dark ? BlendMode.darken : null,
        errorBuilder: (_, _, _) => ColoredBox(
          color: t.periodSoft,
          child: SizedBox.square(dimension: size),
        ),
      ),
    );
    final framed = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: t.periodSoft,
        borderRadius: radius,
        border: Border.all(color: t.line.withValues(alpha: .7)),
      ),
      child: img,
    );
    return label == null
        ? ExcludeSemantics(child: framed)
        : Semantics(
            image: true,
            label: label,
            child: ExcludeSemantics(child: framed),
          );
  }
}

class ArtworkTile extends StatelessWidget {
  final Artwork art;
  final double size;
  final bool decorative;
  const ArtworkTile(this.art, {super.key, this.size = 96, this.decorative = false});
  @override
  Widget build(BuildContext context) => _Frame(
    image: _sized(art.asset, size, MediaQuery.maybeDevicePixelRatioOf(context) ?? 3, 600),
    size: size,
    label: decorative ? null : 'Illustration: ${art.description}',
  );
}

class BuddyAvatar extends StatelessWidget {
  final Buddy buddy;
  final double size;
  final bool decorative;
  const BuddyAvatar(this.buddy, {super.key, this.size = 64, this.decorative = true});
  @override
  Widget build(BuildContext context) {
    final t = context.tone;
    final radius = BorderRadius.circular(math.max(12, size * .22));
    final tile = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: t.dark ? [const Color(0xFF3A2B45), const Color(0xFF2B2236)] : [const Color(0xFFFFF1F5), const Color(0xFFFBD9E5)],
        ),
        border: Border.all(color: t.line.withValues(alpha: .7)),
      ),
      padding: EdgeInsets.fromLTRB(size * .1, size * .12, size * .1, 0),
      alignment: Alignment.bottomCenter,
      child: BuddySprite(buddy, size: size * .86),
    );
    return decorative
        ? ExcludeSemantics(child: tile)
        : Semantics(
            image: true,
            label: '${buddy.label}, your comfort buddy',
            child: ExcludeSemantics(child: tile),
          );
  }
}

/// The buddy character on its own, no frame. Decorative.
class BuddySprite extends StatelessWidget {
  final Buddy buddy;
  final double size;
  const BuddySprite(this.buddy, {super.key, required this.size});
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Image(
      image: _sized(buddy.asset, size, MediaQuery.maybeDevicePixelRatioOf(context) ?? 3, 256),
      width: size,
      height: size,
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
    ),
  );
}

/// The buddy as a little character: the cut-out sprite standing on two
/// small feet, with no frame or circle around it. [size] is the sprite's
/// side; the figure is [size] wide and `size * BuddyFigure.heightRatio` tall.
/// [stretch] > 0 stretches it up (breathing in), < 0 squashes it.
class BuddyFigure extends StatelessWidget {
  static const heightRatio = 1.08;
  final Buddy buddy;
  final double size;
  final double stretch;
  const BuddyFigure(this.buddy, {super.key, required this.size, this.stretch = 0});
  @override
  Widget build(BuildContext context) {
    final sy = 1 + stretch * .1, sx = 1 + stretch * .06;
    return ExcludeSemantics(
      child: SizedBox(
        width: size,
        height: size * heightRatio,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: FeetPainter(buddy.foot, sprite: size)),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: size * (heightRatio - 1) * .55,
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.diagonal3Values(sx, sy, 1),
                child: BuddySprite(buddy, size: size),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Two small rounded feet under a sprite of side [sprite], their bottoms on
/// the painter's bottom edge. [lift] raises the left (> 0) or right (< 0)
/// foot, for trotting.
class FeetPainter extends CustomPainter {
  final Color color;
  final double sprite;
  final double lift;
  const FeetPainter(this.color, {required this.sprite, this.lift = 0});

  static void paintFeet(Canvas canvas, Offset bottomCentre, double sprite, Color color, {double lift = 0}) {
    final w = sprite * .25, h = sprite * .13;
    final paint = Paint()..color = color;
    final edge = Paint()
      ..color = Color.lerp(color, Colors.black, .25)!
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, sprite * .012);
    for (final side in [-1.0, 1.0]) {
      final up = side < 0 ? math.max(0.0, lift) : math.max(0.0, -lift);
      final r = Rect.fromCenter(center: bottomCentre + Offset(side * sprite * .17, -h / 2 - up * sprite * .1), width: w, height: h);
      final rr = RRect.fromRectAndRadius(r, Radius.circular(h / 2));
      canvas.drawRRect(rr, paint);
      canvas.drawRRect(rr, edge);
    }
  }

  @override
  void paint(Canvas canvas, Size size) => paintFeet(canvas, Offset(size.width / 2, size.height), sprite, color, lift: lift);

  @override
  bool shouldRepaint(FeetPainter old) => old.color != color || old.sprite != sprite || old.lift != lift;
}

/// Decodes the pieces used on Today so the card never pops in.
Future<void> precacheArt(BuildContext context, Iterable<Artwork> arts, {double size = 96}) async {
  final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 3;
  for (final a in arts) {
    await precacheImage(_sized(a.asset, size, dpr, 600), context);
  }
}

/// Choose the comfort buddy: the 15 animals in a grid, one tap to pick.
Future<void> pickBuddy(BuildContext context, AppScope scope) async {
  final current = Buddy.from(scope.settings);
  final picked = await showModalBottomSheet<Buddy>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(header: true, child: Text('Pick your comfort buddy', style: c.type.headlineMedium)),
            const SizedBox(height: Space.xs),
            Text('They sign the kind notes that have no picture of their own.', style: c.type.bodyMedium?.copyWith(color: c.tone.inkSoft)),
            const SizedBox(height: Space.lg),
            Wrap(
              spacing: Space.md,
              runSpacing: Space.md,
              children: [
                for (final b in Buddy.values)
                  Semantics(
                    button: true,
                    selected: b == current,
                    label: b.label,
                    excludeSemantics: true,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.md),
                      onTap: () => Navigator.pop(c, b),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(Radii.md),
                          border: Border.all(color: b == current ? c.tone.ink : Colors.transparent, width: 2.5),
                        ),
                        child: Column(
                          children: [
                            BuddyAvatar(b, size: 64),
                            const SizedBox(height: 4),
                            Text(b.label, style: c.type.bodySmall?.copyWith(color: c.tone.ink)),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (picked != null) await scope.setSetting('buddy', picked.name);
}
