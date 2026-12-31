import wgf.*;

/**
	The ARPG suite's M4 on libwgf, the look of a dungeon (docs/SPEC.md): M2's fight with M3's zombies, in a hall lit by torches, candles and spells.
	What both engines share is assets/m2.json and assets/m4.json.

	WASD moves the hero relative to the camera, facing the cursor; a mouse button or Space attacks, again and again while held. Shift held,
	the hero stands where it is, and attacks in place. The bar is the hero's health.

	Options (`--name=value` natively, `?name=value` in a page): `script=1` plays the hero as the timed run does; `measure=1` does too, times 600
	frames, prints the suite's measurement line (docs/MEASUREMENTS.md) and quits, `machine` naming the machine; `monsters` is how many
	of the file's places are filled (50); `feet=1` logs where the hero's
	toes are each frame; `zoom` brings the camera closer; `trail=0` leaves out the sword's trail, which a timed run does, and `trail=1` has it there too;
	`sided=2` draws the hero's back faces too;
	`selflight` is the strength of the hero's own light (1); `blood_color` (rrggbb) and `blood_roughness` try other blood; `bloodied` (1 to 7) has every zombie as bloody as that from the start; `smoke=0`, `dust=0` and `marker=0` leave out the torches' smoke, the dead's dust, and the marker under the hero;
	`hx` and `hz` start the hero at another place;
	`still=1` is the still test (docs/SPEC.md) in place of the fight, timed with `measure=1`; `view` stays at one of its views, from 0, at its `frame` (60), for a picture;
	`quality` is the picture's level: one of assets/graphics.json's, recommended or custom, and each setting has an option of its own (Quality).

	Probes: m4.ready (1 once the hall is seen, and waits for a click or a key, but in a run that plays itself), m4.chasing, m4.attacking, m4.alive, m4.attacks, m4.landed, m4.deaths (the attacks
	begun, the blows that hit, and the deaths so far), m4.slashes (the hero's strokes that reached their hit), m4.close (the pairs of monsters whose capsules overlap), m4.out (the monsters outside the
	room's walls or under its floor).
**/
class Main {
	static final UP_X = -Math.sin(Math.PI / 4);
	static final UP_Z = -Math.cos(Math.PI / 4);
	static final data = Data.shared;

	static var wardrobe:Wardrobe;
	static var heroes:Mesh;
	static var layer:Layer3d;
	static var camera:Camera3d;
	static var room:Room;
	static var lights:Lights;
	static var flames:Flames;
	static var blood:Blood;
	static var gore:Gore;
	static var smoke:Smoke;
	static var marker:Null<Marker> = null;
	static var hero:Hero;
	static final monsters:Array<Monster> = [];
	// The same ones, as what they wear.
	static final zombies:Array<Zombie> = [];
	// The ticks of the fight, and the changes of a part so far.
	static var ticks = 0;
	static var swaps = 0;
	static var stage:Cover.Stage = LOADING;
	// The frames drawn behind the cover, and whether the press that started the fight still holds, which isn't a stroke.
	static var warmed = 0;
	static var pressing = false;
	// A trail drawn behind the cover alone: the sword's is all in the fight whose shader nothing in the waiting hall has.
	static var streak:Null<Trail3d> = null;
	static final opened = haxe.Timer.stamp();
	// The seconds the hall has waited for the player, by which its lights go on.
	static var waited = 0.0;
	static final cover = new Cover();
	static var scripted = false;
	static var seconds = 0.0;
	static var heading = 0.0;
	static var slashes = 0;
	static var frames = 0;
	static var spray:Spray;
	static var measurement:Null<Measurement> = null;
	// The still test, in place of the fight, or null.
	static var still:Null<Still> = null;

	/**
		The frames behind the cover that draw what libwgf doesn't count among the shaders it waits for: the application's own, the particles', the
		trails' and the outlines'. The cover stays until the rest are built too.
	**/
	static inline final SAMPLED = 5;

	static final mouse = new Vec2();
	static final from = new Vec3();
	static final along = new Vec3();
	static final view = new Vec4();
	static final corners = [for (_ in 0...4) new Vec3()];
	static final rayActors:Array<Actor> = [0];
	static final rayHits:Array<Float> = [for (_ in 0...7) 0.0];

	static function main() {
		if (!Quality.load())
			return;
		Window.setTitle("libwgf: ARPG M4");
		Window.setResizable(true);
		if (Quality.number("msaa") > 0)
			Window.setFlags(WindowFlag.MSAA);
		// The page is drawn at up to 2 pixels to a CSS pixel each way, its text too.
		Window.setMaxDpiScale(2);
		Presentation.set(PresentationMode.EXPAND, 1280, 720);
		Runtime.run(init, tick, frame, null);
	}

	static function init() {
		App.enableGltf();
		App.enableShadows();
		App.enableArcade3d();
		App.enableEmitters();
		App.enableTrails();
		App.enableDecals();
		Asset.setHost("assets");
		final measured = App.getOptionInt("measure", 0) == 1;
		final horde = Horde.shared.monsters, count = Std.int(Math.min(App.getOptionInt("monsters", 50), horde.length));
		final stills = App.getOptionInt("still", 0) == 1;
		scripted = measured || stills || Quality.trying != null || App.getOptionInt("script", 0) == 1;
		// Chance is the same in every run that plays itself.
		if (scripted)
			Rng.GLOBAL.setSeed(1);
		if (measured) {
			final settings = Quality.named();
			// The most lights that light one piece of the hall (docs/SPEC.md, "The still test").
			if (stills)
				settings.lights_a_piece = Std.int(Quality.number("hall_lights"));
			measurement = new Measurement("M4", App.hasOption("machine") ? App.getOption("machine") : "desk", {monsters: count}, settings);
			if (stills)
				measurement.lookFrom(Still.data.views.length, Still.data.settle_frames, Still.data.timed_frames);
		}
		Debug.setFpsVisible(!measured && !stills);
		Render.setClearColor(Data.color(Keep.shared.background));

		layer = Layer3d.create();
		camera = Camera3d.create();
		camera.setFov(0.87);
		camera.setClip(0.3, 120);
		layer.setCamera(camera);
		layer.setTonemap(Layer3dTonemap.NEUTRAL, Keep.shared.exposure);
		// Options replace the look's numbers, to try others.
		final bloom = Keep.shared.bloom, grading = Keep.shared.grading;
		layer.setBloom(Quality.text("bloom") == "on" ? App.getOptionFloat("bloom_strength", bloom.strength) : 0);
		layer.setBloomThreshold(App.getOptionFloat("bloom_threshold", bloom.threshold));
		layer.setBloomRadius(App.getOptionFloat("bloom_radius", bloom.radius));
		layer.setContrast(App.getOptionFloat("contrast", grading.contrast));
		layer.setSaturation(App.getOptionFloat("saturation", grading.saturation));
		layer.setColorFilter(Data.color(App.hasOption("filter") ? "#" + App.getOption("filter") : grading.filter));
		final ambient = Keep.shared.ambient;
		layer.setAmbient(Data.color(ambient.color), ambient.intensity * App.getOptionFloat("ambient", 1));
		Render.set3dScale(Quality.number("scale"));
		lights = new Lights(layer, App.getOptionFloat("selflight", 1));
		flames = new Flames(layer);
		smoke = new Smoke(layer, flames.torches);
		blood = new Blood(layer);
		spray = new Spray(layer);
		gore = new Gore(blood.roughness, blood.color);

		room = new Room(layer);
		final clips = ["female" => file("female", "Animations"), "male" => file("male", "Animations")];
		final start = Horde.shared.hero_start, dressed = file(data.hero.outfit.body, data.hero.outfit.name);
		hero = new Hero(layer, dressed, clips[data.hero.outfit.body], App.getOptionFloat("hx", start[0]), start[1], App.getOptionFloat("hz", start[2]));
		hero.unhurt = scripted;
		Quality.dress(hero.body, "self");
		hero.body.setDecalLayer(Blood.BODIES);
		if (App.getOptionInt("marker", 1) == 1 && !stills)
			marker = new Marker(hero);
		hero.trailed = App.getOptionInt("trail", measured || stills ? 0 : 1) == 1;
		wardrobe = new Wardrobe(count, Quality.text("detail"));
		for (i in 0...count) {
			final zombie = new Zombie(layer, wardrobe, clips[horde[i].body], monsters, i,
				model -> {
					Quality.dress(model, "others");
					model.setDecalLayer(Blood.BODIES);
					// A swap's is loaded by now; the first is dressed as the fight starts.
					if (model.getChildCount() > 0)
						gore.dress(model, Data.color(horde[i].tint));
				});
			monsters.push(zombie);
			zombies.push(zombie);
			Loads.add('a zombie of ${horde[i].parts.join(", ")}', zombie.body.getMesh());
		}
		heroes = dressed;
		final follow:Follow = camera;
		follow.setTarget(hero.actor);
		follow.setMode(FollowMode.FIXED);
		final zoom = Math.max(0.25, App.getOptionFloat("zoom", 1));
		follow.setOffset(-UP_X * 7 / zoom, 10 / zoom, -UP_Z * 7 / zoom);
		follow.setSmoothing(0);
		// The fight and its physics wait until it is PLAYING. What moves by itself, as the flames and the idle poses, goes on.
		Loop.setTimeScale(0);
		Probe.setValue("m4.ready", 0);
		if (stills)
			still = new Still(hero, zombies, blood, gore, App.getOptionInt("view", -1), App.getOptionInt("frame", 60));
	}

	static function file(body:String, name:String):Mesh
		return Loads.mesh('models/universal/$body/$name.glb');

	// Whether a zombie's middle is inside the camera's view.
	static function isSeen(zombie:Zombie):Bool {
		camera.worldToScreen(zombie.x, zombie.y, zombie.z, from);
		Presentation.getVisible(view);
		return from.z >= 0 && from.z <= 1 && from.x >= view.x && from.x <= view.x + view.z && from.y >= view.y && from.y <= view.y + view.w;
	}

	static function isLoaded():Bool {
		if (!Loads.isSettled() || !hero.isLoaded())
			return false;
		for (monster in monsters)
			if (!monster.isLoaded())
				return false;
		return true;
	}

	static function tick() {
		if (still != null)
			return;
		final delta = Loop.getTickDeltaTime();
		final swing = data.hero.swing;
		control(delta);
		if (hero.striking) {
			slashes++;
			for (i => monster in monsters)
				if (monster.isAlive() && hero.reaches(monster, hero.facing, swing.reach, swing.arc_degrees)) {
					final floor = monster.y - Walker.HEIGHT / 2;
					if (monster.harm(swing.damage)) {
						spray.burst(monster.x, floor, monster.z, hero.x, hero.z);
						blood.pool(monster.x, floor, monster.z);
					} else
						blood.splash(monster.x, floor, monster.z, hero.x, hero.z);
					gore.strike(monster, i, hero.x, hero.z);
				}
		}
		for (i => monster in monsters) {
			monster.tick(room, hero, delta);
			smoke.tick(monster, i, delta);
		}
		// The next one changes a part, every so many seconds of ticks.
		ticks++;
		while (zombies.length > 0 && ticks * delta >= (swaps + 1) * Horde.shared.swap_every_seconds - 1e-6)
			zombies[swaps++ % zombies.length].swap();
		for (zombie in zombies)
			zombie.redress();
	}

	// Goes from loading to the fight, each step by what has happened.
	static function advance() {
		if (stage == LOADING && Loads.getFailed().length > 0 && Loads.isSettled())
			stage = FAILED;
		if (stage == LOADING && isLoaded()) {
			prepare();
			stage = WARMING;
			layer.prepareShaders(Layer3dChangeFlag.NONE);
			if (hero.trailed) {
				streak = Trail3d.create();
				streak.setParent(layer);
				streak.setEdge(0, 0, 0, 0, 1, 0);
				streak.setLife(1);
				streak.setEmitting(true);
			}
		} else if (stage == WARMING && ++warmed > SAMPLED && Render.getWaitingCount() == 0) {
			stage = WAITING;
			if (streak != null)
				streak.destroy(ActorDestroy.DESTROY_CHILDREN);
			streak = null;
			Probe.setValue("m4.ready", 1);
			Log.message(LogLevel.INFO, 'ready after ${Math.round((haxe.Timer.stamp() - opened) * 1000)} ms');
		}
		// A run that plays itself doesn't wait.
		if (stage == WAITING && (scripted || isStarted())) {
			stage = PLAYING;
			// Nothing of the still test is simulated.
			if (still == null)
				Loop.setTimeScale(1);
			pressing = !scripted;
		}
	}

	static function isStarted():Bool
		return Mouse.isPressed(MouseButton.LEFT) || Mouse.isPressed(MouseButton.RIGHT) || Keyboard.getLastPressed() != KeyboardKey.NONE;

	// Finishes what needs the files.
	static function prepare() {
		hero.start();
		// The pack goes around the hero, which the keys move, not the crowd.
		final agent:NavAgent = hero.actor;
		agent.add(room.nav);
		agent.setSteered(false);
		if (App.getOptionInt("sided", 1) == 1)
			for (i in 0...heroes.getMaterialCount())
				heroes.getMaterial(i).setDoubleSided(false);
		Resource.release(heroes);
		room.start();
		for (i => zombie in zombies) {
			zombie.start();
			gore.dress(zombie.body, zombie.skin);
			gore.begin(zombie, i);
		}
		if (still != null)
			still.start();
		lights.bake();
	}

	// A frame of the still test: the next view's or frame's poses, and the lights at its time.
	static function hold() {
		final moved = still.next();
		// The lights that cast are chosen once for a view.
		if (moved) {
			lights.apply();
			lights.held = false;
		}
		lights.show(still.seconds, hero.x, hero.z, monsters);
		lights.held = true;
		(camera : Actor).getWorldPosition(from);
		room.show(Still.STEP, from, hero.x, hero.y, hero.z);
		flames.show(Still.STEP, hero.x, hero.z, room);
	}

	static function frame() {
		advance();
		final ready = stage == WAITING || stage == PLAYING || stage == WARMING;
		if (streak != null)
			streak.setPosition(hero.x + warmed * 0.1, hero.y, hero.z);
		if (stage == WAITING)
			waited += Loop.getFrameDeltaTime();
		if (ready) {
			final started = haxe.Timer.stamp();
			if (still != null && stage == PLAYING)
				hold();
			else if (still == null)
				hero.show(Loop.getFrameDeltaTime());
			if (still == null)
				lights.show(waited + (stage == PLAYING ? (ticks + Loop.getTickFraction()) * Loop.getTickDeltaTime() : 0), hero.x, hero.z, monsters);
			if (still == null) {
				(camera : Actor).getWorldPosition(from);
				room.show(Loop.getFrameDeltaTime(), from, hero.x, hero.y, hero.z);
				if (marker != null)
					marker.show(Loop.getFrameDeltaTime());
				blood.show(Loop.getFrameDeltaTime());
				smoke.show(hero.x, hero.z, room);
				flames.show(Math.min(Loop.getFrameDeltaTime(), 0.1), hero.x, hero.z, room);
			}
			if (measurement != null && stage == PLAYING) {
				measurement.posed(haxe.Timer.stamp() - started);
				var alive = 0, attacking = 0, moving = 0, seen = 0;
				for (zombie in zombies)
					if (zombie.isAlive()) {
						alive++;
						if (zombie.doing == ATTACKING)
							attacking++;
						else if (zombie.isMoving())
							moving++;
						if (isSeen(zombie))
							seen++;
					}
				measurement.living(alive);
				measurement.counted("attacking", attacking);
				measurement.counted("moving", moving);
				measurement.counted("standing", alive - attacking - moving);
				measurement.counted("in_view", seen);
				measurement.counted("lights", lights.countSeen(reachesView));
				measurement.counted("casting", lights.countCasting());
				measurement.counted("decals", blood.countShown());
				measurement.peaked("shadow_mb", lights.measureShadows());
			} else if (measurement == null)
				report();
		}
		if (ready)
			layer.draw();
		if (stage == PLAYING && measurement == null && still == null) {
			Draw.rectangle(20, 680, 300, 20, Color.make(40, 20, 20, 255));
			Draw.rectangle(20, 680, 300 * hero.health / data.hero.health, 20, Color.make(200, 40, 40, 255));
		}
		if (stage != PLAYING || measurement == null && still == null)
			cover.draw(stage, Loop.getFrameDeltaTime());
		// The timed frames are the fight's: the warm-up starts once everything is loaded.
		if (stage == PLAYING && measurement != null && measurement.record(++frames))
			App.quit();
		if (stage == PLAYING && Quality.trying != null && Quality.timed())
			App.quit();
	}

	// Whether any of a sphere is inside the camera's view: it is on the inner side of each of the view's four sides, or within its radius of it, and
	// between the near and far ends by as much.
	static function reachesView(x:Float, y:Float, z:Float, radius:Float):Bool {
		(camera : Actor).getWorldPosition(from);
		final dx = x - from.x, dy = y - from.y, dz = z - from.z;
		Presentation.getVisible(view);
		var fx = 0.0, fy = 0.0, fz = 0.0;
		for (i in 0...4) {
			camera.screenToDirection(view.x + (i == 1 || i == 2 ? view.z : 0), view.y + (i >= 2 ? view.w : 0), corners[i]);
			fx += corners[i].x;
			fy += corners[i].y;
			fz += corners[i].z;
		}
		final long = Math.sqrt(fx * fx + fy * fy + fz * fz), ahead = (dx * fx + dy * fy + dz * fz) / long;
		if (ahead < 0.3 - radius || ahead > 120 + radius)
			return false;
		for (i in 0...4) {
			final a = corners[i], b = corners[(i + 1) % 4];
			// The side's normal, turned inward.
			var nx = a.y * b.z - a.z * b.y, ny = a.z * b.x - a.x * b.z, nz = a.x * b.y - a.y * b.x;
			final size = Math.sqrt(nx * nx + ny * ny + nz * nz) * (nx * fx + ny * fy + nz * fz < 0 ? -1 : 1);
			if ((dx * nx + dy * ny + dz * nz) / size < -radius)
				return false;
		}
		return true;
	}

	// Reads the tick's input, or the script's, and moves the hero by it.
	static function control(delta:Float) {
		if (scripted) {
			// M1's circle, run and stood by turns, facing the nearest living monster.
			final script = data.script, before = seconds;
			seconds += delta;
			final runs = seconds % (script.run_seconds + script.stand_seconds) < script.run_seconds;
			if (runs)
				heading += script.turn_rate * delta;
			var near:Null<Monster> = null, best = Math.POSITIVE_INFINITY;
			for (monster in monsters) {
				final dx = monster.x - hero.x, dy = monster.y - hero.y, dz = monster.z - hero.z, d = dx * dx + dy * dy + dz * dz;
				if (monster.isAlive() && d < best) {
					best = d;
					near = monster;
				}
			}
			final mx = runs ? Math.cos(heading) : 0, mz = runs ? Math.sin(heading) : 0;
			hero.tick(mx, mz, near != null ? near.x : hero.x + mx, near != null ? near.z : hero.z + mz,
				Std.int(seconds / script.slash_every_seconds) != Std.int(before / script.slash_every_seconds), false, false, delta);
			return;
		}
		final right = (Keyboard.isDown(KeyboardKey.D) ? 1 : 0) - (Keyboard.isDown(KeyboardKey.A) ? 1 : 0);
		final up = (Keyboard.isDown(KeyboardKey.W) ? 1 : 0) - (Keyboard.isDown(KeyboardKey.S) ? 1 : 0);
		var mx = -right * UP_Z + up * UP_X, mz = right * UP_X + up * UP_Z;
		final length = Math.sqrt(mx * mx + mz * mz);
		if (length > 0) {
			mx /= length;
			mz /= length;
		}
		final holding = Keyboard.isDown(KeyboardKey.LEFT_SHIFT) || Keyboard.isDown(KeyboardKey.RIGHT_SHIFT);
		if (holding)
			mx = mz = 0;
		final pressed = Mouse.isPressed(MouseButton.LEFT) || Mouse.isPressed(MouseButton.RIGHT) || Keyboard.isPressed(KeyboardKey.SPACE);
		final held = Mouse.isDown(MouseButton.LEFT) || Mouse.isDown(MouseButton.RIGHT) || Keyboard.isDown(KeyboardKey.SPACE);
		// The press that started the fight, whose edge its first tick may have.
		if (!held && !pressed)
			pressing = false;
		Mouse.getPosition(mouse);
		camera.screenToOrigin(mouse.x, mouse.y, from);
		camera.screenToDirection(mouse.x, mouse.y, along);
		final aimed = (layer : Collider).castRay(from.x, from.y, from.z, along.x, along.y, along.z, 200, Room.SOLID, rayActors, rayHits) > 0;
		hero.tick(mx, mz, aimed ? rayHits[0] : hero.x + mx, aimed ? rayHits[2] : hero.z + mz,
			!pressing && pressed, !pressing && held, holding, delta);
	}

	static function report() {
		var attacks = 0, landed = 0, deaths = 0, alive = 0;
		for (monster in monsters) {
			attacks += monster.attacks;
			landed += monster.landed;
			deaths += monster.deaths;
			if (monster.isAlive())
				alive++;
		}
		Probe.setValue("m4.attacks", attacks);
		Probe.setValue("m4.landed", landed);
		Probe.setValue("m4.slashes", slashes);
		if (App.getOptionInt("feet", 0) == 1)
			hero.log();
		Probe.setValue("m4.deaths", deaths);
		Probe.setValue("m4.swaps", swaps);
		Probe.setValue("m4.alive", alive);
		var chasing = 0, attacking = 0, close = 0, out = 0;
		for (i in 0...monsters.length) {
			final a = monsters[i];
			if (a.doing == CHASING)
				chasing++;
			else if (a.doing == ATTACKING)
				attacking++;
			if (Math.abs(a.x) > 20 || Math.abs(a.z) > 16 || a.y < 0.5)
				out++;
			for (j in i + 1...monsters.length) {
				final b = monsters[j], dx = a.x - b.x, dz = a.z - b.z;
				if (dx * dx + dz * dz < 4 * Walker.RADIUS * Walker.RADIUS && Math.abs(a.y - b.y) < Walker.HEIGHT)
					close++;
			}
		}
		Probe.setValue("m4.chasing", chasing);
		Probe.setValue("m4.attacking", attacking);
		Probe.setValue("m4.close", close);
		Probe.setValue("m4.out", out);
	}
}
