# Buddy Hop: a cosy runner for hard days

## The front door
On Today, your comfort buddy sits on the rim of the centre circle with its feet over the edge and a small "Play" tag under it ("Play Buddy Hop with Cat" for TalkBack). It pops up once the ring has drawn in. Tap it and the buddy flies off the ring into the game (a shared-element, Hero, transition) and lands on the grass.

## Sideways
The game turns the phone to landscape and hides the status and navigation bars while it is open, and puts both back when you leave. A runner needs to see what's coming: sideways, about 18 buddy-widths of world are in view instead of 7. The start controls sit in a card along the right edge, the end of a run slides in from the right with Play again first, the breathing minute puts the buddy beside the words, and a postcard opens with the picture beside its message. New postcards, milestone banners and tips share one lane under the score, so they never overlap.

## The character
The 15 animals were cut out of the owner's animal-grid image (rembg with the U2-Net model, holes filled, edges cleaned, flat cut-offs rounded) into transparent sprites. There is no frame or circle around the buddy anywhere in the game. In play it stands on two little feet in a colour picked for each animal, trots, stretches up on a hop, squashes on landing, leans into the jump, kicks up dust and blinks while protected after a bump.

## What happens in a run
- **Ground:** pebbles, flowering bushes and puddles. Tap to hop, hold to hop higher.
- **In the air:** friendly clouds to land on (out of reach of a tap, reached with a held hop, one-way so you pass up through them), with a row of hearts on top. Hearts in arcs over obstacles, collected in one held hop. Bees that buzz high on a wave: stay low and let them pass, hop into one and it's a bump.
- **Power-ups in floating bubbles:** wings (tap to flap for 7 seconds), a bubble shield (the next bump costs nothing) and a heart magnet (hearts drift to you for 8 seconds). Active ones show as small timers under the score.
- **The sky changes as you go:** day, golden hour, dusk and a starry night with a moon, then dawn again. In the dark theme it runs through three night skies.
- **Every 100 points:** a banner with a kind line ("Main-character energy", "Cramps who?") and confetti.
- **Tips appear once, when something new is on screen:** the first hop, the first cloud, the first bee, the first bubble, and each power-up.

## Postcards: the owner's 11 illustrations and 9 stickers
Each illustration is a postcard earned by a moment in the game, with its own message. They are kept across runs in the encrypted settings, appear as a card at the top of the screen when earned, are listed on the end sheet, and live in a gallery (locked ones are blurred and say how to earn them). Every one can be earned on Gentle.

| Postcard | Earned by |
|---|---|
| Hello, brave heart | Finishing your first run |
| Still playing (It's my period) | A run of 20+ points on a period day |
| Head in the clouds (Self care) | Landing on a cloud |
| A garden of hearts | 10 hearts in one run |
| Hey, gorgeous (mirror) | 100 points |
| Light as a feather (twirl) | Flying with wings |
| Wrapped in warmth (hot water bottle) | A bubble shield saving you |
| Calm through the buzz (cramps) | 5 bees passing in one run |
| Sharp as ever (recall) | 200 points in a row without a bump |
| Sip, hop, repeat (water) | 300 points |
| Strong, inside and out (body) | 500 points |
| Cloud hopper (cloud sticker) | 5 clouds in one run |
| After the rain (rainbow) | 2 bumps and still 150 points |
| A treasure of hearts (gem) | 25 hearts in one run |
| Butterfly heart (butterfly) | 30 flaps in one run |
| Lucky star (glowing star) | All three power-ups in one run |
| Bee kind to yourself (honeybee) | 15 bees in one run |
| Through to the stars (milky way) | Playing into the night sky |
| Champion (trophy) | 1,000 points |
| Queen of Buddy Hop (crown) | Every other postcard |

The nine stickers are Microsoft Fluent 3D emoji (MIT), the same family the app already uses, so they sit well next to the owner's art. A postcard can be earned only once: what's owned is only ever added to, and the end sheet lists each new one once.

## Screens
Everything is in the scene. The start controls (Gentle or Lively, Play, Postcards, Breathe) sit on a card that rises from the ground under the buddy. While you play there's only a close button, the score with three small buddy faces for lives, and Pause. When a run ends, a sheet slides up from the ground with an illustration, the points, hearts and best, the postcards earned, Play again and the breathing minute.

## Why it's built this way (evidence, not assumptions)
- **Challenge distracts, ease doesn't.** In cold-pressor studies with computer games (Rodriguez, Liverpool John Moores University; 4 studies), pain tolerance rose with game *demand*: in one study from 28 s at baseline to 50 s on easy and 108 s on hard. So the first run is **Lively** and speeds up; **Gentle** is one tap away and remembered. New things keep appearing (clouds, bees, power-ups, the sky), which keeps attention on the game.
- **Frustration works against relief**, so failure is soft: three lives, 1.4 s of protection after a bump, a shield power-up, forgiving hitboxes, jump buffering, and a kind ending, never "Game over".
- **Goals beyond one run.** Postcards give a reason to come back and a quiet gallery to look at, and each carries a kind line rather than a score brag.
- **Playable curled up.** One thumb, anywhere on the screen. No sound files.
- **Slow breathing as a second door.** "Breathe with <buddy> for a minute": 6 breaths, 4 s in and 6 s out, the buddy filling up and letting go in a soft glow (no circle). In a lab study (Jafari et al., *Pain*, 2020, 48 healthy volunteers, heat pain), 6 breaths a minute with a long breath out lowered pain ratings most. Lab evidence in healthy people, so it's offered as a calm pause, not as treatment.

## Fairness, proven
- Physics and the level generator are pure Dart (`lib/game/hop_engine.dart`) on a fixed 1/120 s step, so they're deterministic.
- Every obstacle, at every speed of both paces, can be cleared with a tap or a hold: the **narrowest timing window is 450 ms** (the test requires 100 ms).
- Gaps between ground obstacles are never shorter than a full hop plus 0.32 s to react (10,000 obstacles per pace).
- Clouds, bees and power-ups each sit in their own stretch with a full held hop plus reaction of clear ground on both sides, checked over 10 minutes of generated level per pace, so they never make an obstacle harder.
- Walking under a bee is always safe (lowest point of the wave clears the buddy by more than 0.1 units); hopping into one is a bump.
- A timed bot clears 2,000 obstacles per pace with zero bumps, with all of the above in play.
- Widget tests: opening from the ring, hopping, pausing, the kind ending, best score and postcards saved, the gallery, a 45 s autopilot run that earns postcards mid-run and shows the milestone banner, the breathing minute, and Android tap-target, label and contrast guidelines on the start controls and end sheet at 360x640, light and dark, 1.0x and 2.0x.

## Not verified
- Frame rate on a real phone. Drawing is one CustomPainter repainting from a ValueNotifier; the HUD rebuilds per frame but is small. The emulator run should confirm it.
- Real-finger feel of tap versus hold, and whether the postcard goals feel well spaced. The numbers come from standard platformer tuning and the tests above, not from play-testing with people.
