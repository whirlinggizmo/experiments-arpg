import Floor.Lying;
import Label.Labels;
import Things.Thing;
import wgf.*;

/**
	The ARPG suite's M5 on libwgf, loot (docs/SPEC.md): M4's hall and fight, whose dead drop what assets/items.json has, which the hero picks up,
	keeps and wears.

	WASD moves the hero relative to the camera, facing the cursor; a mouse button or Space attacks, again and again while held. Shift held,
	the hero stands where it is, and attacks in place. A click on what lies on the floor, or on its label, sends the hero to it, to pick it up. I or Tab
	opens the inventory, where items are dragged, and a right click wears or drinks one. L hides the labels.
	Escape stops the game, for its menu with the graphics settings.
	1, 2 and 3 use the skill bar's skills toward the mouse, and the right button the one used last. With a bow the left button shoots.

	Options (`--name=value` natively, `?name=value` in a page): `script=1` plays the hero as the timed run does; `measure=1` does too, times 600
	frames, prints the suite's measurement line (docs/MEASUREMENTS.md) and quits, `machine` naming the machine; `monsters` is how many
	of the file's places are filled (50); `feet=1` logs where the hero's
	toes are each frame; `zoom` brings the camera closer; `trail=0` leaves out the sword's trail, which a timed run does, and `trail=1` has it there too;
	`selflight` is the strength of the hero's own light (1); `blood_color` (rrggbb) and `blood_roughness` try other blood; `bloodied` (1 to 7) has every zombie as bloody as that from the start; `smoke=0`, `dust=0` and `marker=0` leave out the torches' smoke, the dead's dust, and the marker under the hero;
	`loot` scatters that many items around the hero at the start; `lay` puts the items it names, by commas, by the hero; `carry` has the hero carry those it names; `labels=0` starts with the labels hidden; `bag=1` starts with the inventory open, and makes a timed run the second one (docs/SPEC.md);
	`seed` has chance go the same way in each run;
	`hx` and `hz` start the hero at another place;
	`quality` is the picture's level: one of assets/graphics.json's, recommended or custom, and each setting has an option of its own (Quality).

	Probes: m5.ready (1 once the hall is seen, and waits for a click or a key, but in a run that plays itself), m5.chasing, m5.attacking, m5.alive, m5.attacks, m5.landed, m5.deaths (the attacks
	begun, the blows that hit, and the deaths so far), m5.slashes (the hero's strokes that reached their hit), m5.close (the pairs of monsters whose capsules overlap), m5.out (the monsters outside the
	room's walls or under its floor), m5.lying (what is on the floor), m5.labels (those on the screen), m5.overlaps (the pairs of them that cover each other), m5.picked
	(what was picked up), m5.held (the items in the grid), m5.gold m5.armor (of what is worn), m5.casts (the skills begun), m5.shots (what flies or burns)
	m5.mana m5.harmed (the damage done to monsters) and m5.changes (what became of the chest and the vases, counted), m5.paused and m5.quality (the graphics level's name).
**/
class Main {
	static final UP_X = -Math.sin(Math.PI / 4);
	static final UP_Z = -Math.cos(Math.PI / 4);
	static final data = Data.shared;

	static var wardrobe:Wardrobe;
	static var layer:Layer3d;
	static var camera:Camera3d;
	static var room:Room;
	static var lights:Lights;
	static var flames:Flames;
	static var blood:Blood;
	static var gore:Gore;
	static var smoke:Smoke;
	static var marker:Null<Marker> = null;
	static var hero:Fighter;
	static final pack = new Pack();
	static var floor:Floor;
	static var labels:Labels;
	static var font:Font;
	static var labelled = true;
	static final KEYS = [KeyboardKey.KEY_1, KeyboardKey.KEY_2, KeyboardKey.KEY_3, KeyboardKey.KEY_4];
	static var bag:Bag;
	static var shots:Shots;
	static var things:Things;
	static final menu = new Menu(apply);
	// The skill of the bar that the right button uses, and where one for the ground would land.
	static var chosen = 0;
	static var circle:Model;
	// What the mouse is over in this frame.
	static var pointed:Null<Lying> = null;
	static var thing:Null<Thing> = null;
	static var aimed:Null<Zombie> = null;
	// What is outlined.
	static var lit:Null<Lying> = null;
	static var litThing:Null<Thing> = null;
	static var litZombie:Null<Zombie> = null;
	// What the hero goes to pick up or to use, its way there, and how many it has picked up.
	static var wanted:Null<Lying> = null;
	static var used:Null<Thing> = null;
	static var route:Null<Route> = null;
	// The direction of the keys that were held as it was sent there: they don't call the walk off, until they change.
	static var heldX = 0.0;
	static var heldZ = 0.0;
	static var picked = 0;
	// The seconds a notice is still shown.
	static var noticed = 0.0;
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
	static var shownAt = 0.0;
	static final cover = new Cover();
	static var scripted = false;
	static var seconds = 0.0;
	static var heading = 0.0;
	static var slashes = 0;
	// The damage done to monsters so far.
	static var harmed = 0.0;
	static var frames = 0;
	static var spray:Spray;
	static var measurement:Null<Measurement> = null;

	/**
		The frames behind the cover that draw what libwgf doesn't count among the shaders it waits for: the application's own, the particles', the
		trails' and the outlines'. The cover stays until the rest are built too.
	**/
	static inline final SAMPLED = 5;

	// How far from the hero `loot` lays items out.
	static inline final SPREAD = 5.0;
	// The items a timed run lays out, about which place, and how far from it (docs/SPEC.md): so that all are on the screen wherever the hero goes.
	static inline final TIMED_ITEMS = 200;
	static inline final TIMED_X = -0.75;
	static inline final TIMED_Z = 1.75;
	static inline final TIMED_SPREAD = 1.0;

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
		Window.setTitle("libwgf: ARPG M5");
		Window.setResizable(true);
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
		scripted = measured || Quality.trying != null || App.getOptionInt("script", 0) == 1;
		// Chance is the same in every run that plays itself.
		if (scripted || App.hasOption("seed"))
			Rng.GLOBAL.setSeed(App.getOptionInt("seed", 1));
		if (measured)
			measurement = new Measurement("M5", App.hasOption("machine") ? App.getOption("machine") : "desk", {monsters: count}, Quality.named());
		Debug.setFpsVisible(!measured);
		Render.setClearColor(Data.color(Keep.shared.background));

		layer = Layer3d.create();
		camera = Camera3d.create();
		camera.setFov(0.87);
		camera.setClip(0.3, 120);
		layer.setCamera(camera);
		layer.setTonemap(Layer3dTonemap.NEUTRAL, Keep.shared.exposure);
		// Options replace the look's numbers, to try others.
		glow();
		final bloom = Keep.shared.bloom, grading = Keep.shared.grading;
		layer.setBloomThreshold(App.getOptionFloat("bloom_threshold", bloom.threshold));
		layer.setBloomRadius(App.getOptionFloat("bloom_radius", bloom.radius));
		layer.setContrast(App.getOptionFloat("contrast", grading.contrast));
		layer.setSaturation(App.getOptionFloat("saturation", grading.saturation));
		layer.setColorFilter(Data.color(App.hasOption("filter") ? "#" + App.getOption("filter") : grading.filter));
		final ambient = Keep.shared.ambient;
		layer.setAmbient(Data.color(ambient.color), ambient.intensity * App.getOptionFloat("ambient", 1));
		lights = new Lights(layer, App.getOptionFloat("selflight", 1));
		flames = new Flames(layer);
		smoke = new Smoke(layer, flames.torches);
		blood = new Blood(layer);
		spray = new Spray(layer);
		gore = new Gore(blood.roughness, blood.color);

		Table.load();
		font = Font.create("JetBrainsMono.ttf");
		Loads.add("JetBrainsMono.ttf", font);
		floor = new Floor(layer);
		things = new Things(layer, floor);
		room = new Room(layer);
		final clips = ["female" => file("female", "Animations"), "male" => file("male", "Animations")];
		final start = Horde.shared.hero_start;
		hero = new Fighter(layer, pack, model -> {
			Quality.dress(model, "self");
			model.setDecalLayer(Blood.BODIES);
		}, App.getOptionFloat("hx", start[0]), start[1], App.getOptionFloat("hz", start[2]));
		hero.unhurt = scripted;
		shots = new Shots(layer, monsters, things, hurt);
		hero.launch = (skill, x, z) -> shots.launch(skill, hero, x, z);
		circle = ring();
		bag = new Bag(pack, item -> floor.drop(item, 0, hero.x, hero.z), item -> hero.drink(item));
		labels = new Labels(!measured);
		labelled = App.getOptionInt("labels", 1) == 1;
		bag.open = App.getOptionInt("bag", 0) == 1;
		if (App.getOptionInt("marker", 1) == 1)
			marker = new Marker(hero);
		hero.trailed = App.getOptionInt("trail", measured ? 0 : 1) == 1;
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
		final follow:Follow = camera;
		follow.setTarget(hero.actor);
		follow.setMode(FollowMode.FIXED);
		final zoom = Math.max(0.25, App.getOptionFloat("zoom", 1));
		follow.setOffset(-UP_X * 7 / zoom, 10 / zoom, -UP_Z * 7 / zoom);
		follow.setSmoothing(0);
		// The fight and its physics wait until it is PLAYING. What moves by itself, as the flames and the idle poses, goes on.
		Loop.setTimeScale(0);
		Probe.setValue("m5.ready", 0);
	}

	static function glow() {
		Render.set3dScale(Quality.number("scale"));
		Render.set3dMsaaSamples(Quality.number("msaa") > 0 ? 4 : 1);
		layer.setBloom(Quality.text("bloom") == "on" ? App.getOptionFloat("bloom_strength", Keep.shared.bloom.strength) : 0);
	}

	// Draws everything by the settings as they are now.
	static function apply() {
		glow();
		lights.apply();
		room.apply();
		things.apply();
		floor.apply();
		blood.apply();
		hero.apply();
		final other = wardrobe.change(Quality.text("detail"));
		for (zombie in zombies) {
			Quality.dress(zombie.body, "others");
			if (other)
				zombie.refit();
		}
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
		final delta = Loop.getTickDeltaTime();
		final swing = data.hero.swing;
		control(delta);
		if (hero.blow > 0) {
			slashes++;
			for (i => monster in monsters)
				if (monster.isAlive() && hero.reaches(monster, hero.facing, swing.reach, swing.arc_degrees)) {
					hurt(i, hero.damage() * hero.blow, hero.x, hero.z);
				}
		}
		if (hero.blow > 0)
			things.strike(hero.x, hero.z, swing.reach, hero.facing, swing.arc_degrees);
		shots.tick(delta);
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

	// Harms a monster from a side, with its blood and what it drops.
	static function hurt(i:Int, damage:Float, fromX:Float, fromZ:Float) {
		harmed += damage;
		final monster = monsters[i], foot = monster.y - Walker.HEIGHT / 2;
		if (monster.harm(damage)) {
			spray.burst(monster.x, foot, monster.z, fromX, fromZ);
			blood.pool(monster.x, foot, monster.z);
			// A timed run has the labels it began with.
			if (measurement == null)
				floor.roll("monster", monster.x, monster.z);
		} else
			blood.splash(monster.x, foot, monster.z, fromX, fromZ);
		gore.strike(monster, i, fromX, fromZ);
	}

	// Goes from loading to the fight, each step by what has happened.
	static function advance() {
		if (stage == LOADING && Loads.getFailed().length > 0 && Loads.isSettled())
			stage = FAILED;
		if (stage == LOADING && isLoaded()) {
			font.setDefault();
			prepare();
			stage = WARMING;
			if (hero.trailed) {
				streak = Trail3d.create();
				streak.setParent(layer);
				streak.setEdge(0, 0, 0, 0, 1, 0);
				streak.setLife(1);
				streak.setEmitting(true);
			}
		} else if (stage == WARMING && ++warmed > SAMPLED && Render.getWaitingCount() == 0) {
			stage = WAITING;
			Warm.end(hero, zombies[0], shots);
			if (streak != null)
				streak.destroy(ActorDestroy.DESTROY_CHILDREN);
			streak = null;
			Probe.setValue("m5.ready", 1);
			Log.message(LogLevel.INFO, 'ready after ${Math.round((haxe.Timer.stamp() - opened) * 1000)} ms');
		}
		// A run that plays itself doesn't wait.
		if (stage == WAITING && (scripted || isStarted())) {
			stage = PLAYING;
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
		room.start();
		things.start();
		hero.actor.setSolidMask(Room.SOLID | Things.SOLID);
		for (i => zombie in zombies) {
			zombie.start();
			zombie.actor.setSolidMask(Room.SOLID | Things.SOLID);
			gore.dress(zombie.body, zombie.skin);
			gore.begin(zombie, i);
		}
		scatter();
		lights.bake();
	}

	// Lays out what the options ask for.
	static function scatter() {
		if (App.hasOption("carry"))
			for (id in App.getOption("carry").split(","))
				if (!Table.shared.items.exists(id) || !pack.add({id: id, rarity: Table.shared.items[id].rarity ?? "common"}))
					Log.message(LogLevel.ERROR, 'carry: there is no item $id, or no place for it');
		if (App.hasOption("lay"))
			for (id in App.getOption("lay").split(","))
				if (id == "gold")
					floor.drop(null, 37, hero.x, hero.z);
				else if (Table.shared.items.exists(id))
					floor.drop({id: id, rarity: Table.shared.items[id].rarity ?? "common"}, 0, hero.x, hero.z);
				else
					Log.message(LogLevel.ERROR, 'lay: there is no item $id');
		final all = Table.names(Table.shared.items), rarities = Table.names(Table.shared.rarities), count = App.getOptionInt("loot", measurement != null ? TIMED_ITEMS : 0);
		final timed = measurement != null;
		// The second timed run's inventory: each item in turn, where it fits.
		if (timed && bag.open) {
			for (id in all)
				pack.add({id: id, rarity: Table.shared.items[id].rarity ?? "common"});
			measurement.mark("bag");
		}
		for (i in 0...count) {
			final angle = i * 2.399963, far = (timed ? TIMED_SPREAD : SPREAD) * Math.sqrt((i + 0.5) / count);
			final x = (timed ? TIMED_X : hero.x) + Math.cos(angle) * far, z = (timed ? TIMED_Z : hero.z) + Math.sin(angle) * far;
			floor.drop({id: all[i % all.length], rarity: rarities[i % rarities.length]}, 0, x, z, timed);
		}
	}

	// Finds what the mouse is over, and outlines it: a label first, then what lies on the floor, then a monster.
	static function point() {
		Mouse.getPosition(mouse);
		// A timed run ignores the mouse.
		if (measurement != null)
			mouse.set(-1e6, -1e6);
		if (Keyboard.isPressed(KeyboardKey.L))
			labelled = !labelled;
		if (Keyboard.isPressed(KeyboardKey.I) || Keyboard.isPressed(KeyboardKey.TAB))
			bag.toggle();
		if (bag.follow(mouse.x, mouse.y))
			pressing = true;
		look();
		if (measurement != null && bag.open)
			pointed = nearest();
		if (lit != pointed) {
			// One that was picked up is gone with its model.
			if (lit != null && floor.all.contains(lit))
				lit.model.setOutline(Outline.NONE);
			if (pointed != null)
				outline(pointed.model, pointed.label.color);
			lit = pointed;
		}
		if (litThing != null && litThing != thing)
			litThing.model.setOutline(Outline.NONE);
		litThing = thing;
		if (thing != null)
			outline(thing.model, Color.WHITE);
		// Each frame, as a monster's model is another one once it changes a part.
		if (litZombie != null && litZombie != aimed)
			litZombie.body.setOutline(Outline.NONE);
		litZombie = aimed;
		if (aimed != null)
			outline(aimed.body, Color.make(255, 60, 48, 255));
	}

	// Finds what the mouse is over.
	static function look() {
		pointed = null;
		thing = null;
		aimed = null;
		if (!bag.has(mouse.x, mouse.y) && bag.hand == null && !scripted) {
			final label = labelled ? labels.find(mouse.x, mouse.y) : null;
			camera.screenToOrigin(mouse.x, mouse.y, from);
			camera.screenToDirection(mouse.x, mouse.y, along);
			if (label != null) {
				pointed = Lambda.find(floor.all, one -> one.label == label);
				thing = Lambda.find(things.all, one -> one.label == label);
			} else {
				pointed = floor.point(from, along);
				if (pointed == null)
					aimed = under();
				if (pointed == null && aimed == null)
					thing = things.point(from, along);
			}
		}
	}

	// The item nearest to the hero, the first of two as near, which the second timed run outlines.
	static function nearest():Null<Lying> {
		var found:Null<Lying> = null, best = Math.POSITIVE_INFINITY;
		for (one in floor.all) {
			final far = (one.x - hero.x) * (one.x - hero.x) + (one.z - hero.z) * (one.z - hero.z);
			if (far < best) {
				best = far;
				found = one;
			}
		}
		return found;
	}

	static function outline(model:Model, color:Int) {
		model.setOutlineColor(color);
		model.setOutline(Outline.VISIBLE);
	}

	// Returns the living zombie nearest the camera whose capsule the mouse's ray meets, or null.
	static function under():Null<Zombie> {
		var found:Null<Zombie> = null, best = Math.POSITIVE_INFINITY;
		final flat = along.x * along.x + along.z * along.z;
		for (zombie in zombies) {
			if (!zombie.isAlive())
				continue;
			// Where the ray passes nearest to its upright middle line, seen from above, and how high it is there.
			final t = ((zombie.x - from.x) * along.x + (zombie.z - from.z) * along.z) / flat;
			final dx = from.x + along.x * t - zombie.x, dz = from.z + along.z * t - zombie.z, high = from.y + along.y * t - zombie.y;
			if (t > 0 && t < best && dx * dx + dz * dz < Walker.RADIUS * Walker.RADIUS && Math.abs(high) < Walker.HEIGHT / 2) {
				best = t;
				found = zombie;
			}
		}
		return found;
	}

	// Takes a thing from the floor. An item that doesn't fit stays there.
	static function pickUp(one:Lying) {
		if (one.item == null)
			pack.gold += one.gold;
		else if (!pack.add(one.item)) {
			noticed = 2;
			return;
		}
		picked++;
		floor.remove(one);
	}

	// The circle on the floor where a skill for the ground would land.
	static function ring():Model {
		final mesh = Mesh.createPlane(2, 2, 1), model = Model.create(mesh), material = Material.create(MaterialShading.UNLIT);
		final texture = Loads.texture("keep/Marker_Ring.png");
		Resource.release(mesh);
		material.setTexture("base_color_texture", texture);
		material.setAlphaMode(AlphaMode.BLEND, 0);
		Resource.release(texture);
		model.setMaterial(-1, material);
		Resource.release(material);
		model.setTint(Color.make(255, 150, 80, 230));
		model.setShadowCasting(false);
		model.setParent(layer);
		model.setVisible(false);
		return model;
	}

	static function showCircle() {
		final skill = Table.shared.skills[Table.shared.bar[chosen]];
		final shows = stage == PLAYING && !scripted && skill.aim == "ground" && hero.canPay(skill) && !bag.has(mouse.x, mouse.y);
		circle.setVisible(shows);
		if (!shows)
			return;
		final to = aim(), dx = to.x - hero.x, dz = to.z - hero.z, far = Math.max(1e-6, Math.sqrt(dx * dx + dz * dz)), part = Math.min(1, skill.range / far);
		final radius = Table.shared.launches[skill.launches].lands.radius;
		circle.setPosition(hero.x + dx * part, 0.03, hero.z + dz * part);
		circle.setScale(radius, 1, radius);
	}

	// Returns where the mouse points in the hall: at the monster it is over, or on what is solid.
	static function aim():{x:Float, z:Float} {
		if (aimed != null)
			return {x: aimed.x, z: aimed.z};
		Mouse.getPosition(mouse);
		camera.screenToOrigin(mouse.x, mouse.y, from);
		camera.screenToDirection(mouse.x, mouse.y, along);
		final met = (layer : Collider).castRay(from.x, from.y, from.z, along.x, along.y, along.z, 200, Room.SOLID, rayActors, rayHits) > 0;
		return met ? {x: rayHits[0], z: rayHits[2]} : {x: hero.x + Math.sin(hero.facing), z: hero.z + Math.cos(hero.facing)};
	}

	static function stay() {
		wanted = null;
		used = null;
		route = null;
	}

	static function frame() {
		advance();
		if (stage == PLAYING) {
			if (!menu.open)
				point();
			// Escape puts the inventory away first. The menu closes itself by it.
			if (Keyboard.isPressed(KeyboardKey.ESCAPE) && !menu.open && !scripted) {
				if (bag.open)
					bag.toggle();
				else {
					menu.toggle();
					pressing = true;
				}
			}
		}
		final ready = stage == WAITING || stage == PLAYING || stage == WARMING;
		if (streak != null)
			streak.setPosition(hero.x + warmed * 0.1, hero.y, hero.z);
		if (stage == WARMING)
			Warm.step(warmed, layer, hero, zombies[0], shots);
		if (stage == WAITING)
			waited += Loop.getFrameDeltaTime();
		if (ready) {
			final started = haxe.Timer.stamp();
			// Behind the menu nothing moves. The lights and the models go by the settings, which it changes.
			floor.refit();
			if (menu.open)
				for (zombie in zombies)
					zombie.redress();
			if (!menu.open)
				shownAt = waited + (stage == PLAYING ? (ticks + Loop.getTickFraction()) * Loop.getTickDeltaTime() : 0);
			lights.show(shownAt, hero.x, hero.z, monsters);
			if (!menu.open)
				showHall(Loop.getFrameDeltaTime());
			labels.begin();
			if (labelled) {
				for (one in things.all)
					if (one.after("use") != null)
						labels.add(one.label, one.x, one.height + 0.15, one.z, false);
				for (one in floor.all)
					labels.add(one.label, one.x, Labels.OVER, one.z, true);
				labels.arrange(camera);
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
				final whole = labels.countWhole();
				measurement.counted("labels", whole);
				measurement.lowest("labels_least", whole);
				measurement.counted("decals", blood.countShown());
				measurement.peaked("shadow_mb", lights.measureShadows());
			} else if (measurement == null)
				report();
		}
		if (ready)
			layer.draw();
		// Once, behind the cover, which hides how long it takes.
		if (stage == WARMING && warmed == 1)
			Pictures.make();
		if (stage == PLAYING) {
			labels.draw(pointed != null ? pointed.label : thing != null ? thing.label : null);
			Hud.draw(hero, chosen);
			if (noticed > 0)
				Hud.notice("No room in the inventory");
			bag.draw();
			menu.draw();
		}
		if (stage != PLAYING || measurement == null)
			cover.draw(stage, Loop.getFrameDeltaTime());
		// The timed frames are the fight's: the warm-up starts once everything is loaded.
		if (stage == PLAYING && measurement != null && measurement.record(++frames))
			App.quit();
		if (stage == PLAYING && Quality.trying != null && Quality.timed())
			App.quit();
	}

	// Goes on for a frame with what moves by frames.
	static function showHall(delta:Float) {
		hero.show(delta);
		(camera : Actor).getWorldPosition(from);
		room.show(delta, from, hero.x, hero.y, hero.z);
		if (marker != null)
			marker.show(delta);
		blood.show(delta);
		smoke.show(hero.x, hero.z, room);
		shots.show(Loop.getTickFraction());
		showCircle();
		things.show(stage == PLAYING ? delta : 0);
		floor.show(stage == PLAYING ? delta : 0);
		flames.show(delta, hero.x, hero.z, room);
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
		if (wanted != null && !floor.all.contains(wanted))
			stay();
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
		// The weapon's own attack is on the left button and Space, the chosen skill on the right one.
		final strikes = Mouse.isPressed(MouseButton.LEFT) || Keyboard.isPressed(KeyboardKey.SPACE);
		final striking = Mouse.isDown(MouseButton.LEFT) || Keyboard.isDown(KeyboardKey.SPACE);
		// The press that started the fight, whose edge its first tick may have.
		if (!held && !pressed)
			pressing = false;
		Mouse.getPosition(mouse);
		// A finger wasn't over anything in the frame before it landed.
		if (pressed)
			look();
		// The tick has a press before the frame that gives it to the inventory.
		if (pressed && !Keyboard.isPressed(KeyboardKey.SPACE) && (bag.hand != null || bag.has(mouse.x, mouse.y)))
			pressing = true;
		noticed -= delta;
		// On the way there, a left press on the floor is one more for the same thing, which the view has moved from under the mouse.
		if (Mouse.isPressed(MouseButton.LEFT) && route != null && pointed == null && thing == null && aimed == null)
			pressing = true;
		// A press on what lies there sends the hero to it, and isn't a stroke. What the player does next calls it off.
		if (pressed && !pressing) {
			stay();
			if (pointed != null && Mouse.isPressed(MouseButton.LEFT)) {
				pressing = true;
				wanted = pointed;
				route = new Route(room.nav, hero, wanted.x, wanted.z, Table.shared.play.reach);
			} else if (thing != null && Mouse.isPressed(MouseButton.LEFT)) {
				pressing = true;
				used = thing;
				route = new Route(room.nav, hero, used.x, used.z, Table.shared.play.reach + used.radius);
			}
			heldX = mx;
			heldZ = mz;
		}
		if (length > 0 && (mx != heldX || mz != heldZ) || holding)
			stay();
		if (length == 0)
			heldX = heldZ = 0;
		final to = aim(), kind = pack.kind(), own = kind == null ? null : Table.shared.skills[Table.shared.weapon_kinds[kind].attack];
		if (own != null && own.launches != null && !pressing && striking)
			hero.use(own, to.x, to.z);
		if (!pressing && Mouse.isDown(MouseButton.RIGHT))
			hero.use(Table.shared.skills[Table.shared.bar[chosen]], to.x, to.z);
		for (i in 0...Table.shared.bar.length)
			if (Keyboard.isPressed(KEYS[i])) {
				chosen = i;
				stay();
				hero.use(Table.shared.skills[Table.shared.bar[i]], to.x, to.z);
			}
		if (route != null) {
			route.step(hero, delta);
			if (route.arrived && wanted != null)
				pickUp(wanted);
			if (route.arrived && used != null)
				things.act(used, "use");
			if (route.arrived || route.stuck)
				stay();
			else {
				hero.tick(route.x, route.z, hero.x + route.x, hero.z + route.z, false, false, false, delta);
				return;
			}
		}
		hero.tick(mx, mz, to.x, to.z, !pressing && strikes, !pressing && striking, holding, delta);
	}

	static function report() {
		Probe.setValue("m5.lying", floor.all.length);
		Probe.setValue("m5.labels", labels.count);
		Probe.setValue("m5.overlaps", labels.countOverlaps());
		Probe.setValue("m5.picked", picked);
		Probe.setValue("m5.held", pack.placed.length);
		Probe.setValue("m5.gold", pack.gold);
		Probe.setValue("m5.armor", pack.sum("armor"));
		Probe.setValue("m5.casts", hero.casts);
		Probe.setValue("m5.shots", shots.count);
		Probe.setValue("m5.mana", hero.mana);
		Probe.setValue("m5.harmed", harmed);
		Probe.setValue("m5.changes", things.changes);
		Probe.setValue("m5.paused", menu.open ? 1 : 0);
		Probe.setText("m5.quality", Quality.level);
		var attacks = 0, landed = 0, deaths = 0, alive = 0;
		for (monster in monsters) {
			attacks += monster.attacks;
			landed += monster.landed;
			deaths += monster.deaths;
			if (monster.isAlive())
				alive++;
		}
		Probe.setValue("m5.attacks", attacks);
		Probe.setValue("m5.landed", landed);
		Probe.setValue("m5.slashes", slashes);
		if (App.getOptionInt("feet", 0) == 1)
			hero.log();
		Probe.setValue("m5.deaths", deaths);
		Probe.setValue("m5.swaps", swaps);
		Probe.setValue("m5.changing", Lambda.count(zombies, zombie -> zombie.isChanging()) + (floor.isChanging() ? 1 : 0));
		#if wgf_autopilot
		Probe.setValue("m5.astray", floor.countAstray());
		#end
		Probe.setValue("m5.detail", wardrobe.detail == "high" ? 1 : 0);
		Probe.setValue("m5.alive", alive);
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
		Probe.setValue("m5.chasing", chasing);
		Probe.setValue("m5.attacking", attacking);
		Probe.setValue("m5.close", close);
		Probe.setValue("m5.out", out);
	}
}
