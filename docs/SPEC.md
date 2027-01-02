# The ARPG suite

A 3D action RPG in the style of Path of Exile 2, seen from above: a hero fighting crowds of monsters through dark dungeons. The suite
states that game as seven playable milestones, each an example with a bar it passes or fails. Every engine compared builds the same
milestones from the same assets, and is measured the same way. An example is never a recreation of that game: its levels, characters
and art are the suite's own.

The engines compared are Gyre (Haxe, compiled to JavaScript for the web and through hxcpp natively) and libwgf (a C library on sokol
and Jolt, compiled with Emscripten to WebAssembly for the web and natively for the desktop).

Both engines' main entries are written in Haxe, libwgf's through its Haxe binding (libwgf-haxe), so the game's language is the same and
only the core differs: libwgf's WebAssembly against Gyre's JavaScript. A feature heavy enough may go into a C library exported to
Haxe, in either engine. Beside libwgf's main entry, a Zen-C entry is the row compiled entirely to WebAssembly, and Beef and daslang
entries are optional extra rows. raylib in C is the yardstick both are related through, as in their earlier comparisons.

Each engine builds the milestones in its own order, and the two are compared at each milestone as each reaches it. This file is the
spec both engines cite. A change to it is agreed for both.

## 1. The targets

Every milestone passes on two targets:

- **Native:** the desktop build.
- **Web:** a page in Chrome, or a browser built on Chromium (Edge, Brave). Other browsers aren't a target yet.

Each target is checked on two machines:

- **The desk machine:** 60 frames a second, every frame.
- **A mid laptop with an integrated GPU:** the milestone's stated budget. This is the player the web build is for. It is an i7-9750H
  with Intel UHD 630 graphics, 1920x1080 at 60 Hz, on Windows 11. Its page runs in Edge, which Windows' graphics settings hold to the
  UHD 630, as it also has a discrete GPU.

The aim is 60 frames a second everywhere. The web may drop to 30 when a milestone's measurements show 60 can't be held there, decided
per milestone from its numbers. At 30 the frame's budget doubles to 33.3 ms, and the fixed steps stay at 60 a second, two in each
frame.

Phones aren't a target of the comparison. An engine may keep a phone as an extra bar of its own (libwgf keeps a moto g power 2021),
reported beside the suite's.

A page may use several cores through a `SharedArrayBuffer` where it is cross-origin isolated (its server sends
`Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp`, or a service worker shim adds them). A
page that isn't isolated must still run, on the cores it has without shared memory.

A page is drawn at its size in CSS pixels times its screen's pixel ratio, and at most 2 times, in each direction: the text and the UI too.
Where the screen has more, the browser enlarges the page to it. A `scale` of 1 draws the 3D scene at that size. The desk and the laptop
have a ratio of 1 at a browser zoom of 100%, which timed runs are at, so nothing changes there.

## 2. The budget and the measurements

A frame's budget is 16.7 ms at 60 frames a second, split roughly:

| Part | Budget at 60 frames a second |
| --- | --- |
| Physics: the fixed steps' collision and movement | 4 ms |
| Animation and skins: clips sampled and blended, bones placed, skin matrices | 3 ms |
| Drawing on the CPU: culling, sorting, recording the draws | 4 ms |
| The game's own code | 2 ms |
| Spare, for the browser and the GPU's wait | 3.7 ms |

A milestone passes when its example holds the budget over a timed run: warmed up for 120 frames, then 600 frames timed, each part's
mean and 95th percentile reported. A run that only holds the mean doesn't pass.

The times are the CPU's: a frame's time is the main thread's work on it, not the time between frames, which on the desk machine is the
display's refresh. Where work is done on the GPU in one engine and on the CPU in the other (skinning: libwgf poses on the CPU and skins
on the GPU), each part counts the CPU's share, and the GPU's frame time is reported beside them where the target can measure it. Work
on other threads is reported as its own figure, and the main thread's wait for it counts in the part that waits.

Every run is the same in both engines: the suite's seed, the monsters' places and the camera's path from a file in the suite, and the
player's input scripted, so two runs of a milestone draw the same frames.

Both draw the screen with 4x MSAA. A platform may grant fewer samples, and the line records the count granted.

Every run prints one JSON line in the suite's format (docs/MEASUREMENTS.md): the engine, the milestone, the target, the machine,
the counts, the frame time's mean and 95th percentile, each part's, and the example's code and assets on the web, gzipped, measured
the same way by both engines.

## 3. The milestones

### M1. One room, one hero

The hero moves through a small room of walls, steps and ramps. The player moves it in one of two modes, one at a time. F2 switches
between them, and it starts with WASD. In a page, `?controls=click` starts it with clicks.

- **WASD:** the keys move the hero relative to the camera. It faces the cursor's place on the ground, standing or moving, so it strafes
  and runs backwards when the cursor is to its side or behind it. A left click doesn't move it: from M2, it attacks.
- **Click to move:** the hero runs to the place clicked, around the room's walls, and faces the way it runs. The keys don't move it.

In both, the right button and Space attack toward the cursor, on the upper body while the legs keep running.

Shift held keeps the hero standing where it is. With WASD it still faces the cursor, and with clicks, a click turns it to face the
cursor. Backslash (the key's position, not its character) switches between running and walking, in both modes, at 1.36 m/s for the walk.
It starts running.

The camera follows the hero from above, 10 m up and 7 m back, measured from, and aimed at, the hero's middle, 0.9 m up. It is turned
45 degrees about the vertical, so it looks from the +x, +z side along the room's diagonal. It moves with the hero as drawn, at once,
without smoothing or a dead zone. Its vertical field of view is 0.87 radians. The keys move relative to it: W up the screen, D to its right. The hero has idle, walk, a run ahead and one behind, attack and hit clips.

The room's lighting is the same in both engines. Colors are sRGB, lit in linear light:

- **The sun** is color 255 244 228, shining along (0.6, -2, -1). A white surface facing it is lit at 0.76 of its color (an intensity
  of 2.4 where the engine divides diffuse light by pi).
- **The ambient light** is even, color 128 144 176 at 0.5.
- **The sun's shadows** come from one 2048 map with a reach of 30 m. How the map is fitted and its edges filtered is each engine's
  own: libwgf fits it to the first 30 m of the camera's view and takes 4 samples in a 2 by 2 grid, Gyre covers a square 30 m wide
  around the hero and takes 9 in a 3 by 3 grid.
- **The plain blocks**, which don't have a texture, are 131 134 142 (the wall) and 147 151 160 (the ramp), their roughness 0.9 as the
  dungeon pieces'.
- **The tone mapping** is Khronos PBR Neutral at an exposure of 0, and the background is 11 13 18.

An engine needs: collision against a level's mesh with steps and slopes, the cursor's place on the ground, a blend space (the
clips blended by speed), joints turned over a clip's pose (the orientation warp), bone masks for the upper body, and animation events (a named time
in a clip: a footstep, the moment an attack hits).

Strafing and running backwards are at run speed, 4.2 m/s. Two runs play, Run_Forward and Run_Backward, with an orientation warp:

- **The run** is the one nearer the movement's direction, measured from the hero's facing. It switches once the other is nearer by
  12 degrees, crossfaded over 0.2 s with the stride's phase kept.
- **The warp** is the angle left between that run's direction and the movement's, held within 105 degrees and eased at 18 per
  second (1 - exp(-18 dt)) without wrapping. The lowest joint that carries both the legs and the spine (Body) turns by it,
  about the vertical.
- **The turn back:** the spine turns back by 0.85 of the warp (Abdomen 0.3 of that, Torso 0.35, Chest 0.35), and the head by the
  rest (Neck 0.4, Head 0.6). The spine also takes the angle the facing hasn't reached, up to 70 degrees, and turns 90 at
  most. So the head stays on the aim and the chest within about 15 degrees of it, until the spine reaches its limit.
- **The rate:** each clip plays at the hero's speed over its own, as measured from its planted foot: Run_Forward's is 4.29 m/s,
  Run_Backward's 4.55, and Walk's 1.38.
- **The order:** the joints turn after every layer has posed them, the upper body's attack included.

The hero runs until it is where it is going and stops there, without slowing first. Walking is a mode of its own, at Walk's speed
(1.36 m/s, 0.32 of the run's), not a step between running and standing, and Walk plays in reverse for a walk backward. The runs, Walk and Idle blend by speed, eased at 10 per
second, and the warp is whole at any speed and none standing, eased at 14 per second.

The hero's step height is 0.4, against the scaled stairs' 0.375: the room includes every stair type of the kit, the narrow one
too, so the bar tests each.

Passes when: the hero never sticks on a wall or a step, the feet don't visibly slide while running in any direction, an attack hits
at its event's time, and the example's size and frame time are recorded.

### M2. A pack fight

A pack of 50 monsters finds the hero through the room, surrounds it, fights and dies. A death leaves a burst of particles.

An engine needs: a nav mesh built from the level and paths found on it; steering, so monsters follow their paths and keep apart;
hits (an attack's shape finding the monsters it touches); root motion; and an animation state machine for each monster's idle, walk,
attack, hit and death.

Root motion is given as data beside the clips, which don't move their root: how far a stroke of the hero's, or a monster's lunge,
has gone by a time in its clip. The game asks for it each tick and moves the body by the difference. Both engines read the same
data.

What both engines share is in [assets/m2.json](../assets/m2.json), its units in its names or its note:

- **The room** is M1's floors and outer walls, three of its stairs, the ramp, and walls inside on the lower floor. Every gap between
  pieces is at least 1.5 m or too narrow for the agent, so a path is open in both engines or in neither.
- **The lighting, the shadows and the camera** are M1's, and every monster casts a shadow of its own shape. Colors in the file are
  sRGB. A monster's tint is its skin's color: it is decoded, and multiplied in linear light with the outfit's base color where
  that texture's alpha is 1, not at all where it is 0, and in part between.
- **The characters** are on Quaternius's Universal skeleton (docs/MODELS.md): the hero the fantasy Ranger, 28,110 triangles, and
  the pack zombies in four outfits, each just under 6,000 in one material. Each outfit is one file on its body's skeleton, and
  each body has its own clips. The hero runs and doesn't walk in M2.
- **The tick** is 60 a second, and it decides everything: where each body is, what it is doing, and what hits. A time in the file
  has come on the first tick at or after it. What is drawn follows, so a machine that doesn't draw works out the same. Seconds are
  real ones, but for the hero's strokes, whose times are their clips' own. A clip that ends before its time is up holds its last
  frame, and one that doesn't is left.
- **The pack** is 50 monsters, each with its place, outfit and tint. A monster runs to the hero along a path found in
  the tick it first runs, or runs again after it comes back. When it is found again, and how it goes around the others, is each
  engine's own. A game that finds the paths itself does so every `path_ticks`, on the ticks where the tick's number plus the
  monster's own (its place in the file, from 0) is a multiple of it, so the searches are spread. libwgf's agents find theirs again
  once the hero has moved a quarter of the way that is left, the searches sharing a limit a tick, and don't read `path_ticks`.
- **A monster's legs** follow how fast it really goes: it stands, walks or runs, its clip played at its speed over the clip's own
  (`walk_speed`, `run_speed`). Where one gait gives way to another is each engine's own.
- **Distances** (`start_distance`, `reach`) are between centers, across the ground, and count only while the two stand within 0.9
  m of each other in height, half the agent's, so nothing hits up through the raised floor's edge.
- **A monster's attack** starts within `start_distance` of the hero, hits at `hit_seconds` if the hero is within `reach` and the
  arc ahead, and ends at `end_seconds`, its clip left there. It rests for `rest_seconds` in its idle. The hero isn't slowed or
  thrown by a hit. An arc is the whole of it: 120 degrees is 60 to each side.
- **The lunge** is (time, distance) pairs over the attack's clip. The distance is the total so far, linear between the pairs,
  along the monster's facing as the attack began. A wall stops it, and it stops
  `lunge_stops` from the hero's center, so attackers stand around the hero and don't pack in on it.
- **The hero's swing** is three strokes. The clips play `time_scale` times faster than their own times: a hit at 0.24 s, at 1.2,
  comes 0.2 s after the stroke starts. A press plays the first stroke. At a stroke's `end_seconds` the next one starts, the first
  again after the last, if the button is held or was pressed since the stroke started. If not, the stroke's `back` plays, from its
  start, until the hero moves or swings; a `back` that is the stroke's own clip goes on from where it is. A press during it starts
  the first stroke: the chain isn't kept. A stroke hits every living monster within `reach` and the arc ahead.
- **A stroke steps ahead** while the hero stands, and so does its `back`: `steps` is how far its clip has gone by then, in meters,
  `step_rate` times a second of the clip, linear between, along the heading toward the cursor as the stroke began, which the hero
  keeps until the next stroke. It is a move as any other: a wall stops it. The hero turns to that heading at `turn_rate`, as it
  turns to any.
- **A stroke turns on a foot.** `turns_on` stays where the stroke before left it (`ends`, left then right; `stance` before the
  first). So over the stroke's first 0.15 s the hero also moves by the difference between that foot's place at the end of the last
  heading and its place `at` the start of the new one.
- **The controls** are M1's WASD mode: the hero faces the cursor, standing or moving, except during a stroke that steps. The left
  button attacks, as the right one and Space do.
- **Moving, or Shift held,** a stroke plays on the upper body, from spine_01, and doesn't step. A movement key pressed during a
  stroke that steps ends the step, and the stroke goes on over the run. Shift counts as a stroke starts.
- **A hit** plays the hit clip and stops what the monster was doing for its `seconds`. A monster without health plays a death clip
  once, bursts, and doesn't hit or stand in the way. `respawn_seconds` after its death it rises from the ground at its place, with
  its health whole, even where another stands. It can't be hurt until it is up, and the two move apart as steering has them.
- **The burst** is as a monster dies, from `height` above the feet, its particles thrown every way, opaque squares that face the camera, unlit. The
  seed is for one engine's runs to repeat: the engines' generators differ.
- **The hero** without health is back at its start with its health whole.
- **What a hit looks like** is each engine's own: a flash of the one struck, and a flinch of the hero that doesn't stop a stroke or change its place.
- **The timed run's hero** runs M1's circle for 2 s, stands for 2 s, and so on, the circle's turn waiting while it stands. It
  faces the nearest living monster, presses its attack every 1.2 s, and doesn't lose health. Which monster is nearest differs
  between the engines, as their steering does, so their frames aren't the same.

Passes when: 50 monsters hold the budget on the desk machine's page and the laptop's, none walks through a wall, and paths go around other
monsters rather than into them.

### M3. The horde

300 to 600 monsters on the screen at once. The monsters are modular characters, a shared skeleton with parts and wearables, as an
ARPG's are.

An engine needs: several skinned parts driven by one skeleton and one animation state, parts and wearables swapped at runtime, and
the physics, the animation and the skins fast enough for the count, on several cores where the target allows.

What both engines share will be in assets/m3.json, and the zombies' parts in assets/models/horde/:

- **The fight** is M2's, its rules and numbers unchanged but for what this section says. The room is larger, of the same kit at the same
  scale, with places for 600 on both its floors, all around the hero. A run with fewer monsters has the first of them, the nearest.
- **The room** is whole in the file, in the kit's units under `scale`; `hero_start` and each monster's `feet` are in meters. `floors` are a tile
  over a grid, both ends included. `blocks` are solid boxes. A ramp's `top` is the middle of its top edge, on the surface walked on: it
  descends along +z, its `thickness` below that surface. `unseen` are boxes that collide and aren't drawn. `ways` are the stairs and
  the ramps, each a place on the floor above its top and one on the floor past its foot.
- **A zombie** is a head, and one each of arms, body, legs and feet, with accessories or none, on its body's skeleton, playing M2's clips
  for that body. The file gives each one its body, parts, skin's tint and place. Most wear cloth, and one in six some armor. Every part of both bodies has its textures in one atlas.
- **Its material** is the atlas's three textures at their own values: base color white, metallic 1, roughness 1, a normal scale of 1. The
  ORM's red is occlusion, green roughness and blue metallic. Front faces alone are drawn.
- **The detail** is low, about 2,000 triangles for a dressed zombie, at the camera's usual distance, which every timed run uses. High,
  about 6,000, is for a camera brought closer.
- **Parts change** while the fight goes on, in timed runs too. Every `swap_every_seconds` the next monster, in the file's order and
  the first again after the last, changes its part of its `swap`'s kind (Arms, Legs or Feet) for that one, and the next time back.
  The first change is on the first tick at or after `swap_every_seconds`, counted in ticks from the fight's first, so a run's changes
  come at the same ticks in both engines. Every file a run's monsters use, their swaps' too, is loaded before the fight starts.
  One that is dead changes too. An engine may merge a zombie's parts into one mesh, and what the merging costs then counts.
- **The measurement** also has the mean number of monsters attacking, moving, standing and in view over the timed frames. One attacking is
  in the attack's clip, not resting after it. One moving isn't attacking, and really goes faster than 0.4 m/s. One standing is any other
  that is alive. One in view is alive, with its middle, half its height up, inside the camera's view. One out of view is still simulated.
  M3's times are compared only with M3's, beside these counts: its pack starts mostly on the hero's floor, M2's all above it.

Passes when: 300 monsters keep physics, animation and skins within their budgets on the desk machine's page, and 600 hold the budget
on the desk machine natively. The page's figure at 600 and the laptop's at 300 are recorded. The laptop's page holds at least 30
frames a second at 300.

### M4. It looks like a dungeon

Torches along the walls, spell lights that move, blood and scorch marks on the floor, and a glow on the bright things.

An engine needs: many lights per pixel (clustered forward or another way), point lights that cast shadows, normal maps, decals (a
texture projected onto the level), bloom and color grading, and particles that are textured, animated and lit, with trails.

What both engines share is in assets/m4.json, in meters, and assets/keep/, whose pieces are .gltf files with their textures beside them,
shared by name:

- **The fight** is M2's, with the first 50 of M3's zombies, their parts and swaps too, in this hall's places.
- **The hall** is one floor, open to the camera on two sides. `floor` is a tile over a grid, both ends included, its parts 2 m wide. `walls` and
  `props` are drawn, and `solids` and `unseen` are the boxes that collide and make the navmesh, with a floor under them at 0; what is drawn doesn't
  collide. Front faces alone are drawn.
- **A wall opens** only while a wall hides the hero from the camera, which is when straight lines from the camera to at least two of five places go
  through pieces whose `opens` is true: the hero's middle, 0.1 m inside the feet and the top of the head, and the agent's radius to each side. Then a piece whose `opens` is true, with the hero on its far side from
  the camera, isn't drawn within `hole.inner` meters of the straight line from the camera to the hero's middle, and is whole past `hole.outer`, the edge between them as each engine likes.
  It still casts its whole shadow.
- **Colors** are sRGB, as "#rrggbb", lit in linear light. `ambient` is even, its color times its `intensity`, as M1's. The tone mapping is
  M1's, at `exposure`. There isn't a sun.
- **Bloom**, where the level has it, is on a color's brightest channel `B`, linear, after the exposure and before the tone mapping, 1 being white:
  what glows is `c * max(B - bloom.threshold, 0) / B`, and 0 where `B` is 0. It is spread as each engine likes, by
  `bloom.radius`: 0 is a thin rim and 1 a wide haze, a share of the view and not of its pixels. After the tone mapping, whose picture is at most 1 a
  channel, it is added to each linear channel as `c + (1 - c) * g / (1 + g)`, where `g = glow * strength`.
- **The grading** is the same at every level, and is of the finished picture, in linear light, its glow with it, in this order. `c` is multiplied by
  `grading.filter`. Then the contrast is on the brightness `Y = 0.2126 r + 0.7152 g + 0.0722 b`, about a middle gray of 0.18:
  `Y2 = 0.18 * (Y / 0.18)^contrast`, and `c` is multiplied by `Y2 / Y`. Then the saturation: `c = Y2 + (c - Y2) * saturation`. Then `c` is cut to
  0 to 1, not before, and encoded as sRGB. At 1, 1 and white it changes nothing.
- **A light** is a point light at `at`, its `intensity` in candelas, with the falloff
  `(1 - (d / range)^4)^2 / d^2`, clamped to 0 past the `range`: glTF's KHR_lights_punctual, its window squared. Within 0.1 m of the
  light, each engine may limit it in its own way. A `kind` says what it is from, which a level's `highlights` goes by.
- **A flame's intensity** at `t` seconds is `intensity * (1 - depth / 2 * (1 + sin(2 pi s) * sin(2 pi (1.7 s + phase))))`, where `s = t * rate + phase`.
- **A spell light** goes around `at` at its height: at `t` it is at `(x + radius * cos a, z + radius * sin a)`, where
  `a = 2 pi (t / seconds + phase)` of its `path`. A negative `seconds` goes the other way.
- **The seconds** `t` are the fight's ticks, over 60, from its first, and the part of a tick a frame is drawn at.
- **The hero's light** is a spot straight down, `offset` from the hero's feet, whose `cone` is its inner and outer angles from its direction, in radians.
  It lights everything but the walls' tops, the nodes named for their piece and `_Top`, which the other lights do light. They still block its light.
- **Shadows** are cast by the hero's light, and at the ultra level by up to 15 more at once, chosen every 0.1 s of the fight. A light's worth is the
  sum, over the hero (counted 3 times) and each living monster within 14 m of the hero along x and along z, of its share of all the hall's lights'
  light there, a meter over the floor: `intensity * (1 - (d / range)^4) / max(d^2, 0.25)`, and 0 past its `range`, its flicker left out. The hero's own light isn't among
  them. 0.001 / (1 + d^2) is added to each, d along the floor from the hero, and then the worth of one that casts already is taken 1.3 times. Those
  worth the most cast, the earlier in the file of two worth the same. A shadow fades in and out over 0.35 s, and one that fades out still counts as
  casting, so a new one waits for its place. The characters, the props and the walls inside the hall cast; the floor,
  the outer walls, the torches' holders and the candles don't.
- **The graphics levels** are low, medium, high and ultra, a set of settings each: the 3D scene's scale, the samples a pixel, which lights cast shadows
  and how many, the most shadows at one point of a surface (libwgf keeps to it by the model), the most lights of the hall that light one place (`hall_lights`: a piece in libwgf, a pixel in Gyre, which has no limit at ultra), how many lights light each item on M5's floor, the strongest there, whether the hall's lights that stay in their place are baked (`hall_bake`), which lights' highlight shows, what each character casts, the shadow maps' size and filter, whether
  there is bloom, how decals are drawn, and the monsters' models. Ultra is everything at its best. High is ultra at the screen's own size, with the three torches m4.json names casting shadows beside the hero's light, and the `soft` shadow filter. Bloom is off at every level until something glows, such as a spell's
  bolt. Lights and shadows have an entry each for the player, the other players (from M7), and
  the rest. The levels are in assets/graphics.json, read as the game starts. A level changes what is drawn alone, never the fight.
- **Baked lights** (`hall_bake`, off or on) are the hall's lights without a `path`, added up once as the hall loads, so that all of them cost about
  what one does. The spells' lights and the hero's stay live. A baked light has no highlight, doesn't flicker on what it lights, and is stopped by
  the walls, so the floor behind a wall is darker than with live lights. It applies only where `lights.others` is plain, and a line says off where it didn't apply. It is off at high and at ultra. An engine without baked lighting lights the hall live at
  every level, and its line's `hall_bake` says off. Two lines are compared as engine against engine only where both say the same.
- **Recommended** is the best level that a run on the machine finds to hold 30 frames a second with a part of each frame to spare (`recommended` in assets/graphics.json: a quarter, so 25 ms between frames), as a game takes more than the run does. It is found for the machine it runs on, whatever kind that is, and saved for it. **Custom** is the
  player's own mix, saved too. A timed run uses a named level, never those two, and its line has the level's name and every setting.
- **The flames** are drawn where `flames` says each piece burns, in the piece's own space, as each engine likes.
- **The blood and the soot** are `decals`: pictures laid on the hall, and not on the characters, lit as what is under them, in boxes `reach` high around the
  floor. A blow that a monster lives through leaves one of `hit.pictures`, its top turned away from the hero, `hit.ahead` meters behind the
  monster; one that dies leaves one of `death.pictures`, which spreads from the part `death.from` of its size to all of it over `death.grow_seconds`. The
  sizes are between the two given, the blood is tinted `color` and is as rough as `roughness`. A stain is whole for `stays_seconds` and gone `fade_seconds` later; at most `most` are
  down at once, the oldest used again. Which picture, size and turn are each engine's to vary, the same in every run. `scorches` lie from the start and stay.
  Where more lie together than an engine can show, the oldest there fades sooner, whole and not cut off.
  By the level, they are lit in full, wet and rough, or simple: the floor's color changed alone.
- **The blood on the zombies** is `decals.bodies`, the same at every level, in the stains' `color` and `roughness`, and never metallic. A blow bloodies a zombie
  on the side the first one came from. How much, of 7, goes evenly with the health it has lost, rounded: from `least` with none lost to `most` as it
  dies. It stays through a change of a part and is gone as the zombie rises. The hero has none. It is placed by the body as it is modeled (its bind pose), in
  meters, its feet at 0 and facing +z, so the bones move it:
  - The side is one of 8, the nearest to the hero's: side s is at s × 45° from +z toward +x, so 0 is the front and 2 is +x.
  - The wound's middle is `height` up and `depth` out toward its side. `off` is a place's offset from it, its y × 0.6 below the middle and × 1.1 above.
  - The noise n, 0 to 1, is `picture` as it is stored, without sRGB decoding, repeating, filtered linearly and without mipmaps. It is read at
    u = (x + 0.8 z) / `spots` + 0.37 k and v = 0.6 (y + 0.3 z) / `spots` + 0.61 k, v = 0 at its top row, where k is the zombie's place in the file, from 0,
    modulo 16. So it repeats every `spots` meters across and every `spots` / 0.6 up.
  - deep = 0.55 - |off| / (`reach` × how much / 7) + 1.1 (n - 0.5). The blood covers smoothstep(0, 0.06, deep) of the surface, its color times
    1 at the edge and down to 0.55 where 1.5 deep is 1.
- **The smoke and the dust** are particles that have the hall's light. Both, in meters and seconds:
  - `smoke` rises from `above` each torch's flame, `rate` a second, and rises already as the scene starts. `dust` is thrown up from the floor by some of
    the monsters, `count` at once, from places up to `around` to each side: as a dead one's body lands, and as one breaks out of the floor.
  - `falls` has, for each of the death's `clips` in turn, the `seconds` into it when the body lands, and how far `ahead` of the monster's place, the way it faces, the dust is; `rises` has the same for
    the rise, in its seconds and not the clip's. The dust is there for the part `chance` of these; which ones is random, but the same in every run that plays itself.
  - A particle lives between the two of `life`, and grows evenly over its life from the first of `size` to the second. It starts at `speed`, up, turned by up to
    `spread` radians, and dust's speed goes down as exp(-`drag` × seconds).
  - Its picture is keep/Smoke.png, 16 of them, 4 across and 4 down from the top left: each particle plays all 16 once over its life. The picture is
    multiplied by `color`, both as sRGB. Its alpha goes from 0 to `alpha` at the part `thickest` of its life, and back to 0, in straight lines.
  - It is lit as one, at its middle: by the whole of the ambient light, and by half of what each light gives a surface that faces it, from every side alike, with the exposure. Where
    the light's brightest channel is over 1, all three are divided by it, so a particle is never brighter than its `color`. No shadow falls on it. It is blended
    over what is behind it.
  - Which way each goes is each engine's to vary, as are `wander`, how far the smoke strays, and how sizes, speeds and turns differ.
- **Before the fight** a cover hides the scene. Each step goes by what has happened, never by time; the cover's fade is the look alone.
  - Loading: the cover has the title and a bar of how much has loaded. It lasts until every file, shader and the navmesh is loaded. If one fails, the cover names it, and the fight doesn't start.
  - Warming up: the scene is drawn behind the cover until every shader the fight uses is compiled, those not yet on screen too, as the sword's trail. An engine that can't tell when draws a fixed number of frames, and says so in its code.
  - Waiting: the cover fades, and "Click to start" is over the hall. The hero and the zombies stand in their idle clips, and the flames, the smoke and the lights go on, but the
    fight's clock and its physics stand still.
  - The fight starts at a click or a key, which isn't a stroke. A run that plays itself, as the timed run does, starts at once, and its clock counts from there.
- **The spray** is the blood that flies from some of the monsters as they die, the part `chance` of them, in place of M2's burst, which M4 doesn't have. Which ones is
  random, but the same in every run that plays itself: `count` drops at once, from places within `around` of
  `height` above its feet.
  - Each starts away from the hero and `rise_degrees` up from the floor, turned by up to `spread` radians, at a speed between the two of `speed`, and falls by `gravity`.
    It lives between the two of `life`, and is gone below the floor before that where it reaches it.
  - Its picture is one of the 4 of keep/Spray.png, 2 across and 2 down, the same all its life, tinted `color` and blended. Its top is the way it moves
    across the screen, and it is `size` meters wide, more or less by up to the part `size_varies`, and as long as that and the way it goes in `stretch_seconds`.
  - It has the hall's light as the smoke and the dust have it.
- **The marker** under the hero is the game's, not the comparison's.
- **A shadow map** is one texture for each casting light, all of the level's size: a spot's view has all of it, and each of a point light's six a
  third of its side, so at 2048 a torch's shadows have 682 texels a face.
- **The measurement** also has `settings`, the level's name and every setting of it, `casting`, the mean number of lights that cast shadows over
  the timed frames, `decals`, the mean number of the fight's stains on the floor, `shadow_mb`, the most the shadow maps in use took, in MiB,
  `lights`, the mean number of lights whose range reaches the camera's view over the timed frames, and the
  GPU's time for each pass where the target can measure it.

**The still test** (`still=1`) is for comparing the engines' times: both draw the same frames, however fast they are. Nothing is simulated, and
all of it is in assets/m4_still.json, which tools/gen_still_test_scene.py writes:

- **The views** are looked from in turn, `settle_frames` and then `timed_frames` from each. A view is the hero's feet and the way it faces, with the
  camera of M1 there at once, without smoothing. No wall hides the hero from any, so none opens.
- **The clock** goes by the frames drawn: frame n of a view, from 0, is at n / 60 s. The clips, the flames' flicker and the spell lights' ways are at
  that time, so every character is still posed each frame. It starts when everything is loaded and warmed up, as the timed run does.
- **The hero** has M4's outfit and light, and plays `hero`'s clip.
- **The zombies** are M4's, in its file's order, with its parts and tints, none changed. Each stands at its `feet`, turned by `yaw_degrees`, and loops
  `clip` from its `seconds`. `blood` is how bloody it is, of 7, and `side` the side of it.
- **The stains** lie whole, beside the hall's scorches, tinted and rough as the fight's.
- **The lights that cast** are chosen once for each view, at its first frame, by their worth as above but not for having cast before, and
  don't fade.
- **Left out:** the smoke, the dust, the spray, the blade's trail, the marker, the health bar and all text. The flames stay, each engine's own.
- **`view=N`** stays at a view, from 0, and at its frame 60, for its picture. The engines' pictures are compared before their times are.
- **The line** is the usual one, its means over every timed frame, with `still` true and `views`, each view's means: `interval_ms`, `frame_ms`,
  `in_view`, `lights`, `casting` and `decals`. The two engines' counts are the same for each view, or the times don't compare. `settings` has
  `lights_a_piece`, the most lights that light one piece of the hall (in Gyre, one pixel), or 0 where every light that reaches a pixel does.

It isn't the milestone's frame rate, as what it leaves out costs both engines in the game. The milestone passes by the usual timed run. The main thread's
time at the full size may contain waiting for the GPU, so the engines' work on the main thread is compared at a scale of 0.25 without
antialiasing (`scale=0.25&msaa=0`).

Passes when, at 1920x1080 with 64 lights in view and 50 monsters: the ultra level, 16 lights casting shadows, holds 60 frames a second on the desk
machine's page, and the medium level, the hero's light casting them, holds 30 on the laptop's.

### M5. Loot and UI

Monsters drop items, each labelled on the ground. The player picks them up into an inventory grid. The screen has health and mana
globes and a skill bar.

An engine needs: labels placed at a 3D place on the screen, an inventory grid with drag and drop,
the globes and the skill bar.

Passes when, at 1920x1080 with at least 200 labels drawn in every timed frame: the ultra level holds 60 frames a second on the desk machine's page, and
the medium level holds 30 on the laptop's. That is the time between frames, `interval_ms`: its mean at most 16.7 and 33.3 ms, and its 95th percentile
at most 20 and 40 ms, so that no more than 1 frame in 20 misses the display's refresh. And when every text's line is at least 13 CSS
pixels high at 1920x1080, 1280x720 and 854x480.

It is M4's hall and fight, with these. Its data is assets/items.json, and no item, thing or model is named in an engine's code. The
numbers of play are there too, for both engines to read: the reach of picking up, how far apart drops land and how far from a wall, how long they fall
and how high they go, where a launch starts, how thick it is, and how far a trail is past the weapon's end.

- **Keys.** The left button and Space use the weapon's attack; 1, 2 and 3 the bar's skills, toward the mouse; the right button the bar's skill used
  last, the first one to begin with. I or Tab opens the inventory, L hides the labels and shows them again, Shift held stands still, and Escape
  puts the inventory away, or else opens the pause menu. A press on what lies there, on a thing or on a label isn't an attack.
- **Models.** `models` is the one place a file is named. An item, a thing's state and gold name a model by its key, so a look is
  swapped in the data alone. The file always exists: where the suite lacks the right model the closest stands in, and `wants` says
  what for. A key or a file that isn't there is an error at the load, never a silent gap. The same model lies on the floor, is held
  or worn, and is the inventory's picture, but what is worn with a head or limbs in it: `alone` is that one's garment by itself, for the floor and the
  picture. `low` is the same model with fewer triangles, which lies on the floor where the graphics level's `detail` is low; the picture is the full one's.
- **Held and worn.** `hold` is the node of the hero's skeleton a model goes under, as it is: grip_r, grip_l or shield_l. `wear` is the part
  of the hero it replaces, skinned to the hero's skeleton; an empty slot has the part `bare` names. The hero's body is in parts for it, and the sword no longer part of the body. A weapon's trail follows
  its own length. A weapon's `kind` names its attack and its idle in `weapon_kinds`: every melee weapon has the sword's swings, and a
  bow takes both hands, so equipping it puts the shield back in the inventory. A shield doesn't go on beside a bow.
- **Armor.** A hit on the hero does its damage times 50 / (50 + the armor of all that is worn).
- **Drops.** A dead monster, an opened chest and a broken vase roll their table in `drops`: `chance` that anything falls, then `rolls`
  picks by weight, `gear` being any item with a slot, its rarity by weight, and an item with a `rarity` of its own only
  when that is rolled: the rarity is rolled first, and then one is picked evenly among the items with a slot that have no `rarity`, or have that one. What falls lands apart on the floor, where the hero can reach.
- **Labels.** Each item on the floor has its name in its rarity's color, always shown. A key hides them. The font is assets/JetBrainsMono.ttf in both
  engines, its line 18 units high in the 1280x720 design size, on a plate 1.4 times that high and once that wider than the text, #100c0a at an opacity of
  190 of 255. Where the window is so small that a text's line would be under 13 CSS pixels, that text is made larger, up to 13, the labels' and
  every other. A CSS pixel is as many of the screen's physical ones as its pixel ratio, 2 or 3 on a phone and 1 on the desk and the laptop.
  - They are arranged so that none covers another near the hero, once, as something comes to lie on the floor or is taken away. From then on each stays
    where it is beside its item, and moves with it as the hero walks, off the screen too. Farther up the screen, where things are closer together, one
    may cover a part of another. How the places are found is each engine's own.
  - They are drawn from the one whose point is farthest from the camera to the nearest, of two as far the lower i first, each one's plate and then its
    text, so a nearer label covers a farther one's text. The one the mouse is over is drawn last, its plate #4a3e34 at 235 of 255 and its text as it was.
- **Picking up.** A click on an item or its label sends the hero to it, and it is picked up in reach. Gold is picked up the same
  way, its label its amount ("37 gold"), and is added to a total, without a cell in the inventory. An item that doesn't fit stays, and the
  player is told. On the way there, a left press that isn't on a monster, an item or a thing
  doesn't do anything, as the view moves from under the mouse. The keys that move the hero, an attack on a monster and a skill call the walk off;
  a key held already at the click does so only once the keys' direction changes to another. Let go, it doesn't.
- **The inventory** is a grid, 12 cells by 5, an item covering its `size`. Items are dragged within it, onto the hero's slots, and
  out onto the floor. A right click in the grid wears an item, or uses up one that `restores`: it adds to health or mana, neither past its most, and isn't used where nothing
  would be added. `mana` on what is worn adds to the most there can be.
- **Things.** What stays in the room and has states, as a chest: `start` is its first, and `on` says which state a `use` (a click, the
  hero walking up to it) or a `hit` leads to. A state may have its own model, a lid's angle, the `seconds` it takes, and `drops`,
  rolled once on entering it. A thing is outlined and labelled only while its state has an `on` that a click can cause. A thing's
  state is its name alone, for M6's save. Locks, doors and levers wait for M6. `places` puts the things in the hall, in place of a prop of
  M4's at the same spot. What drops falls in front of a thing, the way its yaw faces: +z at 0, +x at 90. A `lid` is the node of its model that turns, about
  the place of its `hinge`, on the model's x axis, so that its front, on +z, goes up by `lid_degrees`. `solid` is the box, in meters, that bodies stop at while it is in that state, and shots and blasts don't;
  one without it either is as solid as its prop was, or isn't. The hero's strokes, a shot's hit and a blast are each a `hit`; a line
  shot ends at it, however low it is. The hero walks up to a thing to use it.
- **Outlines.** Whatever the mouse is over is outlined: a monster in red, an item in its rarity's color, a thing in white. The same at
  every graphics level.
- **Skills.** Every attack is a skill, a row in `skills`: the weapon's own is on the left button, the others on the skill bar. A skill has
  what it `needs` (a kind of weapon), its `cost` (mana, or an item), its clip, and at the clip's moment it `strikes` M2's arc or
  `launches` a row of `launches`. `damage_times` multiplies the weapon's damage; a launch with a damage of its own ignores the
  weapon. One that can't be paid for doesn't start. `moment` is when in its clip
    it strikes or launches, `ends` when the hero is free again, and `every` the least time between two, `ends` without it. `bar` is the skill bar's, in its order. M5 has the swing, a heavy swing, a bow's shot, a bolt and a thrown fire potion.
  - **Aim:** `direction` is toward the mouse. `ground` is a spot on the floor, a circle of the landing's radius drawn there; past
    `range`, it is the farthest spot in that direction. The hero stands to attack, as with the swing in place.
  - **Flight** is worked out in the fixed steps, swept, so that nothing is passed through: `line` flies at `speed`, falls by `gravity`
    and ends at the first monster or wall, or after `life`, its model turned so that what is up (+y) in the file goes ahead; an arrow `sticks` in a wall for its seconds. `arc` takes its `seconds`
    to the spot, over `height`.
  - **Landing** damages the one hit, or with a `radius` every monster within it that no wall is in front of. That is seen from above: the monster's middle within the radius
    and its own, and no wall on the level line to it, 0.3 m over the floor or as high as it landed if that is higher. `leaves` puts a row of
    `grounds` there, which damages the monsters on it `every` so often until its `seconds` are over. The hero is never hurt by it.
  - A bolt and burning ground carry a light and are brighter than white, so bloom shows on them where a level has it on.
- **The pause menu** stops the whole game, and has the graphics settings: recommended, low, medium, high, ultra and custom, each setting under "advanced". A
  change shows at once and is kept for the next start, but where an engine needs a start for it, which the menu then says.
- **The timed run** is M4's, with 200 items on the floor and their labels shown. Item i, from 0, is the item whose id is number i modulo their count, in the
  order of the characters' codes, and its rarity likewise. It lies exactly 1.0 sqrt((i + 0.5) / 200) m from x -0.75, z 1.75 in the hall's own coordinates, at
  the angle 2.399963 i radians from +x toward +z, so that every label is on the screen wherever the hero goes (30 units from its edge or more in libwgf, 22 in Gyre).
  The dead drop nothing in it.
  - Its labels aren't arranged: each is right over its item, its lower edge's middle at the point 0.35 m over the floor, so both engines draw the same.
    Other than that they are drawn as in play.
  - The globes, the gold and the skill bar are shown, the inventory is closed, nothing is outlined, the mouse is ignored, the hero uses the weapon's own
    attack alone, and it has no trail. An item on the floor casts no shadow and takes no stains. `item_lights` is the most lights that light one item in
    libwgf, and one pixel in Gyre.
  - The line has `labels`, how many items' labels were whole on the screen as a mean, and `labels_least`, the least in a frame, which is at least 200. A
    thing's label is shown and drawn in the same order, and isn't in these.
- **The second timed run**, `measure=1&bag=1`, is the timed run with the inventory open and an item outlined. It reports what they cost and isn't a bar.
  - The inventory contains the items in the order of their ids' characters' codes, each at the first place it fits, going down a column and then to the
    next; one that doesn't fit is left out. Each is common, or of the rarity it has of its own.
  - The outline is on the item nearest to the hero in that frame, the lower i of two as near, in its rarity's color, 2 of the screen's pixels wide. Its
    label is drawn as the one the mouse is over.
  - The line is the usual one, with `bag` true.

### M6. A level, not a room

Areas joined into a level, loaded while the player walks, and a save that restores the hero, the inventory and the area.

An engine needs: areas loaded in the background, nav tiles joined as they load, and a save's data written and read.

Passes when: walking between areas never costs a frame over budget, and a saved game restores as it was.

### M7. Players together

2 to 4 players fight through the same level, each in their own browser or native client, through an authoritative server. The server
sends snapshots, and each client predicts its own hero and corrects it from them.

An engine needs: a transport (WebSocket or WebTransport on the web), a server that runs the game, replication of the heroes, monsters
and loot, and prediction with correction.

Passes when, with 2 players: each player's input reaches the screen within an agreed latency, corrections stay under an agreed rate,
the bandwidth per client stays under an agreed figure, and a client on a page and a native one play together.

## 4. The content

Both engines load the same files from assets/, glTF for models and levels, each with its licence in assets/CREDITS.md:

- **Characters:** Quaternius's Ultimate Modular Women and Men (CC0), in assets/models/female/ and assets/models/male/: each
  outfit's Body, Feet, Head and Legs on one shared skeleton per pack (the same bones by name), and each pack's clips in its own
  Animations.glb (Idle, Walk, the eight runs, Sword_Slash, `HitRecieve` (the pack's spelling), Death and Roll among them). The
  eight runs are made from the pack's four, and the files from .blend files kept beside them (docs/MODELS.md). The hero and every monster use them, the monsters
  told apart by pack, outfit and tint. Quaternius's Universal Animation Library (CC0) is on another skeleton, so its clips wait until an engine retargets clips between skeletons.
- **Levels:** KayKit Dungeon Remastered (CC0), in assets/dungeon/: walls, floors, stairs, doorways, pillars, torches, candles and
  props, on a 4 unit grid, sharing one texture atlas. A level file places its pieces under one root node scaled 0.75, so the grid is 3
  m, a wall 3 m high, a stair's step 0.375 and a doorway about 2.06 high against the characters' 1.83. Both engines read the scale from
  the level file, and build collision from the same scaled transforms.
- **Materials:** ambientCG's PavingStones150 (floors) and Bricks113A (walls), CC0, in assets/materials/, at 1K: color, normal
  (OpenGL's convention, as glTF's), roughness and ambient occlusion. No milestone draws them now.
- **M4's hall:** Quaternius's Medieval Village and Fantasy Props MegaKits (CC0), and a floor laid out as Kenney's Retro Textures Fantasy (CC0), in
  assets/keep/ (docs/MODELS.md).

## 5. Questions

1. M7's latency, correction rate and bandwidth figures.
2. The measurement format's fields (docs/MEASUREMENTS.md), until both engines print it.
