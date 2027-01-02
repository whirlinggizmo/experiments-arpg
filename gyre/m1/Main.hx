import helix.geometry.MeshData;
import helix.geometry.Ray3d;
import helix.gyre.Application;
import helix.gyre.AnimationLayer3d;
import helix.gyre.BlendSpace;
import helix.gyre.Body3d;
import helix.gyre.BoxShape;
import helix.gyre.CapsuleShape3d;
import helix.gyre.Collider3d;
import helix.gyre.ColliderHit3d;
import helix.gyre.DirectionalLight3d;
import helix.gyre.HemisphereLight;
import helix.gyre.SceneLayer3d;
import helix.gyre.Model3d;
import helix.gyre.NavigationMesh3d;
import helix.gyre.Node3d;
import helix.gyre.Resources;
import helix.gyre.Scene;
import helix.platform.Key;
import helix.platform.MouseButton;
import helix.math.Vector3;
import helix.recast.NavigationPath3d;

/** The suite's first milestone in Gyre (docs/SPEC.md, M1): one room, one hero.

	The room is the suite's level kit (KayKit Dungeon Remastered) placed under a node scaled 0.75: a lower floor, a raised floor along
	its far wall, every stair type of the kit up to it, and a ramp. The hero is the suite's character (Ultimate Modular Women), five
	files bound to one skeleton, with a sword. The camera follows from above, 10 m up and 7 m back, turned 45 degrees about the vertical
	so it looks from the +x, +z side along the room's diagonal.

	The player moves it in one of two modes, which F2 switches between:

	- With the keys, the first: W, A, S and D move it relative to the camera (W up the screen, D to its right), and it faces the cursor's
	  place on the ground, standing or moving. It strafes and runs backwards with a run ahead and one behind, its legs turned toward the
	  travel and its spine and head back toward the cursor (`Warp`). The left button doesn't do anything.
	- With clicks: the left button moves it to the place clicked, around the walls and up the stairs (`NavigationMesh3d`), held to keep
	  following the cursor. A place it can't reach leads it to the nearest it can. It faces the way it runs, and the keys don't move it.

	In both:

	- Shift held keeps the hero standing where it is. With clicks, a click then turns it to face the cursor.
	- Backslash switches between running and walking, either way.
	- The right button or Space attacks toward the cursor, on the upper body from Abdomen while the legs keep running. The slash's
	  "hit" event is printed with the slash's time.

	Options (`--name=value` natively, `?name=value` in a page): `controls=click` starts in the clicks' mode; `quit_after_frame` quits after that frame; `script=1` replaces the
	input with the suite's scripted run (the hero runs a circle while aiming around it and attacking); `measure=1` scripts the run,
	warms up 120 frames, times 600 and prints the suite's measurement line (docs/MEASUREMENTS.md), then quits. `machine` names the
	machine in the line (`desk` by default). */
class Main {
	static function main():Void {
		var application = new Application({title: "Gyre: ARPG M1", designWidth: 1280, designHeight: 720});
		application.graphicsSettings.msaaSampleCount = 4;
		application.run(new RoomScene());
	}
}

/** The room, the hero and the input. */
class RoomScene extends Scene {
	// The kit's pieces are placed in its own units, under a node of this scale: a 3 m grid, 0.375 m steps.
	static inline final KIT_SCALE = .75;
	// The hero's capsule, and the step it climbs.
	static inline final RADIUS = .35;
	static inline final HEIGHT = 1.8;
	static inline final STEP_HEIGHT = .4;
	static inline final RUN_SPEED = 4.2;
	// Walk's own speed.
	static inline final WALK_SPEED = 1.36;
	// The clips' own speeds over the ground, from the planted foot, in metres a second.
	static inline final FORWARD_STRIDE = 4.29;
	static inline final BACKWARD_STRIDE = 4.55;
	static inline final WALK_STRIDE = 1.38;
	static inline final TURN_RATE = 14.;
	static inline final BLEND_RATE = 10.;
	// The camera's turn about the vertical: it looks from the +x, +z side along the room's diagonal.
	static final CAMERA_YAW = Math.PI / 4;
	// The scripted circle's turn, radians a second: a circle of 4.7 m at run speed.
	static inline final SCRIPT_TURN = .9;
	static inline final LEVEL_GROUP = 1;
	static inline final HERO_GROUP = 2;

	final world = new SceneLayer3d();
	var resources:Resources;
	var level:Node3d;
	var hero:Body3d;
	var body:Model3d;
	var arms:AnimationLayer3d;
	final running = new BlendSpace();

	var warp:Warp;
	var walkSeconds = 0.;

	// The hero's facing (radians about y, 0 along +z), and its speed against its run's, eased toward the target, for the blend space.
	var facing = 0.;
	var blended = 0.;
	// Where the hero may walk, and its path to the place clicked while it runs to it: the corner it runs to, and that corner's place.
	var navigation:NavigationMesh3d;
	final path = new NavigationPath3d();
	var hasTarget = false;
	var corner = 0;
	final target = new Vector3();
	// The place the path was found for: found again once the cursor's place, held, is this far from it.
	static inline final FOLLOW_DISTANCE = .25;
	final clicked = new Vector3();
	// The cursor's place on the ground, while it is over the level.
	var aimed = false;
	final aim = new Vector3();
	var attacking = false;
	// Whether the hero walks rather than runs, and whether it was kept standing in the last frame.
	var walks = false;
	var stood = false;
	// Whether clicks move the hero, or the keys, while it faces the cursor.
	var clicking = false;
	// The facing a click turns the hero to while it is kept standing, until it faces there or moves.
	var turning = false;
	var turnTo = 0.;

	final ray = new Ray3d();
	final hit = new ColliderHit3d();
	var scripted = false;
	var scriptSeconds = 0.;
	var frames = 0;
	var measurement:Null<Measurement>;

	/** Creates the scene, its background the dungeon's dark. */
	public function new() {
		super();
		background = 0xff0b0d12;
	}

	override public function preload(resources:Resources):Void {
		for (part in ["Body", "Feet", "Head", "Legs", "Backpack"])
			resources.loadModelData('assets/models/female/Adventurer/Adventurer_$part.glb');
		resources.loadModelData("assets/models/female/Sword.glb");
		resources.loadAnimationData("assets/models/female/Animations.glb");
		for (piece in [
			"floor_tile_large.gltf",
			"wall.gltf",
			"stairs.gltf",
			"stairs_narrow.gltf",
			"stairs_walled.gltf",
			"stairs_wide.gltf",
			"stairs_wood.gltf",
			"stairs_wood_decorated.gltf"
		])
			resources.loadModelData('assets/dungeon/$piece.glb');
	}

	override public function enter():Void {
		resources = application.resources;
		var actions = application.actions;
		actions.bind("left", Keyboard(Key.A));
		actions.bind("right", Keyboard(Key.D));
		actions.bind("forward", Keyboard(Key.W));
		actions.bind("back", Keyboard(Key.S));
		actions.bind("stand", Keyboard(Key.Shift));
		actions.bind("walk", Keyboard(Key.Backslash));
		actions.bind("controls", Keyboard(Key.F2));
		actions.bind("move", Mouse(MouseButton.Left));
		actions.bind("attack", Mouse(MouseButton.Right), Keyboard(Key.Space));
		var config = application.config;
		scripted = config.getInt("script", 0) == 1 || config.getInt("measure", 0) == 1;
		clicking = !scripted && config.getString("controls", "keys") == "click";
		if (config.getInt("measure", 0) == 1)
			measurement = new Measurement(application, "M1", config.getString("machine", "desk"));

		addSceneLayer(world);
		buildRoom();
		// For a body as the hero's (buildHero).
		navigation = new NavigationMesh3d(level, {radius: RADIUS, height: HEIGHT, stepHeight: STEP_HEIGHT});
		buildHero();

		var sun = world.root.add(new DirectionalLight3d());
		sun.transform.lookAt(.6, -2, -1);
		sun.color = 0xfffff4e4;
		sun.intensity = .764;
		sun.castsShadows = true;
		sun.shadowDistance = 30;
		// The same from every side.
		var ambient = world.root.add(new HemisphereLight());
		ambient.skyColor = ambient.groundColor = 0xff8090b0;
		ambient.intensity = .5;
		world.camera.fieldOfView = .87;
		// 10 m up and 7 m back from the hero's middle, turned by CAMERA_YAW, without smoothing.
		world.camera.followSmoothing = 0;
		world.camera.follow(hero, 7 * Math.sin(CAMERA_YAW), 10, 7 * Math.cos(CAMERA_YAW));
	}

	// The room: in the kit's units, x across from -20 to 20, the lower floor's z from -6 to 14 at y 0, the raised floor's from -14 to
	// -6 at y 4. Each stair's top is at its z 0 and its foot toward +z, so each is placed with its top at the raised floor's edge.
	function buildRoom():Void {
		level = world.root.add(new Node3d());
		level.transform.scale.set(KIT_SCALE, KIT_SCALE, KIT_SCALE);
		var x = -18;
		while (x <= 18) {
			var z = -12;
			while (z <= 12) {
				piece("floor_tile_large.gltf", x, z < -6 ? 4 : 0, z, 0);
				z += 4;
			}
			// The far wall, on the raised floor.
			piece("wall.gltf", x, 4, -14, 0);
			x += 4;
		}
		// The side walls, rotated along z: on the raised floor beside it, on the lower floor beyond.
		for (side in [-20, 20]) {
			var z = -12;
			while (z <= 12) {
				piece("wall.gltf", side, z < -6 ? 4 : 0, z, Math.PI / 2);
				z += 4;
			}
		}
		// The raised floor's block, under its tiles.
		block(40, 4, 8, 0xff83868e, 0, 2, -10, 0);
		// The near wall isn't drawn, so the camera sees in: a solid alone.
		levelCollider(new BoxShape(40, 4, 1), 0, 2, 14.5, 0);
		// Every stair type, each top at the raised floor's edge (z -6).
		for (stair in [
			{name: "stairs.gltf", x: -16.5},
			{name: "stairs_narrow.gltf", x: -11},
			{name: "stairs_walled.gltf", x: -5.5},
			{name: "stairs_wide.gltf", x: 1.5},
			{name: "stairs_wood.gltf", x: 7.65},
			{name: "stairs_wood_decorated.gltf", x: 11.95}
		])
			piece(stair.name, stair.x, 0, -6, 0);
		// A ramp of 25 degrees, 4 wide, from the lower floor up to the raised floor's edge at x 17.
		var angle = 25 * Math.PI / 180, thickness = .4;
		var length = 4 / Math.sin(angle);
		var run = 4 / Math.tan(angle);
		block(4, thickness, length, 0xff9397a0, 17, 2
			- thickness / 2 * Math.cos(angle), -6
			+ run / 2
			- thickness / 2 * Math.sin(angle), angle);
	}

	// A piece of the kit, its colliders its mesh's triangles.
	function piece(name:String, x:Float, y:Float, z:Float, yaw:Float):Model3d {
		var model = level.add(new Model3d(resources.loadModelData('assets/dungeon/$name.glb')));
		model.transform.position.set(x, y, z);
		model.transform.rotation.set(0, Math.sin(yaw / 2), 0, Math.cos(yaw / 2));
		model.createMeshColliders();
		return model;
	}

	// A solid box of the level drawn in a color, tilted about x.
	function block(width:Float, height:Float, depth:Float, color:Int, x:Float, y:Float, z:Float, tilt:Float):Void {
		var collider = levelCollider(new BoxShape(width, height, depth), x, y, z, tilt);
		var material = resources.createMaterial3d();
		material.resource.color = color;
		// As the kit's stone.
		material.resource.roughness = .9;
		collider.add(Model3d.fromMesh(resources.createMeshData(MeshData.fromBox(width, height, depth)), material));
	}

	function levelCollider(shape:BoxShape, x:Float, y:Float, z:Float, tilt:Float):Collider3d {
		var collider = level.add(new Collider3d(shape));
		collider.transform.position.set(x, y, z);
		collider.transform.rotation.set(Math.sin(tilt / 2), 0, 0, Math.cos(tilt / 2));
		return collider;
	}

	// The hero: a capsule body of the character's height, the character's five files and a sword merged into one model under it.
	function buildHero():Void {
		hero = world.root.add(new Body3d(new CapsuleShape3d(RADIUS, HEIGHT)));
		// Scripted, the hero starts at the circle's top, so the circle stays on the lower floor.
		hero.transform.position.set(0, 1, scripted ? -.3 : 3);
		hero.gravity = 20;
		hero.stepHeight = STEP_HEIGHT;
		// The hero apart from the level's group, so the cursor's ray meets the level alone.
		hero.group = HERO_GROUP;
		// Merged on the first's skeleton: their materials differ only in color, so they are one draw.
		var pieces = [
			for (file in [
				"Adventurer/Adventurer_Body",
				"Adventurer/Adventurer_Feet",
				"Adventurer/Adventurer_Head",
				"Adventurer/Adventurer_Legs",
				"Adventurer/Adventurer_Backpack",
				"Sword"
			])
				new Model3d(resources.loadModelData('assets/models/female/$file.glb'))
		];
		body = hero.add(Model3d.fromModels(pieces, pieces[0]));
		for (piece in pieces)
			piece.dispose();
		body.transform.position.y = -.9;
		body.animations.addAnimations(resources.loadAnimationData("assets/models/female/Animations.glb"));

		// The moves around the idle by speed, the run ahead at 1, the run behind at -1 and Walk either way at its own speed
		// against theirs, played in reverse behind.
		running.add("Idle", 0, 0);
		running.add("Walk", 0, WALK_SPEED / RUN_SPEED);
		running.add("Walk", 0, -WALK_SPEED / RUN_SPEED);
		running.add("Run_Forward", 0, 1);
		running.add("Run_Backward", 0, -1);
		body.animator.base.playBlendSpace(running);
		warp = new Warp(body.animator, "Body", ["Abdomen", "Torso", "Chest"], "Neck", "Head");

		// The slash's moment of striking, once, on the data every model shares.
		var data = resources.loadAnimationData("assets/models/female/Animations.glb").resource;
		walkSeconds = data.findAnimation("Walk").duration;
		var slash = data.findAnimation("Sword_Slash");
		slash.removeEvents("hit");
		slash.addEvent(slash.duration * .4, "hit");

		arms = body.animator.createAnimationLayer("Abdomen");
		arms.onEvent = (event, animation) -> if (event == "hit") trace('hit at ${Math.round(arms.time * 100) / 100} s of $animation');
		arms.onComplete = name -> {
			attacking = false;
			arms.stop(.2);
		};
	}

	override public function update(delta:Float):Void {
		var moveX = 0., moveZ = 0., attack = false;
		if (scripted) {
			// The suite's scripted run: a circle at run speed on the lower floor, the aim circling the hero faster, a slash every
			// 1.2 seconds.
			scriptSeconds += delta;
			var heading = scriptSeconds * SCRIPT_TURN;
			moveX = Math.cos(heading);
			moveZ = Math.sin(heading);
			var p = hero.transform.position, around = scriptSeconds * 1.7;
			aimed = true;
			aim.x = p.x + Math.cos(around) * 4;
			aim.z = p.z + Math.sin(around) * 4;
			attack = Std.int(scriptSeconds / 1.2) != Std.int((scriptSeconds - delta) / 1.2);
		} else {
			var actions = application.actions;
			if (actions.isPressed("controls")) {
				// It stands as the mode changes.
				clicking = !clicking;
				hasTarget = turning = false;
			}
			// The keys move relative to the camera: up the screen along the ground is (-sin, -cos) of its yaw, its right (cos, -sin).
			var right = clicking ? 0. : actions.getAxis("left", "right"),
				up = clicking ? 0. : actions.getAxis("back", "forward");
			moveX = right * Math.cos(CAMERA_YAW) - up * Math.sin(CAMERA_YAW);
			moveZ = -right * Math.sin(CAMERA_YAW) - up * Math.cos(CAMERA_YAW);
			findAim();
			var pointer = application.pointer;
			var clicks = clicking && aimed && !pointer.overUi && actions.isDown("move");
			if (actions.isPressed("walk"))
				walks = !walks;
			var stands = actions.isDown("stand");
			if (stands) {
				// Kept where it is, its run ended, turning to the cursor while the button is held.
				moveX = moveZ = 0;
				hasTarget = false;
				if (clicks) {
					turning = true;
					turnTo = Math.atan2(aim.x - hero.transform.position.x, aim.z - hero.transform.position.z);
				}
			} else if (clicks && (stood || actions.isPressed("move") || aim.distance(clicked) > FOLLOW_DISTANCE))
				setOut();
			stood = stands;
			attack = actions.isPressed("attack");
		}
		var length = Math.sqrt(moveX * moveX + moveZ * moveZ);
		if (length > 0) {
			moveX /= length;
			moveZ /= length;
			hasTarget = false;
		} else if (hasTarget) {
			// Toward the path's corner, and on to the next once there.
			var p = hero.transform.position;
			var dx = target.x - p.x, dz = target.z - p.z;
			while (hasTarget && dx * dx + dz * dz < .15 * .15) {
				nextCorner();
				dx = target.x - p.x;
				dz = target.z - p.z;
			}
			if (hasTarget) {
				var distance = Math.sqrt(dx * dx + dz * dz);
				moveX = dx / distance;
				moveZ = dz / distance;
			}
		}
		// The gait's whole speed until the hero stops.
		var moves = moveX != 0 || moveZ != 0;
		var speed = !moves ? 0 : walks ? WALK_SPEED : RUN_SPEED;
		hero.velocity.x = moveX * speed;
		hero.velocity.z = moveZ * speed;

		// Facing: the cursor when the keys move the hero, or while an attack plays, else the way it moves.
		var p = hero.transform.position;
		var wanted = facing;
		if ((!clicking || attacking || attack) && aimed && (aim.x - p.x) * (aim.x - p.x) + (aim.z - p.z) * (aim.z - p.z) > .01)
			wanted = Math.atan2(aim.x - p.x, aim.z - p.z);
		else if (moves)
			wanted = Math.atan2(moveX, moveZ);
		else if (turning)
			wanted = turnTo;
		var left = Warp.wrap(wanted - facing);
		if (moves || Math.abs(left) < .001)
			turning = false;
		var most = TURN_RATE * delta;
		var turn = left > most ? most : left < -most ? -most : left;
		facing += turn;
		body.transform.rotation.set(0, Math.sin(facing / 2), 0, Math.cos(facing / 2));

		// The run nearer the travel, faded to over 0.2 seconds with the stride where it was, and the blend position by speed.
		var base = body.animator.base;
		if (warp.update(delta, facing, left - turn, moveX, moveZ)) {
			var time = base.time;
			base.playBlendSpace(running, .2);
			base.time = time;
		}
		blended += (speed / RUN_SPEED - blended) * (1 - Math.exp(-BLEND_RATE * delta));
		base.setBlendPosition(0, warp.backward ? -blended : blended);
		// Each clip at the pace of the hero's speed. A walk backward is Walk with its time run back, as a layer doesn't play in reverse.
		var walking = speed == WALK_SPEED;
		base.speed = !moves ? 1 : walking ? WALK_SPEED / WALK_STRIDE : RUN_SPEED / (warp.backward ? BACKWARD_STRIDE : FORWARD_STRIDE);
		if (walking && warp.backward) {
			var time = base.time - delta * base.speed;
			base.speed = 0;
			base.time = time < 0 ? time + walkSeconds : time;
		}

		if (attack && !attacking) {
			attacking = true;
			arms.play("Sword_Slash", .1, false);
		}

		frames++;
		if (measurement != null && measurement.record(frames))
			application.quit();
		var last = application.config.getInt("quit_after_frame", -1);
		if (last > 0 && frames >= last)
			application.quit();
	}

	// Sets the hero out for the cursor's place along a path, or straight there without one, as while the navigation mesh is still built.
	function setOut():Void {
		clicked.copyFrom(aim);
		if (navigation.findPath(hero.transform.position, aim, path)) {
			hasTarget = true;
			corner = 0;
			nextCorner();
		} else {
			hasTarget = true;
			target.copyFrom(aim);
		}
	}

	// Goes on to the path's next corner, or ends the run after its last.
	function nextCorner():Void {
		if (++corner < path.cornerCount)
			path.getCorner(corner, target);
		else
			hasTarget = false;
	}

	// The cursor's place on the level, where a ray through it meets the level's colliders.
	function findAim():Void {
		var pointer = application.pointer;
		aimed = false;
		if (!pointer.present)
			return;
		world.camera.computeRay(pointer.x, pointer.y, ray);
		if (world.castRay(ray, 200, LEVEL_GROUP, hit) == null)
			return;
		aimed = true;
		aim.copyFrom(hit.point);
	}
}
