# The characters' files

How assets/models/female/ and assets/models/male/ are made from Quaternius's Ultimate Modular Women and Men. Who made what, and
under which licence, is in assets/CREDITS.md.

## The files

Each folder holds the same files, for its pack:

| File | What it is |
| --- | --- |
| `<name>.blend` (`female.blend`, `male.blend`) | The shared armature, CharacterArmature, at the pieces' bind pose. Every other .blend links it. |
| `animations.blend` | The clips, as actions on an override of the linked armature. |
| `<Outfit>/<Outfit>_<Piece>.blend` | Each piece of each outfit (Body, Feet, Head, Legs, and some outfits' extras), its mesh on the linked armature. |
| `Sword.blend`, and `Gun.blend` or `Pistol.blend` | The weapons, each parented to Middle1.R of the linked armature. |
| The same names as `.glb` | What the engines load, written from the .blend files. |
| `License.txt` | The pack's licence, as it came. |

The .blend files are the source. A change is made in them, and the .glb files are written again (the last step below). Every
link between the .blend files is relative, so a folder may move as a whole.

## What differs from the packs

- **The runs.** The packs run four ways, and their side runs are the forward run with the hips turned. Here the hero runs eight
  ways: Run_Forward, Run_ForwardRight, Run_Right, Run_BackwardRight, Run_Backward, Run_BackwardLeft, Run_Left and
  Run_ForwardLeft. Each is made from the pack's Run or Run_Back, its hips turned toward its direction (into the travel ahead and
  to the sides, against it on the backward diagonals), leaned into the travel, and its stride and speed set so every run
  covers 4.2 m/s, the hero's run speed, in a 0.6 s cycle. The pack's Run, Run_Back, Run_Left and Run_Right aren't kept.
- **The women's runs lean the trunk 10 degrees at most**, from 16 to 18 ahead and 26 back, so a run warped to a strafe (its hips
  turned from the chest) doesn't bend the spine sideways. The head and the legs are where they were. The men's aren't edited.
- **Looping clips loop without a hitch.** They start at 0, not at 1/30 s, and each ends on its first pose.
- **Footfalls are aligned.** Run_Back, Run_Left and Walk start later in their cycles, so a blend of two clips plays their
  strides together.
- **The feet are children of the shins**, not of Root, so a blend of clips keeps each foot on its leg.
- **Toes.** Toe.L and Toe.R, children of the feet, are added at the ball of the foot. Every outfit's shoes are weighted to
  them, and in the eight runs the foot rolls off its ball at push-off, the toe bent level with the ground.
- **Leg IK, for animating by hand.** The armature has IK controls (IK_Foot.L, IK_Foot.R) with the pack's pole targets (PT.L,
  PT.R), switched by the armature's `leg_ik` property, off by default. The controls aren't exported, and `leg_ik` is off in
  every export, so the clips play as keyed.
- **The weapons are rigid.** Each is a mesh parented to Middle1.R. The men's pack skins its weapons to that bone; they're made
  rigid, as the women's are.
- **The men's pack is converted from FBX.** Its pieces and clips are imported in Blender and written as .glb alike, so they
  share one skeleton at rest. The FBX importer reads its materials as fully transparent; they're made opaque.

## The steps

Every tool is in tools/. Each answers `--help`. Some run on Python's standard library alone, those that make pictures also
require Pillow and NumPy, and the others run in Blender (`blender -b --factory-startup --python <tool> -- <arguments>`). Each step is run on both packs, `<pack>` the pack's folder of .glb files
as it comes (or as converted, for the men) and `<folder>` its folder in assets/models/.

1. **The men's pack only:** its FBX converted to .glb, and its weapons made rigid.

       blender -b --factory-startup --python tools/convert_fbx_to_glb.py -- <men's FBX folder> <pack>
       blender -b --factory-startup --python tools/unskin_weapon.py -- <pack>/Sword.glb

2. **The clips' fixes:** loops closed, feet moved to the shins (in the clips and every piece), footfalls aligned. Each tool's
   `--check` confirms its edit.

       python3 tools/loop_clips.py <pack>/Animations.glb --clips Idle Run Run_Back Run_Left Run_Right Walk
       python3 tools/reparent_feet.py <pack>/Animations.glb <pack>/*/*.glb <pack>/*.glb
       python3 tools/align_clips.py <pack>/Animations.glb --to Run Run_Back Run_Left Run_Right Walk

3. **The eight runs**, made by tools/steer_clip.py for each. Each pack's stride figures are in the tool.

       python3 tools/gen_run_clips.py <pack>/Animations.glb --pack female

4. **The .blend files**, built from the .glb files: the shared armature first, as the others link it.

       blender -b --factory-startup --python tools/convert_character_glb_to_blend.py -- <pack> <pack>/Animations.glb <folder> armature
       (then animations, parts, and weapons, as the last argument)

5. **The toes:** the bones, each outfit's weights, then the runs' keys.

       blender -b --factory-startup --python tools/build_toes.py -- <folder> rig
       blender -b --factory-startup --python tools/build_toes.py -- <folder> weights <Outfit>
       blender -b --factory-startup --python tools/build_toes.py -- <folder> keys

6. **The trunk's lean**, in the women's runs. `--check` confirms it.

       blender -b --factory-startup --python tools/straighten_trunk.py -- <folder>

7. **The leg IK**, on the shared armature.

       blender -b --factory-startup <folder>/<name>.blend --python tools/add_leg_ik.py

8. **The .glb files**, written from the .blend files into the folder. This step alone is run again after a change to a .blend file.

       blender -b --factory-startup --python tools/convert_character_blend_to_glb.py -- <folder> <folder>

## Checks after an export

- Every piece's skin has the same joints and inverse bind matrices.
- tools/loop_clips.py, tools/reparent_feet.py and tools/align_clips.py, each with `--check`, pass on the new Animations.glb (the
  runs' names in place of the pack's).
- M1 runs with each pack (`pack=male` for the men), and its autopilots pass.

## The Universal characters

assets/models/universal/ holds the characters on Quaternius's Universal skeleton, a folder for each body (female, male): each outfit's
.glb, one mesh with a base character's head, and `Animations.glb`, the clips fitted to that body, without a mesh. One tool builds all of it
from his source packs and 360run's reworked runs, and its header says how:

    blender -b --factory-startup --python tools/build_universal_characters.py -- <packs folder> <360run's hero.glb> assets/models/universal

The two bodies have the same 65 bones by name in different proportions, so a body's clips are for its own outfits. The monsters' outfits are
reduced to about 6,000 triangles and one material, their textures 512 pixels each, side by side in one of 1024, and their skin is
light gray, marked by the base color's alpha (1 on skin, 0 elsewhere; the material is OPAQUE, so nothing else reads it), for each monster's
`tint` in assets/m2.json to color. The hero's keeps its own triangles, its
textures at 1024. The tool also prints how far each swing steps, whose figures are in assets/m2.json.

A body's clips are changed by hand in Blender. Its folder has .blend files laid out as assets/models/female/'s are: `<body>.blend`, the shared
armature alone; an `<Outfit>.blend` for each outfit, its mesh on that armature, linked; and `animations.blend`, the clips as actions on the linked
armature, with one outfit's mesh linked to see the motion on a body (the Ranger's for the female body). One tool writes them, and another
writes `Animations.glb` back from `animations.blend`:

    blender -b --factory-startup --python tools/convert_universal_character_glb_to_blend.py -- assets/models/universal/female
    blender -b --factory-startup --python tools/convert_universal_character_blend_to_glb.py -- assets/models/universal/female --check
    blender -b --factory-startup --python tools/convert_universal_character_blend_to_glb.py -- assets/models/universal/female

The second's `--check` says how the clips in `animations.blend` differ from the folder's `Animations.glb`: nothing, until one is changed. Once a clip
is changed, `animations.blend` is the clips' source: the first and tools/build_universal_characters.py would write over the change. A clip has a key on every
frame, and a looping one's last key is its first pose, so both are changed alike. Both engines read the same `Animations.glb`.

assets/items/, M5's hero in parts, has the same files, written by the same tool: `items.blend`, a .blend for each skinned part
(`Ranger_Body.blend`, `Knight_Head.blend`...), and `animations.blend`, shown on the Ranger's head, body and feet. Its `Animations.glb` is its own,
fitted by tools/build_items.py, so a clip changed for M2 to M4 in assets/models/universal/female/ is changed for M5 here too. A weapon or a garment
for the floor has no skin, and no .blend.

## The dungeon kit

assets/dungeon/ is KayKit's, but for one figure: tools/matte_dungeon.py sets each piece's roughness to 0.9, from 0.45, so that the stone doesn't
shine under the sun. `--check` confirms it. The plain blocks the engines draw have the same roughness.

## The hall's pieces

assets/keep/ holds M4's walls, props and floor, made from the packs as they are downloaded:

    python3 tools/build_keep.py --village <Medieval Village MegaKit> --props <Fantasy Props MegaKit> --floor <Retro Textures Fantasy>

The kits' textures are made 1024 and shared by name. The walls' plaster side is left out, and their hollow tops, ends and backs are closed with their
own stone. The floor's slabs are laid out as Kenney's flagstones, and drawn by the tool: their shades, wear, dirt and thin seams, 2048 for 8 m.
`python3 tools/gen_hero_marker.py` draws the marker under the hero. The hall itself, its lights and its monsters' places are in assets/m4.json, written
by `python3 tools/gen_keep_data.py`, whose `--plan` draws it from above.

## M5's items

What an item looks like is named in assets/items.json alone. Its props are made with the hall's, into assets/keep/, by tools/build_keep.py. The
rest is in assets/items/: the hero in parts (a head, a body and feet of three sets, any of which go together), the hero's clips with the bow's, the
spells' and the throw's added, and the LowPoly Medieval Weapons, each at its size with its grip at the origin:

    blender -b --factory-startup --python tools/build_items.py -- <packs folder> <360run's hero.glb> assets/items

Each part's file has three nodes under the hands' bones, grip_r, grip_l and shield_l, under which a held model is put as it is. They are nodes
alone, not joints of the skin, so the parts have the 65 bones of every Universal character. Not used: the pack's spear, which
needs a thrust, and its plain round shields, small axe, second dagger and second wooden bow.

What is worn has the head or the limbs in it. A hood, a helm and a body's clothes are there without them too, for the floor and the inventory's
picture, which assets/items.json names as `alone`.

What lies on the floor is a few dozen pixels wide, so each item, and each pile of gold, has a light model too, `low` in assets/items.json: about 200
triangles, or up to 900 where so few lose the shape, with the full model's materials and image files. They are in assets/items/low/, made by

    blender -b --factory-startup --python tools/build_floor_items.py -- assets

## The horde's parts

assets/models/horde/ holds M3's zombies in parts, for each detail (low, high) and body (female, male), each on its body's whole skeleton, and
one atlas for them all. They are built from the same packs, in Blender:

    blender -b --factory-startup --python tools/build_horde.py -- <packs folder> <360run's hero.glb> assets/models/horde

Which parts each zombie wears, and M3's room, are in assets/m3.json, written by `python3 tools/gen_horde_data.py`.
