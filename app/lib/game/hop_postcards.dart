// Postcards: the owner's eleven illustrations, collected in Buddy Hop, and
// nine stickers (Microsoft Fluent 3D emoji, MIT) for the harder goals.
//
// Each one is earned by a moment in the game and comes with its own kind
// line. They are kept across runs (in the encrypted settings, like the best
// score), so there is always one more thing to look forward to, and the
// gallery is a quiet place to look at them again. Every goal can be reached
// on the Gentle pace.

import '../ui/illustration.dart';
import 'hop_engine.dart';

class Postcard {
  final String id;

  /// The owner's illustration, or null for a sticker.
  final Artwork? art;

  /// A Fluent 3D sticker file in assets/art/stickers/, when [art] is null.
  final String? sticker;
  final String title, message;

  /// How to earn it, shown on the locked card.
  final String hint;
  final bool Function(HopWorld w, PostcardContext c) earned;
  const Postcard(this.id, this.art, this.title, this.message, this.hint, this.earned) : sticker = null;
  const Postcard.sticker(this.id, String this.sticker, this.title, this.message, this.hint, this.earned) : art = null;

  String get asset => art?.asset ?? 'assets/art/stickers/$sticker.webp';

  /// What the picture shows, for TalkBack.
  String get description => art?.description ?? 'A ${sticker!.replaceAll('_', ' ')} sticker';
}

class PostcardContext {
  final bool onPeriod;
  final bool runOver;

  /// Postcards already collected (before this check).
  final int ownedCount;
  const PostcardContext({this.onPeriod = false, this.runOver = false, this.ownedCount = 0});
}

/// In the order they are usually earned.
final postcards = <Postcard>[
  Postcard(
    'first',
    Artwork.heart,
    'Hello, brave heart',
    'You gave yourself a little break. That is a kind thing to do.',
    'Finish your first run',
    (w, c) => c.runOver,
  ),
  Postcard(
    'period',
    Artwork.itsMyPeriod,
    'Still playing',
    'Cramps came along and you still found something fun. That is real strength.',
    'Play a run on a period day',
    (w, c) => c.onPeriod && w.score >= 20,
  ),
  Postcard(
    'cloud',
    Artwork.selfCare,
    'Head in the clouds',
    'Floating feels nice. You deserve soft moments like this one.',
    'Land on a cloud (hold to hop higher)',
    (w, c) => w.cloudLandings >= 1,
  ),
  Postcard(
    'hearts',
    Artwork.selfLove,
    'A garden of hearts',
    'Ten hearts caught. Keep pouring some of that love back into you.',
    'Catch 10 hearts in one run',
    (w, c) => w.heartsTaken >= 10,
  ),
  Postcard(
    'score100',
    Artwork.mirror,
    'Hey, gorgeous',
    'A hundred points. Give that reflection a wink, she earned it.',
    'Reach 100 points',
    (w, c) => w.score >= 100,
  ),
  Postcard(
    'wings',
    Artwork.twirl,
    'Light as a feather',
    'Look at you, lifted right up. Pain does not get the last word.',
    'Catch the wings and fly',
    (w, c) => w.flaps >= 3,
  ),
  Postcard(
    'shield',
    Artwork.hotWaterBottle,
    'Wrapped in warmth',
    'The bubble caught you. Let something cosy catch you today too.',
    'Let a bubble shield save you',
    (w, c) => w.shieldSaves >= 1,
  ),
  Postcard(
    'bees',
    Artwork.cramps,
    'Calm through the buzz',
    'Five bees, zero fuss. You handle hard things gently.',
    'Let 5 bees buzz past in one run',
    (w, c) => w.beesPassed >= 5,
  ),
  Postcard(
    'clean',
    Artwork.recall,
    'Sharp as ever',
    'Two hundred points without a single bump. That focus is all yours.',
    'Score 200 points in a row without a bump',
    (w, c) => w.cleanPoints >= 200,
  ),
  Postcard(
    'score300',
    Artwork.water,
    'Sip, hop, repeat',
    'Three hundred points! A glass of water would love to celebrate with you.',
    'Reach 300 points',
    (w, c) => w.score >= 300,
  ),
  Postcard(
    'score500',
    Artwork.body,
    'Strong, inside and out',
    'Five hundred points. Your body is doing a lot today, and so are you.',
    'Reach 500 points',
    (w, c) => w.score >= 500,
  ),
  Postcard.sticker(
    'clouds5',
    'cloud',
    'Cloud hopper',
    'Five clouds in one run. You know how to find the soft places.',
    'Land on 5 clouds in one run',
    (w, c) => w.cloudLandings >= 5,
  ),
  Postcard.sticker(
    'rainbow',
    'rainbow',
    'After the rain',
    'Two bumps and you kept going. Hard days pass, and you are still here, shining.',
    'Get bumped twice and still reach 150 points',
    (w, c) => w.bumps >= 2 && w.score >= 150,
  ),
  Postcard.sticker(
    'gem',
    'gem_stone',
    'A treasure of hearts',
    'Twenty-five hearts in one run. Every one of them is a reminder that you are loved.',
    'Catch 25 hearts in one run',
    (w, c) => w.heartsTaken >= 25,
  ),
  Postcard.sticker(
    'butterfly',
    'butterfly',
    'Butterfly heart',
    'Thirty flaps of those wings. Gentle things can be strong too.',
    'Flap 30 times in one run',
    (w, c) => w.flaps >= 30,
  ),
  Postcard.sticker(
    'star',
    'glowing_star',
    'Lucky star',
    'Wings, a bubble and a magnet in one run. The universe is on your side today.',
    'Catch all three power-ups in one run',
    (w, c) => w.powersTaken.length >= 3,
  ),
  Postcard.sticker(
    'bee',
    'honeybee',
    'Bee kind to yourself',
    'Fifteen bees, all buzzing past. You kept your calm, and that is a superpower.',
    'Let 15 bees buzz past in one run',
    (w, c) => w.beesPassed >= 15,
  ),
  Postcard.sticker(
    'stars',
    'milky_way',
    'Through to the stars',
    'You played from daylight into a sky full of stars. Rest well tonight.',
    'Keep going until the night sky',
    (w, c) => w.distance >= 660,
  ),
  Postcard.sticker(
    'trophy',
    'trophy',
    'Champion',
    'A thousand points. Take a bow, champion. Then take it easy.',
    'Reach 1,000 points',
    (w, c) => w.score >= 1000,
  ),
  Postcard.sticker(
    'crown',
    'crown',
    'Queen of Buddy Hop',
    'Every postcard collected. Thank you for taking such good care of yourself.',
    'Collect every other postcard',
    (w, c) => c.ownedCount >= 19,
  ),
];

Postcard? postcardById(String id) => postcards.where((p) => p.id == id).firstOrNull;

/// The postcards newly earned by [w], given the ids already [owned].
/// Never returns one already owned, so it can be called every frame.
List<Postcard> newlyEarned(HopWorld w, PostcardContext c, Set<String> owned) {
  final out = <Postcard>[];
  for (final p in postcards) {
    if (owned.contains(p.id)) continue;
    final ctx = PostcardContext(onPeriod: c.onPeriod, runOver: c.runOver, ownedCount: owned.length + out.length);
    if (p.earned(w, ctx)) out.add(p);
  }
  return out;
}
