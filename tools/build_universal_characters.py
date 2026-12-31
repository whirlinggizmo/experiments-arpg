"""Builds the characters on Quaternius's Universal skeleton, for assets/models/universal/, from his source packs:

    blender -b --factory-startup --python tools/build_universal_characters.py -- <packs folder> <360run's hero.glb> <out folder>

<packs folder> holds universal-animation-library-source, universal-animation-library-2-source,
modular-character-outfits-fantasy-source, and universal-base-characters-source, as they come. It writes, for each body (female, male):

<body>/<Outfit>.glb    an outfit with a base character's head, one mesh on the body's skeleton, its textures made smaller. A monster's
                       is reduced to about MONSTER triangles, and has one material, its textures side by side in one.
                       Its skin is light gray, and the base color's alpha is 1 on it and 0 elsewhere, so that a tint may color it alone
<body>/Animations.glb  the clips, fitted to the body, on its skeleton, without a mesh

It prints how far each swing's root steps ahead, meters so far at 30 frames a second, at the body's legs' scale, for assets/m2.json.

Every body has the libraries' 65 bones by name, in its own proportions, so a clip is fitted to it: each bone is turned from its rest as the
library's is, once its rest is swung onto the library's (rotation = library's * library's rest^-1 * swing * own rest), and the hips' travel is
scaled by the legs' length. The runs are 360run's, whose gait is reworked. A contributor's tool, run in Blender.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # Blender doesn't add it
import arguments  # noqa: E402

parser = arguments.Parser(__doc__, __file__, blender=True)
parser.add_packs()
parser.parse()

import bpy  # noqa: E402

import universal as u  # noqa: E402

for body, parts in u.BODIES.items():
    grip = None
    for index, (outfit, hero) in enumerate(parts["outfits"]):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.context.scene.render.fps = u.FPS
        own, meshes = u.dress(body, outfit, parts["head"])
        u.rested(own)
        if index == 0:
            grips = u.fit_all(own, u.CLIPS[body] + u.ZOMBIE)
            grip = grips.get("Sword_A")
            travel = u.steps(own)
            source, objects, actions = u.load(u.UAL2)
            print("LEGS", body, round(u.leg(own) / u.leg(source), 4), "of the library's")
            u.drop(objects, actions)
            for a in bpy.data.actions:
                a.name = a.name.replace("fitted ", "")
            u.write(os.path.join(u.OUT, body, "Animations.glb"), [own], export_animations=True, export_animation_mode="ACTIONS",
                  export_force_sampling=True, export_optimize_animation_size=True)
            if u.CLIPS[body]:
                print("STEPS", json.dumps(travel))
            u.rested(own)
            for a in list(bpy.data.actions):
                bpy.data.actions.remove(a)
        if hero:
            u.trim(own, meshes)
            meshes.append(u.arm_with_sword(own, grip))
        else:
            kept = [o for o in meshes if not o.name.startswith("Eyebrows")]
            u.drop([o for o in meshes if o not in kept])
            meshes = kept
            u.reduce(meshes, u.MONSTER)
            u.pale(meshes)
        size = 1024 if hero else 512
        for image in bpy.data.images:
            if max(image.size) > size:
                image.scale(size, size)
        count = u.triangles(meshes)
        mesh = u.join(meshes, f"{body.capitalize()}_{outfit}")
        if not hero:
            u.unite(mesh.data, f"M_{body.capitalize()}_{outfit}", 512)
        print("OUTFIT", body, outfit, count, "triangles,", [m.name for m in mesh.data.materials])
        u.write(os.path.join(u.OUT, body, outfit + ".glb"), [own, mesh], export_animations=False, export_image_format="JPEG" if hero else "AUTO", export_jpeg_quality=90)
