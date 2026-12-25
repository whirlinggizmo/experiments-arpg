import wgf.*;

/**
	The ARPG suite's M2 on libwgf, a pack fight (docs/SPEC.md): 50 monsters find the hero through the room, fight and die, and come back.
	What both engines share is assets/m2.json.

	WASD moves the hero relative to the camera, facing the cursor; a mouse button or Space attacks, again and again while held. Shift held,
	the hero stands where it is, and attacks in place. The bar is the hero's health.

	Options (`--name=value` natively, `?name=value` in a page): `script=1` plays the hero as the timed run does; `measure=1` does too, times 600
	frames, prints the suite's measurement line (docs/MEASUREMENTS.md) and quits, `machine` naming the machine; `monsters` is how many
	of the file's (all); `feet=1` logs where the hero's
	toes are each frame; `zoom` brings the camera closer; `crowd=600` times a
	growing crowd of zombies in place of the fight (Crowd.hx); `msaa=0` draws without smoothed edges; `trail=0` leaves out the sword's trail, which a timed run does, and `trail=1` has it there too;
	`sided=2` draws the back faces of every character; `shadows=none` draws without shadows, and `shadows=blob` casts each monster's as an ellipse.

	Probes: m2.ready, m2.chasing, m2.attacking, m2.alive, m2.attacks, m2.landed, m2.deaths (the attacks
	begun, the blows that hit, and the deaths so far), m2.slashes (the hero's strokes that reached their hit), m2.close (the pairs of monsters whose capsules overlap), m2.out (the monsters outside the
	room's walls or under its floor).
**/
class Main {
	static final UP_X = -Math.sin(Math.PI / 4);
	static final UP_Z = -Math.cos(Math.PI / 4);
	static final data = Data.shared;
	// The burst goes every way.
	static final SPREAD = Math.PI;
	// The outfit whose insides show, at the collar and the sleeves; the others' don't, so their back faces aren't drawn.
	static final OPEN:Data.Outfit = {body: "male", name: "Peasant"};

	static var outfits:Array<Mesh>;
	static var heroes:Mesh;
	static var layer:Layer3d;
	static var camera:Camera3d;
	static var room:Room;
	static var hero:Hero;
	static final monsters:Array<Monster> = [];
	static var ready = false;
	static var scripted = false;
	static var seconds = 0.0;
	static var heading = 0.0;
	static var slashes = 0;
	static var frames = 0;
	static var burst:Emitter3d;
	static var measurement:Null<Measurement> = null;
	// How many zombies the crowd's test goes up to, 0 for the fight.
	static var most = 0;
	static var crowd:Null<Crowd> = null;

	static final mouse = new Vec2();
	static final from = new Vec3();
	static final along = new Vec3();
	static final rayActors:Array<Actor> = [0];
	static final rayHits:Array<Float> = [for (_ in 0...7) 0.0];

	static function main() {
		Window.setTitle("libwgf: ARPG M2");
		Window.setResizable(true);
		if (App.getOptionInt("msaa", 4) > 0)
			Window.setFlags(WindowFlag.MSAA);
		Presentation.set(PresentationMode.EXPAND, 1280, 720);
		Runtime.run(init, tick, frame, null);
	}

	static function init() {
		App.enableGltf();
		App.enableShadows();
		App.enableArcade3d();
		App.enableEmitters();
		App.enableTrails();
		Asset.setHost("assets");
		final measured = App.getOptionInt("measure", 0) == 1;
		most = App.getOptionInt("crowd", 0);
		final spots = Crowd.places(most);
		final count = most > 0 ? spots.length : Std.int(Math.min(App.getOptionInt("monsters", 50), data.monsters.length));
		scripted = measured || App.getOptionInt("script", 0) == 1;
		if (measured)
			measurement = new Measurement("M2", App.hasOption("machine") ? App.getOption("machine") : "desk", {monsters: count});
		Debug.setFpsVisible(!measured);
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
		sun.setShadowCasting(!(App.hasOption("shadows") && App.getOption("shadows") == "none"));
		sun.setShadowDistance(30);
		sun.setShadowMapSize(2048);
		sun.setParent(layer);
		layer.setAmbient(Color.make(128, 144, 176, 255), 0.5);

		room = new Room(layer);
		final clips = ["female" => file("female", "Animations"), "male" => file("male", "Animations")];
		final start = most > 0 ? Crowd.CENTER : data.hero.start, dressed = file(data.hero.outfit.body, data.hero.outfit.name);
		hero = new Hero(layer, dressed, clips[data.hero.outfit.body], start[0], start[1], start[2]);
		hero.unhurt = scripted;
		hero.trailed = App.getOptionInt("trail", measured ? 0 : 1) == 1;
		final meshes = [for (o in data.outfits) file(o.body, o.name)];
		final blob = App.hasOption("shadows") && App.getOption("shadows") == "blob";
		for (i in 0...count) {
			final one = data.monsters[i % data.monsters.length], body = data.outfits[one.outfit].body;
			final monster = new Monster(layer, meshes[one.outfit], clips[body], body, monsters, i, most > 0 ? spots[i] : one.feet);
			monster.body.setMaskTint(Data.color(one.tint));
			if (blob)
				monster.body.setShadowShape(ShadowShape.BLOB);
			monsters.push(monster);
		}
		outfits = meshes;
		heroes = dressed;
		final look = data.burst;
		burst = Emitter3d.create();
		burst.setParent(layer);
		burst.setSeed(look.seed);
		burst.setMax(look.count * data.monsters.length);
		burst.setLife(look.life[0], look.life[1]);
		burst.setColor(Data.color(look.color_start), Data.color(look.color_end));
		burst.setSize(look.size_start, look.size_end, 0);
		burst.setGravity(0, -look.gravity, 0);
		final speed = (look.speed[0] + look.speed[1]) / 2;
		burst.setVelocity(0, speed, 0, SPREAD, (look.speed[1] - speed) / speed);
		burst.setAlphaMode(AlphaMode.OPAQUE, 0.5);
		final follow:Follow = camera;
		follow.setTarget(hero.actor);
		follow.setMode(FollowMode.FIXED);
		final zoom = Math.max(0.25, App.getOptionFloat("zoom", 1));
		follow.setOffset(-UP_X * 7 / zoom, 10 / zoom, -UP_Z * 7 / zoom);
		follow.setSmoothing(0);
		Probe.setValue("m2.ready", 0);
	}

	// An outfit's skin is where its base color's alpha is 1: the part each monster's own tint colors.
	static function maskSkin(mesh:Mesh) {
		final material = mesh.getMaterial(0);
		material.setTexture("tint_mask_texture", material.getTexture("base_color_texture"));
		material.setInt("tint_mask_channel", 3);
		Resource.release(mesh);
	}

	// Draws a character's front faces alone; the files' materials are double-sided.
	static function oneSided(mesh:Mesh)
		for (i in 0...mesh.getMaterialCount())
			mesh.getMaterial(i).setDoubleSided(false);

	static function file(body:String, name:String):Mesh
		return Mesh.create('models/universal/$body/$name.glb');

	static function isLoaded():Bool {
		if (!room.isReady() || !hero.isLoaded())
			return false;
		for (monster in monsters)
			if (!monster.isLoaded())
				return false;
		return true;
	}

	static function tick() {
		if (!ready)
			return;
		if (most > 0) {
			for (monster in monsters)
				if (monster.actor.isEnabled())
					monster.march();
			return;
		}
		final delta = Loop.getTickDeltaTime();
		final swing = data.hero.swing;
		control(delta);
		if (hero.striking) {
			slashes++;
			for (monster in monsters)
				if (monster.isAlive() && hero.reaches(monster, hero.facing, swing.reach, swing.arc_degrees) && monster.harm(swing.damage))
					burst.burstAt(data.burst.count, monster.x, monster.y - Walker.HEIGHT / 2 + data.burst.height, monster.z);
		}
		for (monster in monsters)
			monster.tick(room, hero, delta);
	}

	static function frame() {
		if (!ready && isLoaded()) {
			ready = true;
			hero.start();
			if (most == 0) {
				// The pack goes around the hero, which the keys move, not the crowd.
				final agent:NavAgent = hero.actor;
				agent.add(room.nav);
				agent.setSteered(false);
			}
			if (App.getOptionInt("sided", 1) == 1) {
				oneSided(heroes);
				for (i in 0...outfits.length)
					if (data.outfits[i].body != OPEN.body || data.outfits[i].name != OPEN.name)
						oneSided(outfits[i]);
			}
			for (mesh in outfits)
				maskSkin(mesh);
			Resource.release(heroes);
			for (monster in monsters)
				monster.start();
			if (most > 0)
				crowd = new Crowd(monsters, App.hasOption("machine") ? App.getOption("machine") : "desk");
			Probe.setValue("m2.ready", 1);
		}
		if (ready) {
			final started = haxe.Timer.stamp();
			hero.show(Loop.getFrameDeltaTime());
			if (measurement != null) {
				measurement.posed(haxe.Timer.stamp() - started);
				var alive = 0;
				for (monster in monsters)
					if (monster.isAlive())
						alive++;
				measurement.living(alive);
			} else
				report();
		}
		layer.draw();
		if (ready && measurement == null) {
			Draw.rectangle(20, 680, 300, 20, Color.make(40, 20, 20, 255));
			Draw.rectangle(20, 680, 300 * hero.health / data.hero.health, 20, Color.make(200, 40, 40, 255));
		}
		// The timed frames are the fight's: the warm-up starts once everything is loaded.
		if (ready && measurement != null && measurement.record(++frames) || crowd != null && crowd.record())
			App.quit();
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
		Mouse.getPosition(mouse);
		camera.screenToOrigin(mouse.x, mouse.y, from);
		camera.screenToDirection(mouse.x, mouse.y, along);
		final aimed = (layer : Collider).castRay(from.x, from.y, from.z, along.x, along.y, along.z, 200, Room.SOLID, rayActors, rayHits) > 0;
		hero.tick(mx, mz, aimed ? rayHits[0] : hero.x + mx, aimed ? rayHits[2] : hero.z + mz,
			Mouse.isPressed(MouseButton.LEFT) || Mouse.isPressed(MouseButton.RIGHT) || Keyboard.isPressed(KeyboardKey.SPACE),
			Mouse.isDown(MouseButton.LEFT) || Mouse.isDown(MouseButton.RIGHT) || Keyboard.isDown(KeyboardKey.SPACE), holding, delta);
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
		Probe.setValue("m2.attacks", attacks);
		Probe.setValue("m2.landed", landed);
		Probe.setValue("m2.slashes", slashes);
		if (App.getOptionInt("feet", 0) == 1)
			hero.log();
		Probe.setValue("m2.deaths", deaths);
		Probe.setValue("m2.alive", alive);
		var chasing = 0, attacking = 0, close = 0, out = 0;
		for (i in 0...monsters.length) {
			final a = monsters[i];
			if (a.doing == CHASING)
				chasing++;
			else if (a.doing == ATTACKING)
				attacking++;
			if (Math.abs(a.x) > 15 || a.z < -10.5 || a.z > 10.6 || a.y < 0.5)
				out++;
			for (j in i + 1...monsters.length) {
				final b = monsters[j], dx = a.x - b.x, dz = a.z - b.z;
				if (dx * dx + dz * dz < 4 * Walker.RADIUS * Walker.RADIUS && Math.abs(a.y - b.y) < Walker.HEIGHT)
					close++;
			}
		}
		Probe.setValue("m2.chasing", chasing);
		Probe.setValue("m2.attacking", attacking);
		Probe.setValue("m2.close", close);
		Probe.setValue("m2.out", out);
	}
}
