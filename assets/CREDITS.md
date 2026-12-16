# Credits

Every file in assets/, with its author, source and licence. A file is added here in the same commit as the file itself.

| Files | Author | Source | Licence |
| --- | --- | --- | --- |
| characters/ (each outfit's Body, Feet, Head and Legs, Animations.glb, Sword.glb, Gun.glb) | Quaternius | Ultimate Modular Women, its separate skeletal meshes and animations as glb | CC0 1.0, its License.txt kept as characters/License.txt |
| dungeon/ (203 pieces as .glb, each embedding dungeon_texture.png, also kept beside them) | Kay Lousberg (www.kaylousberg.com) | KayKit Dungeon Remastered 1.0, github.com/KayKit-Game-Assets/KayKit-Dungeon-Remastered-1.0, its Assets/gltf | CC0 1.0, its LICENSE.txt kept as dungeon/LICENSE.txt |
| materials/PavingStones150/ | ambientCG (ambientcg.com) | PavingStones150, 1K JPG: Color, NormalGL, Roughness, AmbientOcclusion | CC0 1.0 |
| materials/Bricks113A/ | ambientCG (ambientcg.com) | Bricks113A, 1K JPG: Color, NormalGL, Roughness, AmbientOcclusion | CC0 1.0 |

characters/Animations.glb is edited. Its looping clips (the Idles, the Runs, and Walk) start at 0, not at 1/30 s, and each ends on
its first pose: Run, Run_Left and Run_Right have a key appended, a copy of their first. So a loop doesn't hold a pose or skip one as
it wraps. tools/loop_clips.py made that edit, and its --check confirms it. Then its Run_Back, Run_Left and Walk start later in
their cycles (22 of 25, 12 of 25, and 24 of 40 keys), so each clip's left foot rises at its start as Run's and Run_Right's does,
and a blend of two runs plays their strides together. tools/align_clips.py made that edit, and its --check confirms it.

Every characters/ file's skeleton is edited too: Foot.L and Foot.R are children of LowerLeg.L and LowerLeg.R, not of Root (the pack is
rigged for IK in Blender), with their rest transforms and Animations.glb's keys of them made relative to the shins, so each foot is
where it was at rest and at every key. A blend of clips keeps the feet on the legs: blended under Root, a foot drifted up to 40 cm
off its shin in an even blend of Run_Back and Run_Right. Skins and meshes aren't changed. tools/reparent_feet.py made the edit, and
its --check confirms it.

Animations.glb has two clips the pack doesn't: Run_Left_Back and Run_Right_Back, backward strafes made of its own channels
(Run_Back's legs and bob, under the opposite strafe's turned hips and upper body). The pack's strafes are forward runs with the
hips turned, so blended with Run_Back their strides cancelled. tools/back_strafes.py made the edit, after the others, and its
--check confirms it.

characters/License.txt is the pack's own, as it came. Its title names the Ultimate Modular Males pack, the file Quaternius ships with
both packs. Its licence, CC0 1.0, is the same.
