import helix.geometry.Ray3d;
import helix.gyre.Application;
import helix.gyre.ColliderHit3d;
import helix.gyre.DirectionalLight3d;
import helix.gyre.HemisphereLight;
import helix.gyre.Material3d;
import helix.gyre.Model3d;
import helix.gyre.ParticleEmitter3d;
import helix.gyre.Resources;
import helix.gyre.Scene;
import helix.gyre.SceneLayer3d;
import helix.gyre.UiBar;
import helix.platform.Key;
import helix.platform.MouseButton;

/** The suite's second milestone in Gyre (docs/SPEC.md, M2): a pack fight. 50 monsters find the hero through the room, surround it, fight,
	die and come back. What both engines share is assets/m2.json.

	- W, A, S and D move the hero relative to the camera. It faces the cursor, standing or moving.
	- A mouse button or Space attacks, stroke after stroke while held. Shift held, the hero stands where it is and attacks in place.
	- The bar is the hero's health.

	Options (`--name=value` natively, `?name=value` in a page): `quit_after_frame` quits after that frame; `script=1` plays the hero as the
	timed run does; `measure=1` does too, warms up 120 frames, times 600 and prints the suite's measurement line (docs/MEASUREMENTS.md),
	then quits; `machine` names the machine in the line (`desk` by default); `monsters` is how many of the file's 50 there are. */
class Main {
	static function main():Void
		new Application({title: "Gyre: ARPG M2", designWidth: 1280, designHeight: 720, msaaSampleCount: 4}).run(new FightScene());
}

/** The room, the hero, the pack and the input. */
class FightScene extends Scene {
	// The camera's turn about the vertical: it looks from the +x, +z side along the room's diagonal.
	static final CAMERA_YAW = Math.PI / 4;
	static inline final LEVEL_GROUP = 1;
	static inline final FIGHTER_GROUP = 2;
	static final data = Data.shared;

	final world = new SceneLayer3d();
	final monsters:Array<Monster> = [];
	var room:Room;
	var hero:Hero;
	var burst:ParticleEmitter3d;
	var bar:Null<UiBar> = null;
	var measurement:Null<Measurement> = null;
	var scripted = false;
	var ticks = 0;
	var frames = 0;
	// The script's seconds, and the hero's way along its circle.
	var scriptSeconds = 0.;
	var way = 0.;
	// Whether the attack was pressed since the last tick, as a frame may not have one.
	var pressed = false;
	// The cursor's place on the level, while it is over it.
	var aimed = false;
	final ray = new Ray3d();
	final aim = new ColliderHit3d();

	/** Creates the scene, its background the dungeon's dark. */
	public function new() {
		super();
		background = 0xff0b0d12;
	}

	static function character(body:String, name:String):String
		return 'assets/models/universal/$body/$name.glb';

	override public function preload(resources:Resources):Void {
		for (piece in Room.PIECES)
			resources.loadModelData('assets/dungeon/$piece.gltf.glb');
		for (outfit in data.outfits.concat([data.hero.outfit])) {
			resources.loadModelData(character(outfit.body, outfit.name));
			resources.loadAnimationData(character(outfit.body, "Animations"));
		}
	}

	override public function enter():Void {
		var resources = application.resources, actions = application.actions, config = application.config;
		actions.bind("left", Keyboard(Key.A));
		actions.bind("right", Keyboard(Key.D));
		actions.bind("forward", Keyboard(Key.W));
		actions.bind("back", Keyboard(Key.S));
		actions.bind("stand", Keyboard(Key.Shift));
		actions.bind("attack", Mouse(MouseButton.Left), Mouse(MouseButton.Right), Keyboard(Key.Space));
		var measures = config.getInt("measure", 0) == 1;
		scripted = measures || config.getInt("script", 0) == 1;
		var count = Std.int(Math.max(0, Math.min(config.getInt("monsters", data.monsters.length), data.monsters.length)));
		if (measures)
			measurement = new Measurement(application, "M2", config.getString("machine", "desk"), count);

		addSceneLayer(world);
		room = world.root.add(new Room(resources));
		light();
		var worn = data.hero.outfit;
		// Its plain metals and leathers are one draw merged.
		var ranger = new Model3d(resources.loadModelData(character(worn.body, worn.name)));
		hero = world.root.add(new Hero(Model3d.fromModels([ranger], ranger), resources.loadAnimationData(character(worn.body, "Animations")),
			room.navigation, !measures));
		ranger.dispose();
		hero.group = FIGHTER_GROUP;
		hero.isUnhurt = scripted;
		// Each outfit's material with its skin in each monster's own color.
		var skin = resources.createShader(Material3d.compileSurface("skin.glsl"));
		var skins = [
			for (outfit in data.outfits) {
				var worn = new Model3d(resources.loadModelData(character(outfit.body, outfit.name)));
				var clone = resources.cloneMaterial3d(worn.meshes[0].materialHandle, skin);
				worn.dispose();
				clone;
			}
		];
		for (i in 0...count) {
			var one = data.monsters[i];
			var outfit = data.outfits[one.outfit];
			var model = new Model3d(resources.loadModelData(character(outfit.body, outfit.name)));
			for (mesh in model.meshes)
				mesh.materialHandle = skins[one.outfit];
			model.setShaderColor("skin", Data.color(one.tint));
			var monster = world.root.add(new Monster(model, resources.loadAnimationData(character(outfit.body, "Animations")), room, monsters, i,
				one.feet, outfit.body));
			monster.group = FIGHTER_GROUP;
			monsters.push(monster);
		}
		var look = data.burst;
		burst = world.root.add(new ParticleEmitter3d(look.count * data.monsters.length));
		burst.rate = 0;
		burst.minLifetime = look.life[0];
		burst.maxLifetime = look.life[1];
		burst.minSpeed = look.speed[0];
		burst.maxSpeed = look.speed[1];
		burst.spread = Math.PI;
		burst.gravity = -look.gravity;
		burst.size = look.size_start;
		burst.endScale = look.size_end / look.size_start;
		burst.color = Data.color(look.color_start);
		burst.endColor = Data.color(look.color_end);
		burst.blend = Opaque;
		if (measurement == null) {
			bar = ui.add(new UiBar());
			bar.anchor = BottomLeft;
			bar.x = 20;
			bar.y = -20;
			bar.width = 300;
			bar.height = 20;
			bar.color = 0xffc82828;
			bar.backgroundColor = 0xff281414;
		}
	}

	// M1's lighting and camera.
	function light():Void {
		var sun = world.root.add(new DirectionalLight3d());
		sun.transform.lookAt(.6, -2, -1);
		sun.color = 0xfffff4e4;
		sun.intensity = .764;
		sun.castsShadows = true;
		sun.shadowDistance = 30;
		var ambient = world.root.add(new HemisphereLight());
		ambient.skyColor = ambient.groundColor = 0xff8090b0;
		ambient.intensity = .5;
		world.camera.fieldOfView = .87;
	}

	override public function fixedUpdate(step:Float):Void {
		if (!room.navigation.ready)
			return;
		ticks++;
		if (scripted)
			script(step);
		else
			control(step);
		var swing = data.hero.swing;
		if (hero.swing.hits)
			for (monster in monsters)
				if (monster.isAlive && hero.reaches(monster, hero.facing, swing.reach, swing.arc_degrees) && monster.harm(swing.damage)) {
					var p = monster.transform.position;
					burst.burst(data.burst.count, p.x, p.y - data.agent.height / 2 + data.burst.height, p.z);
				}
		for (monster in monsters)
			monster.tick(hero, ticks, step);
	}

	// The hero moved by the player's input for a tick.
	function control(step:Float):Void {
		var actions = application.actions;
		var standing = actions.isDown("stand");
		var right = standing ? 0. : actions.getAxis("left", "right"),
			up = standing ? 0. : actions.getAxis("back", "forward");
		// Up the screen along the ground is (-sin, -cos) of the camera's turn, its right (cos, -sin).
		var x = right * Math.cos(CAMERA_YAW) - up * Math.sin(CAMERA_YAW),
			z = -right * Math.sin(CAMERA_YAW) - up * Math.cos(CAMERA_YAW);
		var length = Math.sqrt(x * x + z * z);
		if (length > 0) {
			x /= length;
			z /= length;
		}
		var p = hero.transform.position;
		var toward = aimed ? Math.atan2(aim.point.x - p.x, aim.point.z - p.z) : hero.facing;
		hero.tick(x, z, toward, pressed, actions.isDown("attack"), standing, step);
		pressed = false;
	}

	// The timed run's hero for a tick: M1's circle and a stand by turns, facing the nearest living monster and attacking.
	function script(step:Float):Void {
		var plan = data.script, before = scriptSeconds;
		scriptSeconds += step;
		var runs = scriptSeconds % (plan.run_seconds + plan.stand_seconds) < plan.run_seconds;
		if (runs)
			way += plan.turn_rate * step;
		var x = runs ? Math.cos(way) : 0., z = runs ? Math.sin(way) : 0.;
		var nearest:Null<Monster> = null, least = Math.POSITIVE_INFINITY;
		for (monster in monsters)
			if (monster.isAlive) {
				var away = monster.transform.position.distance(hero.transform.position);
				if (away < least) {
					least = away;
					nearest = monster;
				}
			}
		var again = Std.int(scriptSeconds / plan.slash_every_seconds) != Std.int(before / plan.slash_every_seconds);
		hero.tick(x, z, nearest != null ? hero.headingTo(nearest) : runs ? Math.atan2(x, z) : hero.facing, again, false, false, step);
	}

	override public function update(delta:Float):Void {
		if (!room.navigation.ready)
			return;
		if (world.camera.target == null)
			// 10 m up and 7 m back, turned by CAMERA_YAW.
			world.camera.follow(hero, 7 * Math.sin(CAMERA_YAW), 10, 7 * Math.cos(CAMERA_YAW));
		pressed = pressed || application.actions.isPressed("attack");
		findAim();
		hero.show(delta);
		if (bar != null)
			bar.value = hero.health / data.hero.health;
		frames++;
		if (measurement != null) {
			var alive = 0;
			for (monster in monsters)
				if (monster.isAlive)
					alive++;
			if (measurement.record(frames, alive))
				application.quit();
		}
		var last = application.config.getInt("quit_after_frame", -1);
		if (last > 0 && frames >= last)
			application.quit();
	}

	// The cursor's place on the level, where a ray through it meets the level's colliders.
	function findAim():Void {
		var pointer = application.pointer;
		aimed = pointer.present;
		if (!aimed)
			return;
		world.camera.computeRay(pointer.x, pointer.y, ray);
		aimed = world.castRay(ray, 200, LEVEL_GROUP, aim) != null;
	}
}
