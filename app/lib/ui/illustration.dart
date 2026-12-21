// The owner's own illustrations, and the "comfort buddy" animals.
//
// The pieces come in mixed styles (gouache, watercolour, flat stickers, soft
// 3D), so every one is shown the same way to read as one family: a square
// crop in a rounded tile (the same radius everywhere), on a soft tint, with a
// hairline edge. Each is assigned to one emotional moment only. Fluent 3D
// emoji stay for small UI icons.
//
// Files are 600 px square WebP (buddies 240 px), decoded at the size drawn.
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
  String get asset => 'assets/art/buddies/$name.webp';
  static Buddy from(Map<String, dynamic> settings) =>
      values.where((b) => b.name == settings['buddy']).firstOrNull ?? cat;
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
        errorBuilder: (_, _, _) => ColoredBox(color: t.periodSoft, child: SizedBox.square(dimension: size)),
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
    return label == null ? ExcludeSemantics(child: framed) : Semantics(image: true, label: label, child: ExcludeSemantics(child: framed));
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
  Widget build(BuildContext context) => _Frame(
    image: _sized(buddy.asset, size, MediaQuery.maybeDevicePixelRatioOf(context) ?? 3, 240),
    size: size,
    label: decorative ? null : '${buddy.label}, your comfort buddy',
  );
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
