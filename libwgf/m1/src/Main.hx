import wgf.*;

/**
	The suite's first milestone on libwgf (docs/SPEC.md, M1): one room, one hero, in Haxe through libwgf's binding.

	The room is Gyre's (gyre/m1), so the two draw the same frames: the suite's level kit (KayKit Dungeon Remastered) placed under an
	actor scaled 0.75, a lower floor, a raised floor along its far wall, every stair type of the kit up to it, and a ramp. Its
	collision is one mesh collider of the models under that actor. libwgf's arcade bodies move the hero, without Jolt. The hero is the suite's character (Ultimate Modular
	Women), five files and a sword merged on one skeleton into one model, on an arcade capsule of step height 0.4.

	The player moves the hero in one of two modes; F2 switches, and `controls=click` starts with clicks in place of WASD:

	- Clicks: the left button moves the hero to the place clicked, held to keep following the cursor. The way there is a path on a navmesh of
	  the level, around its walls and up its stairs and ramp to the raised floor.
	- WASD: W, A, S and D move it relative to the camera, and it faces the cursor's place on the ground, standing or moving: it strafes and runs backwards,
	  on a forward and a backward run with an orientation warp (Warp: the legs turned toward the travel, the spine and head back to
	  the aim), through a blend space of Idle, Walk, and the two runs. `locomotion=blend8` blends the runs in eight directions
	  instead, without the warp. The camera looks from 45 degrees round (CAMERA_YAW), so W runs up the screen along the room's
	  diagonal.

	In both:

	- Shift held keeps the hero standing where it is. With clicks, a click turns it to face the cursor.
	- Backslash switches between running and walking, either way, at 1.36 m/s in place of the run's 4.2. Backward, Walk plays in
	  reverse.
	- The right button or Space attacks toward the cursor, on the upper body from Abdomen while the legs keep running. The slash's
	  hit event is logged with the slash's time.

	Options (`--name=value` natively, `?name=value` in a page): `script=1` replaces the input with the suite's scripted run (the hero
	runs a circle while aiming around it and attacking), as Gyre's does, and `script=2` is a gait test (the hero faces the screen's left, running each of
	eight ways and back, so each blend of two runs plays in turn); `measure=1` scripts the run, warms up 120 frames, times 600
	and prints the suite's measurement line (docs/MEASUREMENTS.md), then quits, and `machine` names the machine in the line (`desk`
	by default); `hero=360run` makes the hero from the 360run testbed's build of the Adventurer (assets/trials/360run/hero_woman.glb,
	placed in a build's assets by hand: her bones renamed as UAL1's, her runs' trunk lean evened, without the sword); `pack=male` makes the hero from Quaternius's Ultimate Modular Men (assets/models/male/), not the Women;
	`zoom` brings the camera closer (`zoom=4` for a close look at the hero); `walk=1` starts walking; `quit_after_frame` quits after that frame; `start_x` starts
	the hero there across the room (each stair's x, W and D held running up it, tests its steps); `goto_x`, `goto_y` and `goto_z` send
	the hero to that place once the navmesh is built, as a click there does.

	The frame rate is shown at the top left, except in a timed run.

	Probes, for an autopilot: m1.ready (1 once the room and the hero are loaded), m1.grounded, m1.speed (across the floor, units a
	second), m1.x, m1.y, m1.z, m1.hits (the attacks' hits so far), m1.path (the corners of the path the hero last set out on), m1.warp (the warp, degrees toward the hero's left) m1.facing (its heading, degrees) and m1.backward (1
	while the backward run plays).
**/
class Main {
	// The kit's pieces are placed in its own units, under an actor of this scale: a 3 m grid, 0.375 m steps.
	static inline final KIT_SCALE = 0.75;
	static inline final RUN_SPEED = 4.2;
	static inline final WALK_SPEED = 1.36;
	static inline final TURN_RATE = 14.0;
	static inline final BLEND_RATE = 10.0;
	static inline final FADE = 0.2;
	// The scripted circle's turn, radians a second: a circle of 4.7 m at run speed.
	static inline final SCRIPT_TURN = 0.9;
	// The camera's yaw, radians anticlockwise from above: 0 looks along -z, and at 45 degrees it looks from the +x, +z side,
	// so the screen's up is the world's -x, -z diagonal. The keys and the gait test follow it.
	static final CAMERA_YAW = Math.PI / 4;
	// The screen's up and right on the ground, in the world.
	static final UP_X = -Math.sin(CAMERA_YAW);
	static final UP_Z = -Math.cos(CAMERA_YAW);
	static final RIGHT_X = Math.cos(CAMERA_YAW);
	static final RIGHT_Z = -Math.sin(CAMERA_YAW);
	static inline final LEVEL_LAYER = 1;
	// The mask's bone: the waist up attacks, the hips and the legs run on.
	static inline final UPPER_BODY = "Abdomen";
	// The slash's moment of striking, a fraction of its clip, as Gyre's, and its event's number.
	static inline final HIT_AT = 0.4;
	static inline final HIT = 1;
	// The hero's capsule, as the navmesh's agent: its radius, its height, the step it climbs, and the slope it walks up, in degrees.
	static inline final RADIUS = 0.35;
	static inline final HEIGHT = 1.8;
	static inline final STEP = 0.4;
	static inline final SLOPE = 45.0;
	static inline final MOST_CORNERS = 32;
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
	static final pieces:Array<Mesh> = [];
	static var hero:Arcade3d;
	static var body:Model;
	static var clips:Mesh;
	static var ready = false;

	static var running:BlendSpace;
	static var slash = -1;
	static final events = [0, 0, 0, 0, 0, 0, 0, 0];

	// The hero's facing (radians about y, 0 along +z), and its move in its own directions, eased.
	static var facing = 0.0;
	// The way the facing turns toward: the cursor while the hero aims, else its travel.
	static var wanted = 0.0;
	// Whether clicks move the hero and it faces the way it runs, in place of the keys moving it and it facing the cursor. F2 switches.
	static var clicks = false;
	// Whether a click with Shift held is still turning the hero, and toward what.
	static var facingClick = false;
	static var clicked = 0.0;
	static var blendX = 0.0;
	static var blendY = 0.0;
	// The level's navmesh, and the path to the place clicked, while the hero runs it: its corners, three floats each, and the
	// corner run toward.
	static var nav:Navmesh;
	static final path:Array<Float> = [for (_ in 0...3 * MOST_CORNERS) 0.0];
	static var corners = 0;
	static var corner = 0;
	static var hasTarget = false;
	static var targetX = 0.0;
	static var targetY = 0.0;
	static var targetZ = 0.0;
	// A place to go to from the options, once the navmesh is built.
	static var going = false;
	// The cursor's place on the ground, while it is over the level.
	static var aimed = false;
	static var aimX = 0.0;
	static var aimY = 0.0;
	static var aimZ = 0.0;
	static var attacking = false;
	static var attackTime = 0.0;
	static var hits = 0;

	static var scripted = false;
	// The camera's zoom: 1 as the suite's run is seen, more to look closer.
	static var zoom = 1.0;
	static var gait = false;
	// The character pack the hero is made from: models/female/ by default, models/male/ with `pack=male`.
	static var male = false;
	static var pack = "models/female";
	// The testbed's hero (`hero=360run`), and the warp, unless `locomotion=blend8`.
	static var testbed = false;
	static var warp:Null<Warp> = null;
	static var warped = true;
	static var runSpeed = 0.0;
	// The runs' own speeds, metres a second, measured by the testbed from the planted foot.
	static inline final FORWARD_SPEED = 4.29;
	static inline final BACKWARD_SPEED = 4.55;
	static inline final WALK_CLIP_SPEED = 1.38;
	// Whether backslash (or `walk=1`) has set the hero to walk, whether it walked at the last move, and whether Walk plays in reverse, for a walk backward.
	static var walks = false;
	static var walking = false;
	static var reversed = false;
	static var scriptSeconds = 0.0;
	static var frames = 0;
	static var lastFrame = -1;
	static var measurement:Null<Measurement> = null;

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
		// glTF files, a light that casts, and the 3D arcade bodies (without Jolt): off until enabled, first in init (wgf_app.h)
		App.enableGltf();
		App.enableShadows();
		App.enableArcade3d();
		Asset.setHost("assets");
		male = App.hasOption("pack") && App.getOption("pack") == "male";
		pack = male ? "models/male" : "models/female";
		testbed = App.hasOption("hero") && App.getOption("hero") == "360run";
		warped = !(App.hasOption("locomotion") && App.getOption("locomotion") == "blend8");
		gait = App.getOptionInt("script", 0) == 2;
		zoom = Math.max(0.25, App.getOptionFloat("zoom", 1));
		walks = App.getOptionInt("walk", 0) == 1;
		clicks = App.hasOption("controls") && App.getOption("controls") == "click";
		scripted = gait || App.getOptionInt("script", 0) == 1 || App.getOptionInt("measure", 0) == 1;
		if (App.getOptionInt("measure", 0) == 1)
			measurement = new Measurement("M1", App.hasOption("machine") ? App.getOption("machine") : "desk");
		// The frame rate, at the top left; not in a timed run, whose times it would add to.
		Debug.setFpsVisible(measurement == null);
		lastFrame = App.getOptionInt("quit_after_frame", -1);
		Render.setClearColor(Color.make(11, 13, 18, 255));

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
		// The camera follows where the hero is drawn, between its last two ticks, so it doesn't step as the ticks and frames
		// fall apart: above and behind, its offset fixed in the world (turned by the camera's yaw), at once.
		final follow:Follow = camera;
		follow.setTarget(hero);
		follow.setMode(FollowMode.FIXED);
		follow.setOffset(-UP_X * 7 / zoom, 10 / zoom, -UP_Z * 7 / zoom);
		follow.setSmoothing(0);
		going = !Math.isNaN(App.getOptionFloat("goto_x", Math.NaN));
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
		block(40, 4, 8, 0x83868e, 0, 2, -10, 0);
		// Every stair type, each top at the raised floor's edge (z -6).
		for (stair in STAIRS)
			piece(stair.name, stair.x, 0, -6, 0);
		// A ramp of 25 degrees, 4 wide, from the lower floor up to the raised floor's edge at x 17.
		final angle = 25 * Math.PI / 180, thickness = 0.4;
		final length = 4 / Math.sin(angle), run = 4 / Math.tan(angle);
		block(4, thickness, length, 0x9397a0, 17, 2 - thickness / 2 * Math.cos(angle),
			-6 + run / 2 - thickness / 2 * Math.sin(angle), angle);

		// The level's collision: a mesh collider of the triangles of every model under it, as they are drawn, scale included, made
		// as they load.
		final solid:Collider = level;
		level.addComponent(Component.COLLIDER);
		solid.setMesh();
		solid.setCollisionLayer(LEVEL_LAYER);
		// The near wall isn't drawn, so the camera sees in: a box collider alone, in meters, outside the scaled actor.
		final near:Collider = Actor.create();
		near.setParent(layer);
		near.setPosition(0, 2 * KIT_SCALE, 14.5 * KIT_SCALE);
		near.addComponent(Component.COLLIDER);
		near.setBox(40 * KIT_SCALE, 4 * KIT_SCALE, 1 * KIT_SCALE);
		near.setCollisionLayer(LEVEL_LAYER);

		// Where the hero may walk: a navmesh for its capsule, built from the same models as they load. The near wall stands beyond
		// the lower floor's edge, which bounds the navmesh already.
		nav = Navmesh.create();
		nav.setAgent(RADIUS, HEIGHT, STEP, SLOPE);
		nav.addActor(level);
	}

	// A piece of the kit, in its units, turned `yaw` about y.
	static function piece(name:String, x:Float, y:Float, z:Float, yaw:Float) {
		final mesh = Mesh.create('dungeon/$name.gltf.glb');
		final model = Model.create(mesh);
		model.setPosition(x, y, z);
		model.setRotation(0, yaw, 0);
		model.setParent(level);
		pieces.push(mesh);
	}

	// A solid box of the level drawn in a color (0xRRGGBB, sRGB), tilted about x.
	static function block(width:Float, height:Float, depth:Float, color:Int, x:Float, y:Float, z:Float, tilt:Float) {
		final mesh = Mesh.createCube(width, height, depth);
		final model = Model.create(mesh);
		Resource.release(mesh);
		final material = Material.create(MaterialShading.PBR);
		material.setColor("base_color", Color.make(color >> 16 & 255, color >> 8 & 255, color & 255, 255));
		material.setFloat("metallic", 0);
		material.setFloat("roughness", 0.9);
		model.setMaterial(-1, material);
		Resource.release(material);
		model.setPosition(x, y, z);
		model.setRotation(tilt, 0, 0);
		model.setParent(level);
	}

	// The hero: an actor for its arcade body (made once the level is loaded), the character under it.
	static function buildHero() {
		hero = Actor.create();
		hero.setName("hero");
		hero.setParent(layer);
		// Scripted, the hero starts at the circle's top, so the circle stays on the lower floor.
		hero.setPosition(App.getOptionFloat("start_x", 0), 1, scripted ? -0.3 : 3);
		// The five files and the sword, merged on the body's skeleton into one mesh: one model, one blend, one attack layer,
		// one event queue. The sword's file places it under Middle1.R, so it follows her hand through every clip.
		if (testbed) {
			// One file: the five parts and the clips, on bones named as UAL1's.
			clips = Mesh.create('trials/360run/hero_woman.glb');
			body = Model.create(clips);
			body.setPosition(0, -0.9, 0);
			body.setParent(hero);
			return;
		}
		final meshes = [for (name in PARTS) Mesh.create('$pack/Adventurer/Adventurer_$name.glb')];
		meshes.push(Mesh.create('$pack/Sword.glb'));
		final merged = Mesh.createMerged(meshes, meshes[0]); // pending until its pieces load, which are held for the run
		body = Model.create(merged);
		clips = Mesh.create('$pack/Animations.glb');
		body.setAnimations(clips); // the clips file's channels move the skeleton's nodes of the same names
		body.setPosition(0, -0.9, 0);
		body.setParent(hero);
		Resource.release(merged);
	}

	// Once everything is loaded: the hero's body made, the clips found.
	static function getReady():Bool {
		if (body.getChildCount() == 0 || body.getAnimationCount() == 0)
			return false;
		for (mesh in pieces)
			if (Resource.getStatus(mesh) == ResourceStatus.PENDING)
				return false;
		// The hero's body, made once the level is loaded, so it doesn't fall before the level's collision is there: a capsule, its
		// place its centre, standing on the level's colliders alone.
		hero.addComponent(Component.ARCADE3D);
		hero.setCapsule(RADIUS, HEIGHT);
		hero.setStepHeight(STEP);
		hero.setGravity(20);
		hero.setSolidMask(LEVEL_LAYER);
		// The moves around the idle, as Gyre's (runs()).
		running = runs();
		body.setAnimationLoop(true);
		body.playBlendSpace(running, 0);
		// The slash's moment of striking, once, on the clips every part plays.
		slash = body.findAnimation(testbed ? "Slash" : "CharacterArmature|Sword_Slash");
		if (warped)
			warp = testbed ? new Warp(body, "thigh_l", "spine_01", [
				{name: "spine_01", share: 0.3},
				{name: "spine_02", share: 0.35},
				{name: "spine_03", share: 0.35}
			], [{name: "neck_01", share: 0.4}, {name: "Head", share: 0.6}]) : new Warp(body, "UpperLeg.L", "Abdomen", [
				{name: "Abdomen", share: 0.3},
				{name: "Torso", share: 0.35},
				{name: "Chest", share: 0.35}
			], [{name: "Neck", share: 0.4}, {name: "Head", share: 0.6}]);
		clips.setAnimationEvent(slash, body.getAnimationDuration(slash) * HIT_AT, HIT);
		Probe.setValue("m1.ready", 1);
		return true;
	}

	// The moves around the idle, a blend space in the hero's own directions (x to its right, y ahead): Idle, Walk at its own speed,
	// and the runs eight ways (Run_Forward to Run_ForwardRight: the pack's Run and Run_Back turned toward each, the hips into the
	// travel and against it on the backward diagonals, the chest half, retimed and leaned).
	// Warped, the runs are the forward one at (0, 1) and the backward one at (0, -1), and the position is (0, the speed), negative
	// while the backward run plays.
	static function runs():BlendSpace {
		final space = BlendSpace.create();
		final prefix = testbed ? "" : "CharacterArmature|";
		space.add(prefix + "Idle", 0, 0);
		space.add(prefix + (testbed ? "Walk_F" : "Walk"), 0, WALK_SPEED / RUN_SPEED);
		final d = Math.sqrt(0.5);
		final names = testbed ? ["Jog_F", "Jog_FL", "Jog_L", "Jog_BL", "Jog_B", "Jog_BR", "Jog_R", "Jog_FR"] : [
			for (way in ["Forward", "ForwardLeft", "Left", "BackwardLeft", "Backward", "BackwardRight", "Right", "ForwardRight"])
				"CharacterArmature|Run_" + way
		];
		final at = [[0.0, 1.0], [-d, d], [-1.0, 0.0], [-d, -d], [0.0, -1.0], [d, -d], [1.0, 0.0], [d, d]];
		for (i in 0...8)
			if (!warped || i == 0 || i == 4)
				space.add(names[i], at[i][0], at[i][1]);
		return space;
	}

	static function frame() {
		if (!ready)
			ready = getReady();
		if (ready)
			update(Loop.getFrameDeltaTime());
		// The warp's turns, on this frame's pose: the spine takes the angle the facing hasn't reached.
		if (ready && warp != null) {
			final started = haxe.Timer.stamp();
			warp.apply(Warp.wrap(wanted - facing));
			if (measurement != null)
				measurement.posed(haxe.Timer.stamp() - started);
		}
		layer.draw();
		frames++;
		if (measurement != null && measurement.record(frames))
			App.quit();
		if (lastFrame > 0 && frames >= lastFrame)
			App.quit();
	}

	static function update(delta:Float) {
		var moveX = 0.0, moveZ = 0.0, attack = false;
		final p = hero.getPosition(at);
		final px = p.x, py = p.y, pz = p.z;
		if (going && Resource.getStatus(nav) != ResourceStatus.PENDING) {
			going = false;
			route(px, py, pz, App.getOptionFloat("goto_x", 0), App.getOptionFloat("goto_y", 0), App.getOptionFloat("goto_z", 0));
		}
		if (gait) {
			// The gait test: the hero faces the screen's left while running each way and back, 1.2 seconds each, so every blend of
			// two runs plays in turn, and stays near its start.
			scriptSeconds += delta;
			final leg = Std.int(scriptSeconds / 1.2) % 16;
			final heading = Std.int(leg / 2) * Math.PI / 4 + (leg % 2) * Math.PI;
			moveX = Math.cos(heading);
			moveZ = Math.sin(heading);
			aimed = true;
			aimX = px - RIGHT_X * 4;
			aimZ = pz - RIGHT_Z * 4;
		} else if (scripted) {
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
			// The keys move relative to the camera: W up the screen, D to its right, on the ground.
			final standing = Keyboard.isDown(KeyboardKey.LEFT_SHIFT) || Keyboard.isDown(KeyboardKey.RIGHT_SHIFT);
			if (Keyboard.isPressed(KeyboardKey.BACKSLASH))
				walks = !walks;
			if (Keyboard.isPressed(KeyboardKey.F2)) {
				clicks = !clicks;
				hasTarget = facingClick = false;
			}
			final right = (Keyboard.isDown(KeyboardKey.D) ? 1 : 0) - (Keyboard.isDown(KeyboardKey.A) ? 1 : 0);
			final up = (Keyboard.isDown(KeyboardKey.W) ? 1 : 0) - (Keyboard.isDown(KeyboardKey.S) ? 1 : 0);
			moveX = right * RIGHT_X + up * UP_X;
			moveZ = right * RIGHT_Z + up * UP_Z;
			findAim();
			if (standing || clicks)
				moveX = moveZ = 0;
			if (standing) {
				// Where it is, a click-run's path dropped; a click turns it.
				hasTarget = false;
				if (clicks && Mouse.isDown(MouseButton.LEFT) && aimed) {
					facingClick = true;
					clicked = Math.atan2(aimX - px, aimZ - pz);
				}
			}
			// Held, the path is found again once the cursor's place moves on.
			if (clicks && !standing && Mouse.isDown(MouseButton.LEFT) && aimed
				&& (Mouse.isPressed(MouseButton.LEFT) || !hasTarget || Math.abs(aimX - targetX) + Math.abs(aimZ - targetZ) > 0.25))
				route(px, py, pz, aimX, aimY, aimZ);
			attack = Mouse.isPressed(MouseButton.RIGHT) || Keyboard.isPressed(KeyboardKey.SPACE);
		}
		final length = Math.sqrt(moveX * moveX + moveZ * moveZ);
		final keyed = length > 0;
		if (keyed) {
			moveX /= length;
			moveZ /= length;
			hasTarget = false;
		} else if (hasTarget) {
			// Toward the path's corner, on to the next once there, at run speed until the end.
			var dx = 0.0, dz = 0.0, distance = 0.0;
			while (hasTarget) {
				dx = path[3 * corner] - px;
				dz = path[3 * corner + 2] - pz;
				distance = Math.sqrt(dx * dx + dz * dz);
				if (distance >= 0.15)
					break;
				corner++;
				if (corner >= corners)
					hasTarget = false;
			}
			if (hasTarget) {
				moveX = dx / distance;
				moveZ = dz / distance;
			}
		}
		// The speed is the way of moving's, whole until the hero stops; the last one is kept as the pose eases to the idle.
		if (moveX != 0 || moveZ != 0)
			walking = walks;
		if (walking) {
			moveX *= WALK_SPEED / RUN_SPEED;
			moveZ *= WALK_SPEED / RUN_SPEED;
		}
		final speed = Math.sqrt(moveX * moveX + moveZ * moveZ);
		final v = hero.getVelocity(velocity);
		hero.setVelocity(moveX * RUN_SPEED, v.y, moveZ * RUN_SPEED);

		// Facing: the cursor while the keys move or an attack plays, else the way the hero moves.
		wanted = facing;
		if ((keyed || (!clicks && !hasTarget) || attacking || attack) && aimed && (aimX - px) * (aimX - px) + (aimZ - pz) * (aimZ - pz) > 0.01)
			wanted = Math.atan2(aimX - px, aimZ - pz);
		else if (speed > 0.05)
			wanted = Math.atan2(moveX, moveZ);
		else if (facingClick)
			wanted = clicked;
		if (speed > 0.05 || Math.abs(Warp.wrap(clicked - facing)) < 0.01)
			facingClick = false;
		var turn = wanted - facing;
		while (turn > Math.PI)
			turn -= 2 * Math.PI;
		while (turn < -Math.PI)
			turn += 2 * Math.PI;
		final most = TURN_RATE * delta;
		facing += turn > most ? most : turn < -most ? -most : turn;
		body.setRotation(0, facing, 0);

		final ease = 1 - Math.exp(-BLEND_RATE * delta);
		if (warp != null) {
			// The run nearer the travel, its stride carried across a switch; the blend position the speed, eased.
			final switched = warp.update(delta, facing, moveX * RUN_SPEED, moveZ * RUN_SPEED);
			final reverse = walking && warp.backward;
			if (reverse != reversed)
				runSpeed = speed; // Walk's side of the space from the backward run's, or back, not through the idle
			if (switched || reverse != reversed) {
				final time = body.getAnimationTime();
				body.playBlendSpace(running, FADE);
				body.setAnimationTime(time);
			}
			runSpeed += (speed - runSpeed) * ease;
			reversed = reverse;
			body.setBlendPosition(0, warp.backward && !reversed ? -runSpeed : runSpeed);
			final rate = walking ? WALK_SPEED / WALK_CLIP_SPEED : RUN_SPEED / (warp.backward ? BACKWARD_SPEED : FORWARD_SPEED);
			body.setAnimationTimeScale(reversed ? -rate : rate);
		} else {
			// The blend position: the move in the hero's own directions, ahead along its facing and right of it, eased.
			final aheadX = Math.sin(facing), aheadZ = Math.cos(facing);
			final targetAhead = moveX * aheadX + moveZ * aheadZ;
			final targetRight = -(moveX * aheadZ - moveZ * aheadX);
			blendX += (targetRight - blendX) * ease;
			blendY += (targetAhead - blendY) * ease;
			body.setBlendPosition(blendX, blendY);
		}

		if (attack && !attacking) {
			attacking = true;
			attackTime = 0;
			body.playLayerAnimation(0, slash, testbed ? "spine_01" : UPPER_BODY, 0.1, false);
		}
		if (attacking) {
			attackTime += delta;
			if (body.getLayerState(0) == PlayState.COMPLETE) {
				attacking = false;
				body.stopLayerAnimation(0, FADE);
			}
		}

		// The clips' events: the slash's hit, at its event's time.
		final count = body.popAnimationEvents(events);
		for (i in 0...count)
			if (events[i] == HIT) {
				hits++;
				Log.message(LogLevel.INFO, 'hit at ${Math.round(attackTime * 100) / 100} s of Sword_Slash');
			}
		Probe.setValue("m1.grounded", hero.isGrounded() ? 1 : 0);
		final moved = hero.getVelocity(velocity);
		Probe.setValue("m1.speed", Math.sqrt(moved.x * moved.x + moved.z * moved.z));
		Probe.setValue("m1.x", px);
		Probe.setValue("m1.y", py);
		Probe.setValue("m1.z", pz);
		Probe.setValue("m1.hits", hits);
		Probe.setValue("m1.path", corners);
		// The warp, degrees toward the hero's left, and 1 while the backward run plays.
		Probe.setValue("m1.warp", warp != null ? warp.warp * 180 / Math.PI : 0);
		Probe.setValue("m1.backward", warp != null && warp.backward ? 1 : 0);
		Probe.setValue("m1.facing", Warp.wrap(facing) * 180 / Math.PI);
	}

	// Sets the hero out for a place, along a path on the navmesh from its feet; straight there while the navmesh is still being
	// built. A place beyond reach ends the path at the nearest place that can be reached.
	static function route(px:Float, py:Float, pz:Float, x:Float, y:Float, z:Float) {
		hasTarget = true;
		targetX = x;
		targetY = y;
		targetZ = z;
		corners = Resource.getStatus(nav) == ResourceStatus.READY ? nav.findPath(px, py - HEIGHT / 2, pz, x, y, z, path) : 0;
		if (corners == 0) {
			path[0] = x;
			path[1] = y;
			path[2] = z;
			corners = 1;
		}
		// The first corner is where the hero stands.
		corner = corners > 1 ? 1 : 0;
	}

	// The cursor's place on the level, where a ray through it meets the level's colliders.
	static function findAim() {
		aimed = false;
		Mouse.getPosition(mouse);
		final o = camera.screenToOrigin(mouse.x, mouse.y, at);
		final ox = o.x, oy = o.y, oz = o.z;
		final d = camera.screenToDirection(mouse.x, mouse.y, along);
		if ((layer : Collider).castRay(ox, oy, oz, d.x, d.y, d.z, 200, LEVEL_LAYER, rayActors, rayHits) == 0)
			return;
		aimed = true;
		aimX = rayHits[0];
		aimY = rayHits[1];
		aimZ = rayHits[2];
	}
}
