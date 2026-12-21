# Buddy Hop: a cosy runner for hard days

## The front door
On Today, your comfort buddy peeks out of the bottom-right of the cycle ring with a small play badge ("Play Buddy Hop with Cat" for TalkBack). Tap it and the buddy flies out of the ring into the game, a shared-element (Hero) transition. When you leave, it flies back.

## Why it's built this way (evidence, not assumptions)
- **Challenge distracts, ease doesn't.** In cold-pressor studies with computer games (Rodriguez, Liverpool John Moores University; 4 studies), pain tolerance rose with game *demand*. In one study it went from 28 s at baseline to 50 s on easy and 108 s on hard. Hardware, screen size and volume mattered less. So the first run is **Lively** and speeds up as you go. **Gentle** is one tap away for tired days, and the game remembers your choice.
- **Frustration works against relief**, so failure is soft. You get three lives and 1.4 s of protection after a bump. Hitboxes are forgiving, and a press just before landing still counts. The run ends with "Taking a break is self-care too" or "A new best!", never "Game over".
- **Playable curled up.** One thumb, anywhere on the screen: tap to hop, hold to hop higher. No sound files, so it's fine in bed or in class.
- **Slow breathing as a second door.** The start and end cards offer "Breathe with <buddy> for a minute": 6 breaths, 4 s in and 6 s out, with the buddy growing and shrinking. In a lab study (Jafari et al., *Pain*, 2020, 48 healthy volunteers, heat pain), 6 breaths a minute with a long breath out lowered pain ratings most. This is lab evidence in healthy people, so it's offered as a calm pause, not as treatment.

## Fairness, proven
- Physics and the level generator are pure Dart (`lib/game/hop_engine.dart`) on a fixed 1/120 s step, so they're deterministic.
- Every obstacle, at every speed of both paces, can be cleared with a tap or a hold. The **narrowest timing window is 450 ms** (the test requires at least 100 ms).
- Gaps are never shorter than a full hop plus 0.32 s to react. This is checked on 10,000 generated obstacles per pace.
- A simple timed bot clears 2,000 obstacles per pace with zero bumps.
- Widget tests cover opening from the ring, hopping, pausing, the kind ending, saving the best score (in the encrypted settings), and the breathing minute. Android tap-target, label and contrast guidelines pass on the game cards at 360x640, light and dark, 1.0x and 2.0x.

## Not verified
- Frame rate on a real phone. Drawing is one CustomPainter repainting from a ValueNotifier, with no widget rebuilds per frame. The emulator run should confirm it.
- Real-finger feel of tap versus hold. The numbers come from standard platformer tuning and the tests above, not from play-testing with people.
