import helix.geometry.MeshData;
import helix.gyre.Model3d;
import helix.gyre.Resources;
import helix.gyre.UiLabel;
import helix.math.Random;
import helix.platform.Key;
import helix.platform.MouseButton;
import helix.services.config.Config;
import Floor.Lying;
import Table.SkillData;
import Things.Thing;

/** M5's fight: M4's, with what lies on the floor, its labels and what is always on the screen. */
class LootScene extends KeepScene {
	// The timed run's items: how many, and the disc they lie in (docs/SPEC.md).
	static inline final TIMED_ITEMS = 200;
	static inline final TIMED_X = -.75;
	static inline final TIMED_Z = 1.75;
	static inline final TIMED_RADIUS = 1.;
	static inline final TURN = 2.399963;
	// A try's frames before those that are timed, and those.
	static inline final TRY_WARM_UP = 180;
	static inline final TRY_TIMED = 180;
	static inline final RING = "assets/keep/Marker_Ring.png";
	static final KEYS = ["skill-1", "skill-2", "skill-3"];

	var labels:Labels;
	var floor:Floor;
	var hud:Hud;
	var bag:Bag;
	var things:Things;
	var shots:Shots;
	var circle:Model3d;
	// Which of the bar's skills the right button uses, and whether the right button's press was the inventory's.
	var chosen = 0;
	var claimed = false;
	var looter:LootHero;
	var notice:UiLabel;
	final pack = new Pack();
	final choices:Choices;
	final tried:Null<Float->Void>;
	var menu:Menu;
	// The frames of a try so far, and when its first timed one began.
	var triedFrames = 0;
	var triedAt = 0.;
	// What the mouse is over: an item, or else a monster, or else a thing.
	var pointed:Null<Lying> = null;
	var target:Null<Monster> = null;
	var thing:Null<Thing> = null;
	// The item, or the thing, that the hero goes to, and its way there.
	var wanted:Null<Lying> = null;
	var used:Null<Thing> = null;
	var route:Null<Route> = null;
	// The direction of the keys held at the click that sent the hero there: it doesn't call the walk off, until it changes to another.
	var heldX = 0.;
	var heldZ = 0.;
	// The seconds the notice is still shown.
	var noticed = 0.;

	/** Creates the scene.

		@param config  The application's options.
		@param quality  The settings it is drawn with.
		@param choices  What the player chose in the menu.
		@param tried  Optional. The fight plays itself to try the settings, and this is called with the milliseconds a frame took. */
	public function new(config:Config, quality:Quality, choices:Choices, ?tried:Float->Void) {
		super(config, quality, "M5");
		this.choices = choices;
		this.tried = tried;
		plays = tried != null;
		Things.clearProps();
	}

	override function loadRoom(resources:Resources):Void {
		super.loadRoom(resources);
		Floor.load(resources, quality.word("detail"));
		Bag.load(resources);
		LootHero.load(resources);
		Things.load(resources);
		Shots.load(resources);
		resources.loadImageData(RING);
	}

	override function createHero(resources:Resources, trailed:Bool):Hero
		return looter = new LootHero(pack, resources, room.navigation, heroStart(), trailed);

	override function furnish():Void {
		// The globe and the figures of M4 are the HUD's here.
		if (bar != null)
			bar.visible = false;
		var config = application.config, timed = measurement != null;
		labels = new Labels(ui, !timed);
		labels.visible = config.getInt("labels", 1) == 1;
		floor = new Floor(world, labels, application.resources, quality.word("detail"), scripted ? new Random(5) : application.random);
		things = new Things(world, floor, labels, application.resources, hall.dull);
		looter.castAs(hero.model.castShadowType);
		shots = new Shots(world, application.resources, monsters, things, scripted ? new Random(6) : application.random, harm);
		looter.onLaunch = (skill, x, z) -> shots.launch(skill, looter, x, z);
		var ring = application.resources.createMaterial3d();
		ring.resource.imageHandle = application.resources.loadImageData(RING);
		ring.resource.color = 0xe6ff9650;
		ring.resource.lit = false;
		ring.resource.blend = Alpha;
		circle = world.root.add(Model3d.fromMesh(application.resources.createMeshData(MeshData.fromPlane(2, 2, 1, 1)), ring));
		circle.castShadowType = None;
		circle.visible = false;
		hud = new Hud(ui, application.resources);
		menu = new Menu(application, ui, quality, choices, redraw);
		if (tried != null)
			hud.say('Finding the best graphics: ${quality.level}');
		bag = new Bag(ui, pack, application.resources, item -> {
			var p = hero.transform.position;
			floor.drop(item, 0, p.x, p.z);
		}, looter.drink);
		notice = ui.add(new UiLabel("No room in the inventory"));
		notice.anchor = Bottom;
		notice.y = -96;
		notice.color = 0xffff9678;
		notice.visible = false;
		var actions = application.actions;
		actions.bind("labels", Keyboard(Key.L));
		actions.bind("bag", Keyboard(Key.I), Keyboard(Key.Tab));
		actions.bind("close", Keyboard(Key.Escape));
		// The right button is the bar's skill's here.
		actions.unbind("attack", Mouse(MouseButton.Right));
		actions.bind("secondary", Mouse(MouseButton.Right));
		for (i in 0...KEYS.length)
			actions.bind(KEYS[i], Keyboard([Key.Digit1, Key.Digit2, Key.Digit3][i]));
		for (id in config.getString("carry", "").split(","))
			if (Table.shared.items.exists(id))
				pack.add({id: id, rarity: Table.shared.items.get(id).rarity ?? "common"});
		if (config.getInt("bag", 0) == 1) {
			bag.toggle();
			if (timed) {
				for (id in Table.names(Table.shared.items))
					pack.add({id: id, rarity: Table.shared.items.get(id).rarity ?? "common"});
				measurement.add("bag", true);
			}
		}
		scatter(config.getInt("loot", timed ? TIMED_ITEMS : 0), timed);
		if (timed) {
			// Gyre limits the lights of a pixel, not of a model.
			var settings = quality.describe();
			Reflect.setField(settings, "item_lights", settings.lights_a_piece);
			measurement.add("settings", settings);
		}
	}

	// Draws the hall by the settings as they are now.
	function redraw():Void {
		quality.apply(application.graphicsSettings);
		looter.castAs(quality.shadowOf("self"));
		for (monster in monsters)
			monster.model.castShadowType = quality.shadowOf("others");
	}

	// Stops the game for the menu, or goes on with it.
	function pause():Void {
		menu.toggle();
		paused = menu.isOpen;
		// The press that closed it isn't an attack.
		strikes = false;
		claimed = true;
	}

	// Times a try's frames, once the pack is around the hero.
	function timeTry():Void {
		triedFrames++;
		if (triedFrames == TRY_WARM_UP)
			triedAt = haxe.Timer.stamp();
		else if (triedFrames == TRY_WARM_UP + TRY_TIMED)
			tried((haxe.Timer.stamp() - triedAt) / TRY_TIMED * 1000);
	}

	// Lays items out: the timed run's as docs/SPEC.md has them, or as many around the hero.
	function scatter(count:Int, timed:Bool):Void {
		var ids = Table.names(Table.shared.items), rarities = Table.names(Table.shared.rarities), start = heroStart();
		for (i in 0...count) {
			var far = timed ? TIMED_RADIUS * Math.sqrt((i + .5) / TIMED_ITEMS) : 5 * Math.sqrt((i + .5) / count), angle = i * TURN;
			floor.lay({id: ids[i % ids.length], rarity: rarities[i % rarities.length]}, 0, (timed ? TIMED_X : start[0]) + far * Math.cos(angle),
				(timed ? TIMED_Z : start[2]) + far * Math.sin(angle));
		}
	}

	override function tickMore(step:Float):Void {
		super.tickMore(step);
		var p = hero.transform.position, swing = Data.shared.hero.swing;
		if (hero.damage > 0)
			things.strike(p.x, p.z, swing.reach, hero.facing, swing.arc_degrees);
		shots.tick(step);
	}

	override function struck(monster:Monster, floorHeight:Float, died:Bool):Void {
		super.struck(monster, floorHeight, died);
		var p = monster.transform.position;
		if (died && measurement == null)
			floor.roll("monster", p.x, p.z);
	}

	override function control(step:Float):Void {
		claimPress();
		var p = hero.transform.position, actions = application.actions;
		useSkills();
		if (route != null) {
			var x = actions.getAxis("left", "right"), z = actions.getAxis("back", "forward"), moved = x != 0 || z != 0;
			// A key that moves the hero, a stand and a stroke call it off.
			if (actions.isDown("stand") || moved && (x != heldX || z != heldZ)
				|| strikes && (pressed || actions.isDown("attack")) || wanted != null && !floor.all.contains(wanted))
				route = null;
			else {
				if (!moved)
					heldX = heldZ = 0;
				route.tick(p, step);
				if (route.arrived && wanted != null)
					pickUp(wanted);
				else if (route.arrived)
					things.act(used, "use");
				if (route.arrived || route.stuck)
					route = null;
			}
		}
		if (route == null) {
			super.control(step);
			return;
		}
		pressed = false;
		hero.tick(route.x, route.z, Math.atan2(route.x, route.z), false, false, false, step);
	}

	// A press on the inventory, on an item or on its label isn't an attack until it is let go. A press on an item sends the hero to it.
	function claimPress():Void {
		var actions = application.actions, pointer = application.pointer;
		if (scripted || menu.isOpen || !pointer.pressed && !actions.isPressed("secondary"))
			return;
		// A finger wasn't over anything before it landed.
		if (pointer.pressed)
			point();
		if (bag.claims(pointer.x, pointer.y)) {
			strikes = false;
			claimed = true;
			return;
		}
		if (!pointer.pressed)
			return;
		var reach = Table.shared.play.reach;
		if (pointed != null || thing != null) {
			strikes = false;
			if (route != null && wanted == pointed && used == thing)
				return;
			wanted = pointed;
			used = thing;
			heldX = actions.getAxis("left", "right");
			heldZ = actions.getAxis("back", "forward");
			route = wanted != null ? new Route(room.navigation, hero.transform.position, wanted.x, wanted.z, reach) : new Route(room.navigation,
				hero.transform.position, used.x, used.z, reach + used.radius);
		} else if (route != null && target == null)
			// The view moves from under the mouse on the way there, so one more press isn't an attack.
			strikes = false;
	}

	// The weapon's own launch by the left button or Space, and the chosen skill by the right button.
	function useSkills():Void {
		var actions = application.actions, shared = Table.shared, kind = pack.weaponKind();
		var own = kind == null ? null : shared.skills.get(shared.weapon_kinds.get(kind).attack);
		if (own != null && own.launches != null && strikes && (pressed || actions.isDown("attack")))
			use(own);
		if (!claimed && actions.isDown("secondary"))
			use(shared.skills.get(shared.bar[chosen]));
	}

	function use(skill:SkillData):Void {
		route = null;
		var to = target != null ? target.transform.position : aim.point;
		if (target != null || aimed)
			looter.use(skill, to.x, to.z);
	}

	// The circle on the floor where the chosen skill would land, for one that is thrown.
	function showCircle():Void {
		var skill = Table.shared.skills.get(Table.shared.bar[chosen]), pointer = application.pointer;
		circle.visible = stage == Playing && !scripted && skill.aim == "ground" && aimed && looter.canPay(skill) && !bag.claims(pointer.x, pointer.y);
		if (!circle.visible)
			return;
		var p = hero.transform.position, to = target != null ? target.transform.position : aim.point;
		var dx = to.x - p.x, dz = to.z - p.z, far = Math.max(1e-6, Math.sqrt(dx * dx + dz * dz)), part = Math.min(1, skill.range / far);
		var radius = Table.shared.launches.get(skill.launches).lands.radius;
		circle.transform.position.set(p.x + dx * part, .03, p.z + dz * part);
		circle.transform.scale.set(radius, 1, radius);
		circle.resetInterpolation();
	}

	function pickUp(one:Lying):Void {
		if (one.item == null)
			pack.gold += one.gold;
		else if (!pack.add(one.item)) {
			noticed = 2;
			return;
		}
		if (pointed == one)
			pointed = null;
		floor.remove(one);
	}

	// Finds what the mouse is over, and outlines it: a label first, then an item, then a monster.
	function point():Void {
		if (menu.isOpen)
			return;
		var before = pointed, last = target, other = thing, pointer = application.pointer;
		pointed = null;
		thing = null;
		target = null;
		if (measurement != null) {
			var p = hero.transform.position;
			if (bag.isOpen)
				pointed = floor.findNearest(p.x, p.z);
		} else if (pointer.present && !scripted && !bag.claims(pointer.x, pointer.y)) {
			var label = labels.find(pointer.x, pointer.y);
			world.camera.computeRay(pointer.x, pointer.y, ray);
			if (label != null) {
				pointed = Lambda.find(floor.all, one -> one.label == label);
				thing = Lambda.find(things.all, one -> one.label == label);
			} else {
				pointed = floor.find(ray);
				if (pointed == null)
					target = findMonster();
				if (pointed == null && target == null)
					thing = things.find(ray);
			}
		}
		labels.pointed = pointed != null ? pointed.label : thing != null ? thing.label : null;
		if (before != null && before != pointed && floor.all.contains(before))
			before.model.outlineColor = 0;
		if (last != null && last != target)
			last.model.outlineColor = 0;
		if (other != null && other != thing)
			other.model.outlineColor = 0;
		// 2 of the screen's own pixels.
		var width = 2 / application.window.scaleX;
		if (pointed != null) {
			pointed.model.outlineColor = pointed.label.color;
			pointed.model.outlineWidth = width;
		}
		if (thing != null) {
			thing.model.outlineColor = 0xffffffff;
			thing.model.outlineWidth = width;
		}
		if (target != null) {
			target.model.outlineColor = 0xffff3c30;
			target.model.outlineWidth = width;
		}
	}

	// The living monster nearest the camera whose capsule the mouse's ray meets, or null.
	function findMonster():Null<Monster> {
		var best = Math.POSITIVE_INFINITY, found:Null<Monster> = null, from = ray.origin, along = ray.direction, size = Data.shared.agent;
		var flat = along.x * along.x + along.z * along.z;
		for (monster in monsters) {
			if (!monster.isAlive)
				continue;
			// Where the ray passes nearest to its upright middle line, seen from above, and how high it is there.
			var p = monster.transform.position, t = ((p.x - from.x) * along.x + (p.z - from.z) * along.z) / flat;
			var dx = from.x + along.x * t - p.x, dz = from.z + along.z * t - p.z;
			if (t > 0 && t < best && dx * dx + dz * dz < size.radius * size.radius && Math.abs(from.y + along.y * t - p.y) < size.height / 2) {
				best = t;
				found = monster;
			}
		}
		return found;
	}

	override public function update(delta:Float):Void {
		if (tried != null && stage == Playing)
			timeTry();
		if (world.camera.target != null) {
			var actions = application.actions, timed = measurement != null;
			if (!scripted && stage == Playing) {
				if (menu.isOpen || actions.isPressed("close") && !bag.isOpen) {
					if (actions.isPressed("close") || menu.isDone)
						pause();
					menu.update();
				}
				if (actions.isPressed("labels"))
					labels.visible = !labels.visible;
				if (actions.isPressed("bag") || bag.isOpen && actions.isPressed("close"))
					bag.toggle();
				claimPress();
				// Here and not in a tick, as a frame may be without one.
				for (i in 0...KEYS.length)
					if (!menu.isOpen && actions.isPressed(KEYS[i])) {
						chosen = i;
						use(Table.shared.skills.get(Table.shared.bar[i]));
					}
			}
			floor.show(delta);
			things.show(delta);
			point();
			bag.update(timed || stage != Playing || menu.isOpen ? null : application.pointer, actions.isPressed("secondary"), application.window);
			noticed -= delta;
			notice.visible = noticed > 0;
			notice.size = Hud.textSize(18, application.window);
			labels.place(world.camera, application.window);
			hud.show(looter, pack, chosen, application.window);
			showCircle();
			claimed = claimed && actions.isDown("secondary");
			if (measurement != null) {
				measurement.count("labels", labels.wholeCount);
				measurement.countLeast("labels_least", labels.wholeCount);
			}
		}
		super.update(delta);
	}
}
