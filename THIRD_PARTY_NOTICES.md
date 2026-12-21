# Third-party notices

SheCare bundles the following third-party assets. The same licence texts are
shown in the app under Settings → Open-source licences.

## Fluent Emoji (3D) — Microsoft

- Source: https://github.com/microsoft/fluentui-emoji (`assets/<Name>/3D/*_3d.png`)
- Licence: MIT. Copyright (c) Microsoft Corporation. The LICENSE file was read
  from the repository on 2026-12-21 and is copied verbatim to
  `app/assets/licenses/fluentui-emoji-LICENSE.txt`.
- Changes: resized from the 256 px originals to 84 / 168 / 252 px and
  re-encoded as lossy WebP with alpha (`app/assets/emoji/`, `2.0x/`, `3.0x/`).
  Twelve of them also have a 768 px master in `app/assets/emoji/hd/`: the
  256 px original upscaled 4x with Real-ESRGAN (`realesrgan-x4plus`, BSD-3,
  run offline at build time, not shipped), blended 65/35 with a Lanczos
  upscale, alpha rebuilt from the original's mask, downsized to 768 px.
- Files used: drop_of_blood, pink_heart, sparkling_heart, sparkles,
  spiral_calendar, cherry_blossom, tulip, hibiscus, hot_beverage,
  teacup_without_handle, droplet, pill, crescent_moon, sun, sleeping_face,
  relieved_face, seedling, potted_plant, locked, shield, bar_chart,
  thermometer, bell, key, lotus, memo.
- Buddy Hop sticker postcards (`app/assets/art/stickers/`, 256 px originals
  re-encoded as WebP, otherwise unchanged; read from the repository on
  2026-12-21): cloud, rainbow, gem_stone, butterfly, glowing_star, honeybee,
  milky_way, trophy, crown.

## Plus Jakarta Sans — Tokotype

- Source: https://github.com/tokotype/PlusJakartaSans (static TTFs:
  Regular, Medium, SemiBold, Bold)
- Licence: SIL Open Font License 1.1. Copyright 2020 The Plus Jakarta Sans
  Project Authors. Full text: `app/assets/fonts/PlusJakartaSans-OFL.txt`.
- The "s" in the SheCare mark is an outlined Plus Jakarta Sans 800 glyph,
  which the OFL permits for a logo.

## Noto Sans — Google

- Used for PDF exports. SIL Open Font License 1.1: `app/assets/fonts/OFL.txt`.

## Owner-supplied illustrations

- Source: twelve images supplied by the project owner, who states they hold
  the rights to use them (21 December 2026). Originals are kept outside the
  repository; `app/assets/art/` holds 600 px square WebP crops and
  `app/assets/art/sprites/` the 15 animals cut from the owner's animal-grid
  image as transparent 256 px WebP characters. Backgrounds were removed
  offline with rembg (MIT) and the U2-Net model (Apache 2.0); neither tool
  nor model ships in the app.
- Visible third-party marks in the originals, for the owner to confirm before
  a public release: `selflove_heart` (signature "Asma Original", bottom
  right), `drinking_water` (artist signature, bottom left), `body` (the
  source file was titled as a Freepik "Premium Vector"; Freepik Premium
  licences require a subscription and forbid redistribution of the file as
  is). Signatures were not removed.
