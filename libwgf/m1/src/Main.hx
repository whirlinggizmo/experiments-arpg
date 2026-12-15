import wgf.*;

/**
	The suite's first milestone on libwgf (docs/SPEC.md, M1): one room, one hero, in Haxe through libwgf's binding.

	The room is Gyre's (gyre/m1), so the two draw the same frames: the suite's level kit (KayKit Dungeon Remastered) placed under an
	actor scaled 0.75, a lower floor, a raised floor along its far wall, every stair type of the kit up to it, and a ramp. Its
	collision is one static mesh body, read from the models under that actor. The hero is the suite's character (Ultimate Modular
	Women), five files on one skeleton, with a sword in its hand, on a character body of step height 0.4.

	- The left button moves the hero to the place clicked, held to keep following the cursor.
	- W, A, S and D move it relative to the camera while it faces the cursor's place on the ground: it strafes and runs backwards,
	  through a blend space of Idle, Walk, Run, Run_Back, Run_Left and Run_Right.
	- The right button or Space attacks toward the cursor, on the upper body from Abdomen while the legs keep running. The slash's
	  hit event is logged with the slash's time.

	Options (`--name=value` natively, `?name=value` in a page): `script=1` replaces the input with the suite's scripted run (the hero
	runs a circle while aiming around it and attacking), as Gyre's does; `quit_after_frame` quits after that frame.

	Probes, for an autopilot: m1.ready (1 once the room and the hero are loaded), m1.grounded, m1.speed (across the floor, units a
	second), m1.x, m1.y, m1.z, and m1.hits (the attacks' hits so far).
**/
class Main {
	// The kit's pieces are placed in its own units, under an actor of this scale: a 3 m grid, 0.375 m steps.
	static inline final KIT_SCALE = 0.75;
	static inline final RUN_SPEED = 4.2;
	static inline final TURN_RATE = 14.0;
	static inline final BLEND_RATE = 10.0;
	static inline final FADE = 0.2;
	// The scripted circle's turn, radians a second: a circle of 4.7 m at run speed.
	static inline final SCRIPT_TURN = 0.9;
	static inline final LEVEL_LAYER = 1;
	static inline final HERO_LAYER = 2;
	// The mask's bone: the waist up attacks, the hips and the legs run on.
	static inline final UPPER_BODY = "Abdomen";
	// The slash's moment of striking, a fraction of its clip, as Gyre's, and its event's number.
	static inline final HIT_AT = 0.4;
	static inline final HIT = 1;
	static final PARTS = ["Body", "Feet", "Head", "Legs", "Backpack"];
	static final STAIRS = [
		{name: "stairs", x: -16.5},
		{name: "stairs_narrow", x: -11.0},
		{name: "stairs_walled", x: -5.5},
		{name: "stairs_wide", x: 1.5},
		{name: "stairs_wood", x: 7.65},
		{name: "stairs_wood_decorated", x: 11.95}
	];

	static var layer:Layer3d;
	static var camera:Camera3d;
	static var level:Actor;
	static final pieces:Array<Model> = [];
	static var levelBuilt = false;
	static var hero:Body3d;
	static var body:Actor;
	static final parts:Array<Model> = [];
	static var clips:Mesh;
	static var swordRoot:Model;
	static var ready = false;

	static var running:BlendSpace;
	static var slash = -1;
	static final events = [0, 0, 0, 0, 0, 0, 0, 0];

	// The hero's facing (radians about y, 0 along +z), and its move in its own directions, eased.
	static var facing = 0.0;
	static var blendX = 0.0;
	static var blendY = 0.0;
	// The place clicked, while the hero walks to it.
	static var hasTarget = false;
	static var targetX = 0.0;
	static var targetZ = 0.0;
	// The cursor's place on the ground, while it is over the level.
	static var aimed = false;
	static var aimX = 0.0;
	static var aimZ = 0.0;
	static var attacking = false;
	static var attackTime = 0.0;
	static var hits = 0;

	static var scripted = false;
	static var scriptSeconds = 0.0;
	static var frames = 0;
	static var lastFrame = -1;

	static final mouse = new Vec2(0, 0);
	static final at = new Vec3(0, 0, 0);
	static final along = new Vec3(0, 0, 0);
	static final velocity = new Vec3(0, 0, 0);
	static final rayActors:Array<Actor> = [0];
	static final rayHits:Array<Float> = [for (_ in 0...7) 0.0];

	static function main() {
		Window.setTitle("libwgf: ARPG M1");
		Window.setResizable(true);
		Window.setFlags(WindowFlag.MSAA);
		Presentation.set(PresentationMode.EXPAND, 1280, 720);
		Runtime.run(init, null, frame, null);
	}

	static function init() {
		// glTF files, a light that casts, 3D physics, and the character body: off until enabled, first in init (wgf_app.h)
		App.enableGltf();
		App.enableShadows();
		App.enablePhysics3d();
		App.enableCharacters();
		Asset.setHost("assets");
		scripted = App.getOptionInt("script", 0) == 1;
		lastFrame = App.getOptionInt("quit_after_frame", -1);
		Render.setClearColor(Color.make(11, 13, 18, 255));
		Physics3d.setGravity(0, -20, 0);

		layer = Layer3d.create();
		camera = Camera3d.create();
		camera.setFov(0.87);
		camera.setClip(0.3, 120);
		layer.setCamera(camera);
		layer.setTonemap(Layer3dTonemap.NEUTRAL, 0);
		final sun = Light.create(LightType.DIRECTIONAL);
		sun.setColor(Color.make(255, 244, 228, 255));
		sun.setIntensity(2.4);
		sun.lookAt(0.6, -2, -1, 0, 1, 0);
		sun.setShadowCasting(true);
		sun.setShadowDistance(30);
		sun.setShadowMapSize(2048);
		sun.setParent(layer);
		layer.setAmbient(Color.make(128, 144, 176, 255), 0.5);

		buildRoom();
		buildHero();
		Probe.setValue("m1.ready", 0);
	}

	// The room: in the kit's units, x across from -20 to 20, the lower floor's z from -6 to 14 at y 0, the raised floor's from -14 to
	// -6 at y 4. Each stair's top is at its z 0 and its foot toward +z, so each is placed with its top at the raised floor's edge.
	static function buildRoom() {
		level = Actor.create();
		level.setName("level");
		level.setScale(KIT_SCALE, KIT_SCALE, KIT_SCALE);
		level.setParent(layer);
		var x = -18;
		while (x <= 18) {
			var z = -12;
			while (z <= 12) {
				piece("floor_tile_large", x, z < -6 ? 4 : 0, z, 0);
				z += 4;
			}
			// The far wall, on the raised floor.
			piece("wall", x, 4, -14, 0);
			x += 4;
		}
		// The side walls, turned along z: on the raised floor beside it, on the lower floor beyond.
		for (side in [-20, 20]) {
			var z = -12;
			while (z <= 12) {
				piece("wall", side, z < -6 ? 4 : 0, z, Math.PI / 2);
				z += 4;
			}
		}
		// The raised floor's block, under its tiles.
		block(40, 4, 8, 0x3a3d45, 0, 2, -10, 0);
		// Every stair type, each top at the raised floor's edge (z -6).
		for (stair in STAIRS)
			piece(stair.name, stair.x, 0, -6, 0);
		// A ramp of 25 degrees, 4 wide, from the lower floor up to the raised floor's edge at x 17.
		final angle = 25 * Math.PI / 180, thickness = 0.4;
		final length = 4 / Math.sin(angle), run = 4 / Math.tan(angle);
		block(4, thickness, length, 0x4a4f5a, 17, 2 - thickness / 2 * Math.cos(angle),
			-6 + run / 2 - thickness / 2 * Math.sin(angle), angle);

		// The near wall isn't drawn, so the camera sees in: a body alone, in meters (a box's size isn't scaled with its actor).
		final near:Body3d = Actor.create();
		near.setParent(layer);
		near.setPosition(0, 2 * KIT_SCALE, 14.5 * KIT_SCALE);
		near.addComponent(Component.BODY3D);
		near.setType(Body3dType.STATIC);
		near.setShape(Body3dShape.BOX, 40 * KIT_SCALE, 4 * KIT_SCALE, 1 * KIT_SCALE);
		near.setCollisionLayer(LEVEL_LAYER);
	}

	// A piece of the kit, in its units, turned `yaw` about y.
	static function piece(name:String, x:Float, y:Float, z:Float, yaw:Float) {
		final model = Model.create(Mesh.create('dungeon/$name.gltf.glb'));
		model.setPosition(x, y, z);
		model.setRotation(0, yaw, 0);
		model.setParent(level);
		pieces.push(model);
	}

	// A solid box of the level drawn in a color (0xRRGGBB), tilted about x.
	static function block(width:Float, height:Float, depth:Float, color:Int, x:Float, y:Float, z:Float, tilt:Float) {
		final mesh = Mesh.createCube(width, height, depth);
		final model = Model.create(mesh);
		Resource.release(mesh);
		final material = Material.create(MaterialShading.PBR);
		material.setVec4("base_color", (color >> 16 & 255) / 255, (color >> 8 & 255) / 255, (color & 255) / 255, 1);
		material.setFloat("metallic", 0);
		material.setFloat("roughness", 0.9);
		model.setMaterial(-1, material);
		Resource.release(material);
		model.setPosition(x, y, z);
		model.setRotation(tilt, 0, 0);
		model.setParent(level);
	}

	// The level's collision, once its pieces are loaded: one static body of their triangles, as they are drawn, scale included.
	static function buildLevelBody():Bool {
		for (p in pieces)
			if (p.getChildCount() == 0)
				return false;
		final body:Body3d = level;
		level.addComponent(Component.BODY3D);
		body.setType(Body3dType.STATIC);
		body.setShape(Body3dShape.MESH, 1, 1, 1);
		body.setCollisionLayer(LEVEL_LAYER);
		return true;
	}

	// The hero: a character body of the character's height, the character's five files and a sword under it.
	static function buildHero() {
		hero = Actor.create();
		hero.setName("hero");
		hero.setParent(layer);
		// Scripted, the hero starts at the circle's top, so the circle stays on the lower floor.
		hero.setPosition(0, 1, scripted ? -0.3 : 3);
		body = Actor.create();
		body.setPosition(0, -0.9, 0);
		body.setParent(hero);
		clips = Mesh.create("characters/Animations.glb");
		for (name in PARTS) {
			final part = Model.create(Mesh.create('characters/Adventurer/Adventurer_$name.glb'));
			part.setAnimations(clips); // the clips file's channels move this file's nodes of the same names
			part.setParent(body);
			parts.push(part);
		}
		swordRoot = Model.create(Mesh.create("characters/Sword.glb"));
	}

	// Once everything is loaded: the level's body made, the sword in the hand, the clips found.
	static function getReady():Bool {
		if (!levelBuilt)
			levelBuilt = buildLevelBody();
		if (!levelBuilt || swordRoot.getChildCount() == 0 || parts[0].getAnimationCount() == 0)
			return false;
		for (p in parts)
			if (p.getChildCount() == 0)
				return false;
		// The sword's file holds the skeleton with the sword under Middle1.R, in the bind pose's hand: its node is moved to the
		// hero's own Middle1.R, so it keeps that place in her hand through every clip.
		final hand = parts[0].findNode("Middle1.R"), sword = swordRoot.findNode("Sword");
		if (!hand.isNone() && !sword.isNone())
			sword.setParent(hand);
		// The hero's body, made with the level's, so it doesn't fall before the level's collision is there.
		hero.addComponent(Component.BODY3D);
		hero.setType(Body3dType.CHARACTER);
		hero.setShape(Body3dShape.CAPSULE, 0.35, 1.8, 0);
		hero.setStepHeight(0.4);
		// The hero apart from the level's layer, so the cursor's ray meets the level alone.
		hero.setCollisionLayer(HERO_LAYER);
		// The moves around the idle, in the hero's own directions (x to its right, y ahead), a walk toward a stop, as Gyre's.
		running = BlendSpace.create();
		running.add("CharacterArmature|Idle", 0, 0);
		running.add("CharacterArmature|Walk", 0, 0.45);
		running.add("CharacterArmature|Run", 0, 1);
		running.add("CharacterArmature|Run_Back", 0, -1);
		running.add("CharacterArmature|Run_Left", -1, 0);
		running.add("CharacterArmature|Run_Right", 1, 0);
		for (p in parts) {
			p.setAnimationLoop(true);
			p.playBlendSpace(running, 0);
		}
		// The slash's moment of striking, once, on the clips every part plays.
		slash = parts[0].findAnimation("CharacterArmature|Sword_Slash");
		clips.setAnimationEvent(slash, parts[0].getAnimationDuration(slash) * HIT_AT, HIT);
		Probe.setValue("m1.ready", 1);
		return true;
	}

	static function frame() {
		if (!ready)
			ready = getReady();
		if (ready)
			update(Loop.getFrameDeltaTime());
		final p = hero.getPosition(at);
		camera.setPosition(p.x, p.y + 10, p.z + 7);
		camera.lookAt(p.x, p.y, p.z, 0, 1, 0);
		layer.draw();
		frames++;
		if (lastFrame > 0 && frames >= lastFrame)
			App.quit();
	}

	static function update(delta:Float) {
		var moveX = 0.0, moveZ = 0.0, attack = false;
		final p = hero.getPosition(at);
		final px = p.x, py = p.y, pz = p.z;
		if (scripted) {
			// The suite's scripted run, as Gyre's: a circle at run speed on the lower floor, the aim circling the hero faster, a
			// slash every 1.2 seconds.
			scriptSeconds += delta;
			final heading = scriptSeconds * SCRIPT_TURN;
			moveX = Math.cos(heading);
			moveZ = Math.sin(heading);
			final around = scriptSeconds * 1.7;
			aimed = true;
			aimX = px + Math.cos(around) * 4;
			aimZ = pz + Math.sin(around) * 4;
			attack = Std.int(scriptSeconds / 1.2) != Std.int((scriptSeconds - delta) / 1.2);
		} else {
			// The keys move relative to the camera, which looks along -z from above: they are the world's directions.
			moveX = (Keyboard.isDown(KeyboardKey.D) ? 1 : 0) - (Keyboard.isDown(KeyboardKey.A) ? 1 : 0);
			moveZ = (Keyboard.isDown(KeyboardKey.S) ? 1 : 0) - (Keyboard.isDown(KeyboardKey.W) ? 1 : 0);
			findAim();
			if (Mouse.isDown(MouseButton.LEFT) && aimed) {
				hasTarget = true;
				targetX = aimX;
				targetZ = aimZ;
			}
			attack = Mouse.isPressed(MouseButton.RIGHT) || Keyboard.isPressed(KeyboardKey.SPACE);
		}
		final length = Math.sqrt(moveX * moveX + moveZ * moveZ);
		final keyed = length > 0;
		if (keyed) {
			moveX /= length;
			moveZ /= length;
			hasTarget = false;
		} else if (hasTarget) {
			final dx = targetX - px, dz = targetZ - pz;
			final distance = Math.sqrt(dx * dx + dz * dz);
			if (distance < 0.15)
				hasTarget = false;
			else {
				// Slowing over the last metre, toward the walk.
				final scale = distance < 1 ? distance : 1;
				moveX = dx / distance * scale;
				moveZ = dz / distance * scale;
			}
		}
		final speed = Math.sqrt(moveX * moveX + moveZ * moveZ);
		final v = hero.getVelocity(velocity);
		hero.setVelocity(moveX * RUN_SPEED, v.y, moveZ * RUN_SPEED);

		// Facing: the cursor while the keys move or an attack plays, else the way the hero moves.
		var wanted = facing;
		if ((keyed || attacking || attack) && aimed && (aimX - px) * (aimX - px) + (aimZ - pz) * (aimZ - pz) > 0.01)
			wanted = Math.atan2(aimX - px, aimZ - pz);
		else if (speed > 0.05)
			wanted = Math.atan2(moveX, moveZ);
		var turn = wanted - facing;
		while (turn > Math.PI)
			turn -= 2 * Math.PI;
		while (turn < -Math.PI)
			turn += 2 * Math.PI;
		final most = TURN_RATE * delta;
		facing += turn > most ? most : turn < -most ? -most : turn;
		body.setRotation(0, facing, 0);

		// The blend position: the move in the hero's own directions, ahead along its facing and right of it, eased.
		final aheadX = Math.sin(facing), aheadZ = Math.cos(facing);
		final targetAhead = moveX * aheadX + moveZ * aheadZ;
		final targetRight = -(moveX * aheadZ - moveZ * aheadX);
		final ease = 1 - Math.exp(-BLEND_RATE * delta);
		blendX += (targetRight - blendX) * ease;
		blendY += (targetAhead - blendY) * ease;
		for (part in parts)
			part.setBlendPosition(blendX, blendY);

		if (attack && !attacking) {
			attacking = true;
			attackTime = 0;
			for (part in parts)
				part.playLayerAnimation(0, slash, UPPER_BODY, 0.1, false);
		}
		if (attacking) {
			attackTime += delta;
			if (parts[0].getLayerState(0) == PlayState.COMPLETE) {
				attacking = false;
				for (part in parts)
					part.stopLayerAnimation(0, FADE);
			}
		}

		// The clips' events: the slash's hit, at its event's time (the body's events alone: every part passes the same).
		final count = parts[0].popAnimationEvents(events);
		for (i in 0...count)
			if (events[i] == HIT) {
				hits++;
				Log.message(LogLevel.INFO, 'hit at ${Math.round(attackTime * 100) / 100} s of Sword_Slash');
			}
		for (i in 1...parts.length)
			parts[i].popAnimationEvents(events); // emptied, so a part's queue doesn't fill
		Probe.setValue("m1.grounded", hero.isGrounded() ? 1 : 0);
		final moved = hero.getVelocity(velocity);
		Probe.setValue("m1.speed", Math.sqrt(moved.x * moved.x + moved.z * moved.z));
		Probe.setValue("m1.x", px);
		Probe.setValue("m1.y", py);
		Probe.setValue("m1.z", pz);
		Probe.setValue("m1.hits", hits);
	}

	// The cursor's place on the level, where a ray through it meets the level's bodies.
	static function findAim() {
		aimed = false;
		Mouse.getPosition(mouse);
		final o = camera.screenToOrigin(mouse.x, mouse.y, at);
		final ox = o.x, oy = o.y, oz = o.z;
		final d = camera.screenToDirection(mouse.x, mouse.y, along);
		if (Physics3d.castRay(ox, oy, oz, d.x, d.y, d.z, 200, LEVEL_LAYER, rayActors, rayHits) == 0)
			return;
		aimed = true;
		aimX = rayHits[0];
		aimZ = rayHits[2];
	}
}
