import wgf.*;

/**
	The ARPG suite's M2 on libwgf, a pack fight (docs/SPEC.md): 50 monsters find the hero through the room. In progress: they chase and
	attack, but don't go around one another, and nothing is hurt yet.

	WASD moves the hero relative to the camera, facing the cursor; the right button or Space attacks.

	Options (`--name=value` natively, `?name=value` in a page): `script=1` runs the hero in M1's circle; `measure=1` does too, times 600
	frames, prints the suite's measurement line (docs/MEASUREMENTS.md) and quits, `machine` naming the machine; `monsters` is how many
	(50); `shadows=blob` casts each monster's shadow as an ellipse.

	Probes: m2.ready, m2.chasing, m2.attacking, m2.attacks (the attacks begun so far), m2.close (the pairs of monsters whose capsules overlap), m2.out (the monsters outside the
	room's walls or under its floor).
**/
class Main {
	static final UP_X = -Math.sin(Math.PI / 4);
	static final UP_Z = -Math.cos(Math.PI / 4);
	static inline final SCRIPT_TURN = 0.9;
	static final OUTFITS = [
		{pack: "female", name: "Medieval"},
		{pack: "male", name: "Farmer"},
		{pack: "female", name: "Punk"},
		{pack: "male", name: "King"},
		{pack: "female", name: "Witch"},
		{pack: "male", name: "Swat"}
	];

	static var layer:Layer3d;
	static var camera:Camera3d;
	static var room:Room;
	static var hero:Hero;
	static final monsters:Array<Monster> = [];
	static var ready = false;
	static var scripted = false;
	static var seconds = 0.0;
	static var ticks = 0;
	static var frames = 0;
	static var measurement:Null<Measurement> = null;

	static final mouse = new Vec2();
	static final from = new Vec3();
	static final along = new Vec3();
	static final rayActors:Array<Actor> = [0];
	static final rayHits:Array<Float> = [for (_ in 0...7) 0.0];

	static function main() {
		Window.setTitle("libwgf: ARPG M2");
		Window.setResizable(true);
		Window.setFlags(WindowFlag.MSAA);
		Presentation.set(PresentationMode.EXPAND, 1280, 720);
		Runtime.run(init, tick, frame, null);
	}

	static function init() {
		App.enableGltf();
		App.enableShadows();
		App.enableArcade3d();
		Asset.setHost("assets");
		final measured = App.getOptionInt("measure", 0) == 1;
		final count = App.getOptionInt("monsters", 50);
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
		sun.setShadowCasting(true);
		sun.setShadowDistance(30);
		sun.setShadowMapSize(2048);
		sun.setParent(layer);
		layer.setAmbient(Color.make(128, 144, 176, 255), 0.5);

		room = new Room(layer);
		final female = Mesh.create("models/female/Animations.glb"), male = Mesh.create("models/male/Animations.glb");
		hero = new Hero(layer, outfit("female", "Adventurer", ["Backpack"], ["models/female/Sword.glb"]), female, 0, 0, -0.3);
		final meshes = [for (o in OUTFITS) outfit(o.pack, o.name, [], [])];
		final blob = App.hasOption("shadows") && App.getOption("shadows") == "blob";
		for (i in 0...count) {
			// Two in three on the raised floor, rows of 15; the rest along the lower floor's near wall, rows of 14.
			final raised = i % 3 != 2;
			final n = raised ? i - Std.int(i / 3) : Std.int(i / 3);
			final across = raised ? 15 : 14, row = Std.int(n / across), column = n % across;
			final x = (column - (across - 1) / 2) * 1.9;
			final kind = i % OUTFITS.length;
			final monster = new Monster(layer, meshes[kind], OUTFITS[kind].pack == "male" ? male : female, i, x, raised ? 3 : 0,
				raised ? -9.6 + row * 1.2 % 4 : 9.6 - row * 1.2 % 3);
			if (blob)
				monster.body.setShadowShape(ShadowShape.BLOB);
			monsters.push(monster);
		}
		for (mesh in meshes)
			Resource.release(mesh);
		final follow:Follow = camera;
		follow.setTarget(hero.actor);
		follow.setMode(FollowMode.FIXED);
		follow.setOffset(-UP_X * 7, 10, -UP_Z * 7);
		follow.setSmoothing(0);
		Probe.setValue("m2.ready", 0);
	}

	// An outfit's pieces merged on its body's skeleton, one mesh every monster in it shares.
	static function outfit(pack:String, name:String, more:Array<String>, files:Array<String>):Mesh {
		final meshes = [for (part in ["Body", "Feet", "Head", "Legs"].concat(more)) Mesh.create('models/$pack/$name/${name}_$part.glb')];
		for (file in files)
			meshes.push(Mesh.create(file));
		return Mesh.createMerged(meshes, meshes[0]);
	}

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
		ticks++;
		final delta = Loop.getTickDeltaTime();
		for (monster in monsters)
			monster.tick(room.nav, hero, ticks, delta);
	}

	static function frame() {
		if (!ready && isLoaded()) {
			ready = true;
			hero.start();
			for (monster in monsters)
				monster.start();
			Probe.setValue("m2.ready", 1);
		}
		if (ready) {
			control(Loop.getFrameDeltaTime());
			final started = haxe.Timer.stamp();
			hero.pose();
			if (measurement != null)
				measurement.posed(haxe.Timer.stamp() - started);
			else
				report();
		}
		layer.draw();
		// The timed frames are the fight's: the warm-up starts once everything is loaded.
		if (ready && measurement != null && measurement.record(++frames))
			App.quit();
	}

	static function control(delta:Float) {
		if (scripted) {
			// M1's scripted run: a circle at run speed, the aim circling the hero faster, a slash every 1.2 seconds.
			final before = seconds;
			seconds += delta;
			final heading = seconds * SCRIPT_TURN, around = seconds * 1.7;
			hero.update(Math.cos(heading), Math.sin(heading), hero.x + Math.cos(around) * 4, hero.z + Math.sin(around) * 4,
				Std.int(seconds / 1.2) != Std.int(before / 1.2), delta);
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
		Mouse.getPosition(mouse);
		camera.screenToOrigin(mouse.x, mouse.y, from);
		camera.screenToDirection(mouse.x, mouse.y, along);
		final aimed = (layer : Collider).castRay(from.x, from.y, from.z, along.x, along.y, along.z, 200, Room.SOLID, rayActors, rayHits) > 0;
		hero.update(mx, mz, aimed ? rayHits[0] : hero.x + mx, aimed ? rayHits[2] : hero.z + mz,
			Mouse.isPressed(MouseButton.RIGHT) || Keyboard.isPressed(KeyboardKey.SPACE), delta);
	}

	static var attacks = 0;

	static function report() {
		attacks = 0;
		for (monster in monsters)
			attacks += monster.attacks;
		Probe.setValue("m2.attacks", attacks);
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
