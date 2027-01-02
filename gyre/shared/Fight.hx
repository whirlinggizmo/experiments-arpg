import helix.geometry.Ray3d;
import helix.gyre.ColliderHit3d;
import helix.gyre.DirectionalLight3d;
import helix.gyre.HemisphereLight;
import helix.gyre.Model3d;
import helix.gyre.ParticleEmitter3d;
import helix.gyre.Resources;
import helix.gyre.Scene;
import helix.gyre.SceneLayer3d;
import helix.gyre.UiBar;
import helix.gyre.UiLabel;
import helix.platform.Key;
import helix.platform.MouseButton;
import helix.services.config.Config;

/** A pack fight (docs/SPEC.md, M2 and M3): the hero, the pack, the input, the timed run and what is drawn of them. A milestone's scene
	extends it with its room and its monsters. */
abstract class Fight extends Scene {
	// The camera's turn about the vertical: it looks from the +x, +z side along the room's diagonal.
	static final CAMERA_YAW = Math.PI / 4;
	static inline final LEVEL_GROUP = 1;
	static inline final FIGHTER_GROUP = 2;
	// How fast one goes that is moving in the timed run's counts, in meters a second.
	static inline final MOVES = .4;
	static final data = Data.shared;

	final world = new SceneLayer3d();
	final monsters:Array<Monster> = [];
	final crowd:Crowd;
	var room:Level;
	var hero:Hero;
	var burst:ParticleEmitter3d;
	var bar:Null<UiBar> = null;
	// The frames a second, what a frame costs and how many live, written twice a second.
	var figures:Null<UiLabel> = null;
	var figuresAge = 0.;
	var measurement:Null<Measurement> = null;
	var scripted = false;
	// Whether it plays itself whatever the options are.
	var plays = false;
	var ticks = 0;
	var frames = 0;
	// The script's seconds, and the hero's way along its circle.
	var scriptSeconds = 0.;
	var way = 0.;
	// Whether the attack was pressed since the last tick, as a frame may not have one.
	var pressed = false;
	// Whether the attack's button may strike: not the press that started the fight, until it is let go.
	var strikes = true;
	// The cursor's place on the level, while it is over it.
	var aimed = false;
	final ray = new Ray3d();
	final aim = new ColliderHit3d();

	final milestone:String;
	final mostMonsters:Int;
	final monsterCount:Int;

	/** Creates the scene, its background the dungeon's dark.

		@param config  The application's options.
		@param milestone  The milestone's name in the timed run's line.
		@param mostMonsters  How many monsters its file has.
		@param usualMonsters  How many there are without the `monsters` option. */
	public function new(config:Config, milestone:String, mostMonsters:Int, usualMonsters:Int) {
		super();
		this.milestone = milestone;
		this.mostMonsters = mostMonsters;
		monsterCount = Std.int(Math.max(0, Math.min(config.getInt("monsters", usualMonsters), mostMonsters)));
		background = 0xff0b0d12;
		crowd = new Crowd(monsters, Monster.CROWDED);
	}

	static function character(body:String, name:String):String
		return 'assets/models/universal/$body/$name.glb';

	override public function preload(resources:Resources):Void {
		loadRoom(resources);
		var worn = data.hero.outfit;
		resources.loadModelData(character(worn.body, worn.name));
		for (body in ["female", "male"])
			resources.loadAnimationData(character(body, "Animations"));
	}

	// The files of the milestone's room requested: the dungeon kit's pieces, unless it is built of others.
	function loadRoom(resources:Resources):Void
		for (piece in Level.PIECES)
			resources.loadModelData('assets/dungeon/$piece.gltf.glb');

	// The milestone's room.
	abstract function createRoom(resources:Resources):Level;

	// The hero's start: its feet, x, y and z.
	abstract function heroStart():Array<Float>;

	// The hero at its start, whose blade leaves a trail or doesn't.
	function createHero(resources:Resources, trailed:Bool):Hero {
		var worn = data.hero.outfit;
		// Its plain metals and leathers are one draw merged.
		var ranger = new Model3d(resources.loadModelData(character(worn.body, worn.name)));
		var hero = new Hero(Model3d.fromModels([ranger], ranger), resources.loadAnimationData(character(worn.body, "Animations")), room.navigation, heroStart(),
			trailed);
		ranger.dispose();
		return hero;
	}

	// The milestone's monsters, monsterCount of them, each added with addMonster.
	abstract function createMonsters(resources:Resources):Void;

	// A monster added to the pack, at its place's feet.
	function addMonster(model:Model3d, body:String, feet:Array<Float>):Void {
		var clips = application.resources.loadAnimationData(character(body, "Animations"));
		var monster = world.root.add(new Monster(model, clips, room, crowd, monsters.length, feet, body));
		monster.group = FIGHTER_GROUP;
		monsters.push(monster);
	}

	// What flies from a monster that dies, over the floor at a height: M2's burst.
	function burstFrom(x:Float, floor:Float, z:Float):Void
		burst.burst(data.burst.count, x, floor + data.burst.height, z);

	// What the milestone does as a blow lands on a monster, on the floor at a height, which may have died of it.
	function struck(monster:Monster, floor:Float, died:Bool):Void {}

	// What the milestone does in a tick of the fight, before the monsters'.
	function tickMore(step:Float):Void {}

	override public function enter():Void {
		var resources = application.resources, actions = application.actions, config = application.config;
		actions.bind("left", Keyboard(Key.A));
		actions.bind("right", Keyboard(Key.D));
		actions.bind("forward", Keyboard(Key.W));
		actions.bind("back", Keyboard(Key.S));
		actions.bind("stand", Keyboard(Key.Shift));
		actions.bind("attack", Mouse(MouseButton.Left), Mouse(MouseButton.Right), Keyboard(Key.Space));
		var measures = config.getInt("measure", 0) == 1;
		scripted = measures || plays || config.getInt("script", 0) == 1;
		if (measures)
			measurement = new Measurement(application, milestone, config.getString("machine", "desk"), monsterCount);

		addSceneLayer(world);
		room = world.root.add(createRoom(resources));
		light();
		hero = world.root.add(createHero(resources, !measures));
		hero.group = FIGHTER_GROUP;
		hero.isUnhurt = scripted;
		createMonsters(resources);
		var look = data.burst;
		burst = world.root.add(new ParticleEmitter3d(look.count * mostMonsters));
		burst.particlesPerSecond = 0;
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
			figures = ui.add(new UiLabel(""));
			figures.x = 20;
			figures.y = 16;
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
		if (hero.damage > 0)
			for (monster in monsters)
				if (monster.isAlive && hero.reaches(monster, hero.facing, swing.reach, swing.arc_degrees))
					harm(monster, hero.damage);
		tickMore(step);
		crowd.begin();
		for (monster in monsters)
			monster.tick(hero, ticks, step);
	}

	// Harms a monster, with what flies from it.
	function harm(monster:Monster, damage:Float):Void {
		var p = monster.transform.position, floor = p.y - data.agent.height / 2;
		var died = monster.harm(damage);
		if (died)
			burstFrom(p.x, floor, p.z);
		struck(monster, floor, died);
	}

	// The hero moved by the player's input for a tick.
	function control(step:Float):Void {
		var actions = application.actions;
		// A finger wasn't anywhere before it landed.
		if (application.pointer.pressed)
			findAim();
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
		hero.tick(x, z, toward, pressed, strikes && actions.isDown("attack"), standing, step);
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
		if (world.camera.target == null) {
			// 10 m up and 7 m back from the hero's middle, turned by CAMERA_YAW, without smoothing.
			world.camera.followSmoothing = 0;
			world.camera.follow(hero, 7 * Math.sin(CAMERA_YAW), 10, 7 * Math.cos(CAMERA_YAW));
		}
		// In this order, as a tap may be over in the frame it began in.
		pressed = pressed || strikes && application.actions.isPressed("attack");
		strikes = strikes || !application.actions.isDown("attack");
		findAim();
		hero.show(delta);
		if (bar != null)
			bar.value = hero.health / data.hero.health;
		if (figures != null && (figuresAge -= delta) <= 0) {
			figuresAge = .5;
			var alive = Lambda.count(monsters, monster -> monster.isAlive);
			figures.text = '${Math.round(application.fps)} fps   ${Math.round(application.performance.frameTime * 10) / 10} ms   $alive of $monsterCount alive';
		}
		frames++;
		if (measurement != null) {
			var alive = 0, attacking = 0, moving = 0, seen = 0;
			for (monster in monsters)
				if (monster.isAlive) {
					var p = monster.transform.position;
					alive++;
					if (monster.doing == Attacking)
						attacking++;
					else if (monster.pace > MOVES)
						moving++;
					if (world.camera.isInView(p.x, p.y, p.z))
						seen++;
				}
			measurement.count("attacking", attacking);
			measurement.count("moving", moving);
			measurement.count("standing", alive - attacking - moving);
			measurement.count("in_view", seen);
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
