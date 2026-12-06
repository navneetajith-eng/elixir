# Elixir design language

Elixir is a workout tracker that should feel like a made object from the Arab world, specifically Palestinian and
Emirati craft, and not like a generic fitness app with ornament on top. This document is the reference for anyone
drawing, building or reviewing a screen. `curse/Theme/Palette.swift` stays the only source of colour values.

## 1. What the owner asked for

- The base style is **Script**: today's calm layout, with large Arabic lettering sitting tone-on-tone inside cards.
- **Pattern everywhere, but subtle.** Arabic, Palestinian and Emirati patterns across every screen, the keffiyeh
  included. "Like the Majlis mock-up, but not as crazy."
- **More woven things**, scattered around the screen, not only on the History runner.
- Lettering must **make sense to an Arabic reader**. No random letters.
- Every design is checked by a separate design critic before it is shown or built (section 8).
- It must still feel like a **fitness app**. The owner rejected a keffiyeh fishnet across the whole background and
  woven borders down both sides of the screen for that reason (2026-12-06). Screen grounds stay plain.
- The **logo** (the branch emblem) must be present on Home, and the ELIXIR wordmark must be heavy and carry brand
  identity.
- **Visible pattern accents scattered across cards** (2026-12-06). The owner pointed at two stat tiles: a navy tile
  closed by a keffiyeh net hem, and a pale tile with an embroidered ribbon cutting diagonally across one corner.
  "They have these random patterns that make it look good as a whole... I want patterns like these scattered
  across. I don't want to have to say these things." Placing accents is the designer's and the critic's job
  (sections 4a and 8), not something the owner should have to ask for.

## 2. Colour, briefly

| Role | Light | Dark |
|---|---|---|
| Ground | ivory | charcoal |
| Tile / recessed | two steps darker than the ground | two steps lighter |
| Primary ink | navy | parchment |
| Accent, primary action | maroon | maroon |
| Trim, small marks | gold | gold |

Maroon, navy, gold and ivory are the only hues. A pattern never introduces a new colour.

## 3. Pattern vocabulary

Each pattern has one job. Do not use a pattern outside its job.

| Pattern | From | Looks like | Job in the app |
|---|---|---|---|
| Keffiyeh fishnet | Palestinian keffiyeh | Net of small diamonds with a knot at each crossing | Fill inside a card or sheet, tone-on-tone. Never the whole screen ground |
| Keffiyeh leaves and bold lines | Palestinian keffiyeh border | A row of slanted leaves between heavy double lines | Divider between sections; card borders |
| Tatreez | Palestinian cross-stitch embroidery | Motifs built from small stitches on a grid: eight-point star, cypress tree | Markers (week days, chart points), corners, small accents |
| Sadu | Emirati Bedouin weaving | Lengthwise stripes, horse-teeth triangles, diamonds, twill | Bands, hems on tiles, the History runner. Not full-height screen borders |
| Talli | Emirati braided metallic trim | A tight gold chevron braid | Thin trim on the primary card, primary button and tab bar |
| Khoos | Emirati palm-frond plaiting | Over-under basket weave | Fill of recessed surfaces and empty states, tone-on-tone |
| Keffiyeh net hem | Palestinian keffiyeh | The fishnet at full contrast in a short band: dark net with knots on a pale ground, at least two rows of mesh, both edges on a row of knots | Accent closing the foot of a card or tile (section 4a) |
| Embroidered ribbon | Tatreez and talli trim | A maroon band of pale cross-stitched eight-point stars (stepped edges, never smooth petals) between gold rules, with a fringe | Accent: a hem, or a ribbon laid diagonally across one corner of a card (section 4a) |
| Rug lattice | Majlis rug | Diamonds joined by hooked lines | Inside maroon cards, tone-on-tone |
| Arch, crescent, towers | Regional architecture and poster art | Pointed arch, thin crescent, crenellated skyline | Tile shapes, header silhouettes |
| Branch emblem and stitched diamonds | The Elixir logo | Stem with a chevron crown and paired leaves in maroon, navy and gold | Brand mark in the Home header; never used as a repeating pattern |

Notes on meaning, so nothing is used carelessly:

- The fishnet, leaves and bold lines are commonly read today as the sea and fishing, the olive tree, and trade
  routes. Historians say these readings are modern, so the app never labels them with a meaning.
- Tatreez motif names change from village to village (the same star is a moon in Ramallah and a star in Hebron).
  The app uses the shapes and does not name them in the interface.
- The sadu motifs in the app are original drawings in the sadu manner, not copies of a specific weaving.

## 4. How much pattern

The owner wants a lot of pattern that still reads as quiet. These limits keep it that way.

1. **Tone-on-tone by default.** A ground or fill pattern is drawn one or two steps from the colour behind it.
2. **Full contrast only in small places:** bands up to 15 pt tall, markers up to 24 pt, trims up to 5 pt, and the
   accents of section 4a.
3. **Text never sits on a full-contrast pattern.** Text may sit on a tone-on-tone pattern.
4. **Screen grounds are plain.** Pattern lives inside cards, tiles, bands and trims, so the screen still reads as a
   fitness app at a glance. No pattern runs the full height or full width of the background.
5. **Woven details on every screen**, attached to an element: a woven strip closing the primary card, a woven hem
   on stat tiles, a braid along a card's top edge.
6. Dividers and trims stay few: one divider pattern per screen. Accents (section 4a) are counted separately.
7. Numbers and the primary action stay the most visible things on the screen. If a pattern competes with them,
   quieten the pattern.

## 4a. Accents

An accent is a small piece of pattern at full contrast, attached to one card: a hem across its foot (up to 24 pt), or
a ribbon across one corner (band up to 24 pt). Accents are what make the screens look woven as a whole.

1. **Scatter them.** Every screen carries accents on several cards, not only on its primary card. A screen whose
   cards are all plain is unfinished.
2. **Vary them.** Neighbouring cards never carry the same accent, and accents sit in different places (a hem here, a
   corner there). It should look placed by hand, not stamped.
3. **One accent per card**, and never behind text, numbers or controls. Give the card extra room for a hem; lay a
   corner ribbon only where the corner is empty.
4. **Dense working lists stay calm.** A card that is a list of rows (exercises, sets) may take a hem but not a
   corner ribbon; rows of identical small cards alternate two accents at most.
5. Accents use the four hues only, and each mode keeps them readable against its own ground.
6. **The corner ribbon is rare:** one per screen at most, large enough to read as laid across the card (from about
   40% along the foot to half-way up the side), with its fringe hanging straight down to fill the corner below it.
7. **Working lists take net and sadu-teeth hems only.** Maroon there is kept for set marks and the primary action.

## 4b. The opening splash

The splash on a cold launch is the one screen exempt from rule 4: the owner asked for a full-screen wallpaper
(2026-12-06), so the logo's border runs the full height down both sides, as on the icon. It is direction "Loom": the
border woven row by row, the branch stitched in, the wordmark rising out of a gold thread, then a hand-off in which the
branch and wordmark fly into the Home header. Code: `curse/Model/SplashGeometry.swift` and
`curse/Heritage/SplashScreen.swift`. No other screen borrows its full-height borders.

## 5. Lettering

- The lettering in a box is always that box's own Arabic term from `Lexicon` (`curse/Heritage/Bilingual.swift`).
- Per box, pick whichever of these fits and looks best:
  1. **Whole word**, when it fits inside the box at display size.
  2. **Cropped word**, when the box is too small: the whole word set large and running off the box edge. Never a
     shortened spelling, which can become a different word or nonsense.
  3. **First letter** of the head word (the definite article ال is skipped), in its isolated form, for narrow boxes.
- Lettering is tone-on-tone and sits behind the content. English keeps carrying every function.
- Words are set right to left with joined letters, in a real Arabic typeface. Never draw Arabic letters by hand and
  never mirror or stretch them.
- The Arabic must be checked by a native reader before release.

## 6. Layout and type

- Layout stays the current one: header, primary card, greeting, week, stat tiles, charts. Pattern is added to it;
  sections are not moved to make room for ornament.
- English labels: caps, wide display face. Numbers: tabular. Minimum text size 11 pt, body 14 pt or more.
- Touch targets 44 pt or more. Contrast of text against its real background 4.5:1 or more, patterns included.
- Light and dark mode both get every pattern, each with tones chosen for that mode.

## 7. Building patterns

- Patterns are drawn in SwiftUI `Canvas` from pure geometry functions that can be unit-tested, like `SaduWeave`.
- Woven and stitched patterns snap to whole pixels; one path per colour.
- Patterns are decorative: hidden from VoiceOver, and still correct with Reduce Motion and larger text sizes.

## 8. Design critic

Every mock-up and every built screen is reviewed by a separate critic agent before the owner sees it. The critic is
a demanding art director, not a cheerleader. It reads this whole document, looks closely at the image it is given,
judges what is in the image and not what the description claims, and answers:

1. Does it look good: balanced, calm, clearly made on purpose?
2. Is there a lot of pattern, and is it still subtle (section 4)?
3. Is every pattern doing its own job (section 3)?
4. Does the lettering fit its box and follow section 5?
5. Can every label and number be read at a glance?
6. Would anything look wrong or careless to an Arabic, Palestinian or Emirati viewer?
7. Are there enough accents (section 4a), are they varied, and where is one missing? Name the exact cards that
   should gain an accent and which accent, and any card whose accent should go. The owner should never have to ask
   for this.

Its report is a verdict ("ready to show", "ready after small fixes" or "needs rework"), then problems in order of
severity, each naming the exact element and one concrete fix, then up to three things that work and should be kept.
It does not edit files.
