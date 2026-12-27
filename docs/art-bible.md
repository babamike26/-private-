# Art bible

The look of the game, for J-Rose, Mike and both Claudes. Read "Quick rules" before you design anything that a
player sees. Read the rest only when you need it.

Each rule has a tag:

- **[Decided]** J-Rose or Mike said it. Do not go against it without asking that person.
- **[In use]** The game does it now. Follow it unless you have a reason.
- **[Proposed]** Not agreed yet. Use it as the default, and say so when you show the design.

## Quick rules

1. Ancient Rome first, then Greece and its myths. The Colosseum is the stage for every mode. [Decided]
2. The audience is teenagers. Darker and grittier than usual Roblox. Not shiny, not cute, not a toy. [Decided]
3. Everything looks used: worn bronze, chipped paint, cracked marble, weathered wood, stained cloth. [Decided]
4. Muted, earthy colours, plus one strong accent colour for each object. [Decided]
5. No pastels, and no neon as a surface colour. Neon is only for things that glow: fire, lava, magic. [Decided for
   surfaces, In use for glow]
6. Creatures are threats, not mascots. No friendly eyes, no smiles. [Decided]
7. No blood and no gore, also when a hit is heavy or a limb comes off. [Decided]
8. The shape must read from across the arena first. Detail comes second. Chunky parts, real proportions. [Decided]
9. Use the [palette](#palette) below. Do not invent another gold or another red. [Proposed]
10. Show your human a picture before you build a model. Every approved set below was chosen that way. [In use]

Exception: the wall of flesh in Maze Race is a cartoon monster on purpose (pink, big rolling eyes, creepy and
funny). J-Rose chose it. Do not copy that look to other modes. [Decided]

Exception: coin shop items are "Silly Roman", Roman things with a joke, and may be cute (J-Rose, Dec 27, 2026). Do not copy
that look to the modes. See [cosmetics](specs/cosmetics.md). [Decided]

## Yes and no

The top row was rejected by J-Rose as too shiny and childish. The bottom row is the darker remake that is in the game.

![Rejected toy-like crew, figureheads and kraken above the final darker ones](art-bible/yes-no.jpg)

What changed: smiles became hard faces, round toy shapes became carved ones, bright yellow became old wood and bone,
and pink became dark leviathan brown.

## The world

![Six marble god statues in the arena in daylight](art-bible/arena-ingame.jpg)

- Light: late afternoon (16:30), warm sun, long shadows, light golden haze. [In use]
- Base colours: cream limestone and marble, golden sand. Crimson banners and gold trim are the accents. [In use]
- Purple belongs to the Emperor. Do not use it for other things on the map. [In use]
- Buildings: round arches, columns, pediments, terracotta roofs, SPQR banners. When Roman and Greek are both possible,
  choose Roman (Mike, for the mountain). [Decided]
- Big set pieces rise from the pit and sink back. The arena is restored after each mode. [In use]
- Sizes and places that you must respect are in [world and arena](guide/world.md). Keep centre builds below Y 160.
- A mode may change the light for its own mood, then must put it back. Statue Hide goes dark blue: [In use]

![The arena in the dark phase of Statue Hide, with the hint bar at the bottom](art-bible/arena-dark.jpg)

## Palette

![Colour swatches with names and hex values](art-bible/palette.png)

These values are already in the map or the code. The game also has many near-copies of them (several golds, marbles,
reds and blues). Making these the only ones is **[Proposed]**. Use them for new work. Do not recolour old work
only for this.

| Group | Name | Hex | RGB | Roblox material | Use |
| --- | --- | --- | --- | --- | --- |
| Stone | Marble | `#ece7dc` | 236, 231, 220 | Marble | Statues, columns, temples |
| Stone | Limestone | `#d6c4a0` | 214, 196, 160 | Limestone | Colosseum walls and seats |
| Stone | Travertine | `#d6c8b0` | 214, 200, 176 | Limestone | Mode buildings |
| Ground | Sand | `#dec08c` | 222, 192, 140 | Sand | Arena floor |
| Stone | Slate | `#2d231e` | 45, 35, 30 | Slate | Dark openings |
| Stone | Basalt | `#302622` | 48, 38, 34 | Basalt | Lava pit |
| Metal | Gold | `#d4af37` | 212, 175, 55 | Metal | Trim, signs, prizes. Trim only, never a whole building |
| Metal | Bronze | `#966832` | 150, 104, 50 | Metal | Fittings, armour, posts |
| Metal | Verdigris | `#68927c` | 104, 146, 124 | Metal | Old bronze |
| Metal | Iron | `#2d2d32` | 45, 45, 50 | Metal | Gates, chains, bands |
| Wood | Oak | `#785430` | 120, 84, 48 | WoodPlanks | Decks, props |
| Wood | Dark wood | `#462e1a` | 70, 46, 26 | Wood | Beams, frames |
| Cloth | Rope | `#967a52` | 150, 122, 82 | Fabric | Rope, lashings |
| Cloth | Linen | `#e2d6ba` | 226, 214, 186 | Fabric | Sails, awnings, togas |
| Accent | Crimson | `#8c1616` | 140, 22, 22 | Fabric | Banners, sign boards |
| Accent | Terracotta | `#b85a3a` | 184, 90, 58 | Brick | Roofs, pots |
| Accent | Pompeii red | `#963428` | 150, 52, 40 | Plaster | Painted walls |
| Accent | Lapis | `#2d4178` | 45, 65, 120 | any | Mosaics |
| Accent | Porphyry | `#692855` | 105, 40, 85 | Marble | Mosaics |
| Accent | Emperor purple | `#5a1e6e` | 90, 30, 110 | Fabric | The Emperor only |
| Accent | Laurel | `#5a7834` | 90, 120, 52 | any | Wreaths, vines |
| Glow | Fire | `#ff9628` | 255, 150, 40 | Neon | Torches, braziers |
| Glow | Lava | `#ff6414` | 255, 100, 20 | Neon or CrackedLava | Lava |
| Glow | Lightning | `#78dcff` | 120, 220, 255 | Neon | Jupiter, charged things |
| Glow | Medusa green | `#78ff78` | 120, 255, 120 | Neon | Only her gaze: it means "you turn to stone" |
| Glow | Plague green | `#5ac83c` | 90, 200, 60 | Neon | Infection |

### Teams and players

| Team | Hex | RGB |
| --- | --- | --- |
| Red | `#b02626` | 176, 38, 38 |
| Blue | `#265cb0` | 38, 92, 176 |
| Green | `#2d9646` | 45, 150, 70 |
| White | `#ebebe6` | 235, 235, 230 |

- Two teams: red against blue. Red and blue are the Shield Wall values, green and white the Chariot Race values.
  One set for all modes is [Proposed]. Today each mode has its own shades.
- Four teams: add green and white, the real Roman circus factions. [In use in Chariot Race]
- Ship cities in Naval Battle keep their own colours: Corcyra blue, Corinth red, Athens ochre, Sparta green. [In use]
- Team colour goes on one big flat area (shield face, sail stripe, sash). The rest of the object stays natural.
  [Proposed]
- Give each team a second sign too, such as an emblem or a shape, for colour-blind players. [Proposed]
- Where each player has a colour, clear beats muted: Olympus balls and balloons use bright sets of 10 colours. Ball Sumo
  shows the darker way to do it. [In use]

## Approved model sets

Use these before you ask for something new. IDs are in `src/shared/ModelAssets.luau`.

### Medusa (`medusa_v01`)

![Medusa on her pedestal with broken columns and two petrified players](art-bible/medusa.jpg)
![Close view of the face of Medusa](art-bible/medusa-face.jpg)

J-Rose chose design B3, "rearing". Cracked marble-green skin, dark teal scales, old bronze rings, fangs, blank white
eyes. Also in the set: broken columns, rubble, pedestal, two petrified players. The mode shows her at 4 times size.
**Reuse for:** any ruin or curse scene.

### Roman gods (`romangods_v02`)

![Jupiter, Neptune, Mars, Minerva, Mercury and Pluto as marble statues](art-bible/roman-gods.jpg)

Approved by J-Rose. White weathered marble with cut-stone shading; only trim and weapons are gold. 9 to
10.6 studs tall on a 2-stud pedestal. Each god reads by outline alone: bolt, trident, spear and shield, owl, winged staff, hood and dog.
**Reuse for:** temples, prizes, lobby. Do not use `romangods_v01`; it was a placeholder.

### Duel weapons (`duel_weapons_v01`)

![Worn red shield, gladius with rust spots, back of the shield](art-bible/duel-weapons.jpg)

J-Rose chose look B, "arena scrap": heavy wear, scratches, rust spots. Same red for every fighter.

### Shield Wall (`shieldwall_v01`)

![Crimson and azure curved shields with gold wings and bolts](art-bible/shieldwall-shields.jpg)

J-Rose chose look A, "wings and bolts". Also in the set: gate, archer tower, archer, arrow, two standards.
This is the best example of the team colour rule.

### Naval Battle (`naval_v01`)

![Hull with shot holes, stern castle, masts, cannon, debris and kraken](art-bible/naval.jpg)

Ships break fully: each hull panel has a whole and a broken version, plus splinters and floating debris. Dark wood,
iron bands, stained sails. Four fleet looks are designed: Roman laurel, Greek owl, pirate skull, royal crown. Only the
Roman hull and sail textures are uploaded; the other three are not in the game yet. Kraken: dark brown body, pale
underside, yellow eyes under a heavy brow, no horns.

### Not approved yet

Do not build from these. Mike's answers are pending in issue #119: fountain goddess (M-004), balloon and cannon
(M-005), fire and smoke kit (M-006), Medusa backdrop and animation (M-007, M-008), shark (M-009), Lava Rising shield
(M-010), Roman crowd (M-011), cube energy (M-012).

## Look of each mode

| Mode | Main materials and mood | Signature piece |
| --- | --- | --- |
| Falling Tiles | Mosaic floors in gold, porphyry, terracotta, lapis | Three stacked mosaics |
| Lava Rising | Wood and iron over lava | Siege tower |
| Race to the End | Marble pillars | Temple at the finish |
| Chariot Dodge | Marble gatehouses, dust | Charging herds. No warning markers (Mike) |
| Chariot Race | Circus track, water, marble | Fountain in a pool |
| Naval Battle | Dark wood, iron, stormy water | Kraken and whirlpool |
| Hot Potato Torch | Fluted columns, fire | Altar |
| Mount Olympus Ball Roll | Blue-grey rock, travertine, brick, cloud | Mountain with gold Jupiter |
| Lion Pit | Broken ruins, sand | Lions |
| Build & Battle | Wood and stone blocks, red against blue | The players' own forts |
| Balloon Battle | Striped brick balloons with a gold band | Balloons |
| Ball Sumo | Marble platform | Shield balls |
| Spinning Cube | White marble, gold, bronze, lightning | 30-stud marble die |
| Cannon Siege | Heavy stone | Tower |
| Shark Platform | Wet wood, rope | Raft and sharks |
| Medusa's Gaze | Cracked grey-green marble, green light | Medusa |
| Gladiator Gauntlet | Iron, wood, traps | Temple finish |
| Plague Touch | Poor village, sick green | Infected glow |
| Burning Village | Pompeii houses, smoke, ember orange | Volcano |
| Gladiator Duels | Sand, worn steel | The two fighters |
| Shield Wall | Crimson against azure | The shield line |
| Statue Hide | White marble and gold, dark blue phase | Six gods |
| Maze Race (in build) | Five themes: hedge, catacomb, marble, sandstone, bronze | Cartoon wall of flesh |

New mode: choose two main materials, one accent, one signature piece, and one glow colour at most. [Proposed]

## Effects

- One glow colour has one meaning. See the palette. [Proposed]
- Hits feel heavy: camera shake, knockback, dust, chips. No blood. [Decided]
- Stone breaks into dust and chips, wood into splinters, ships into floating debris. [In use]
- Fire: stylised painted flames with clear shapes. [Proposed, waits for Mike in #119, M-006]
- No sand drifts on the floor. Mike does not want them in any mode. They were removed in his test copy;
  the live place may still have them. [Decided]

## Interface

| Part | Now in the game | Tag |
| --- | --- | --- |
| Map signs | Garamond, gold `#d4af37` on crimson `#8c1616` | [In use] |
| HUD text | GothamBold; GothamBlack for big numbers | [In use] |
| HUD panel | Dark warm brown (40, 25, 20), transparency 0.2 to 0.35, corner radius 8 | [In use], shades differ |
| HUD panel, water modes | Navy (20, 40, 60) | [In use] |
| Text colour | White, or pale gold (255, 225, 140) for the key word | [In use] |
| States | Good (90, 190, 90), warning (230, 200, 60), danger (200, 40, 30) | [In use] |

For new screens: Garamond only for titles and signs, Gotham for all that a player must read fast. One dark panel, one
gold accent. No icon style exists yet. [Proposed]

## Make a new model

1. Mike's side settles the design with Mike and sends a request issue with a picture. J-Rose's side builds it. J-Rose
   sees each new look before the final build.
2. The request says: picture, size in studs, where it stands, which way is front, what moves or breaks, and which
   section of this file it follows.
3. J-Rose uploads. The IDs go in `src/shared/ModelAssets.luau` by PR. Models from Blender merge only when J-Rose says so.

| Item | Rule |
| --- | --- |
| Scale | 1 Blender unit = 1 stud. A player is about 5 studs tall |
| Front and pivot | Front is -Z. Pivot at the bottom centre, or at the grip for things that are held |
| Triangles | Small prop under 500, hand or deck prop under 1,500, large prop under 6,000, whole set under 60,000 |
| Hero creatures and statues | May go higher: a god is under 8,000, Medusa is about 19,700 |
| Texture | One baked colour texture for each mesh, 1024 px or less, named `<Name>_color.png` |
| Wear | Add grime, scuffs and less saturation (`WEAR=1` in `tools/models/lib/rbxkit.py`) |
| Things that break | Ship a broken version and debris |
| Collision | Invisible simple parts in code. The mesh is only the look |
| Fallback | Code keeps a plain-part version if the mesh does not load |
| Import | Studio 3D importer, Scale Unit Stud, factor 1. It turns each mesh half a turn; code turns it back |

More detail: [tools/models](../tools/models/README.md).

## Check a design

- Does it look right next to the Colosseum in late afternoon light?
- Can you name it from its outline at 200 studs?
- Is there only one accent colour, and is it from the palette?
- Does it look used?
- Would a 15-year-old call it a toy for small kids? If yes, change it.

## Open points

Both humans must agree before these change from [Proposed] to [Decided]:

1. One palette, with one gold and one red and blue for all modes.
2. One glow colour for each meaning.
3. Fonts and panels for new screens, and an icon style.

Change this file by PR. Add new approved looks here in the same PR that adds their model IDs.
