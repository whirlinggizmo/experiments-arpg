import wgf.*;

/** One of the hall's lights: where it is now, how dark the shadows it casts are (0 where it doesn't cast), and what it is worth to cast them. **/
private typedef Lamp = {
	data:Keep.Lit,
	light:Light,
	x:Float,
	y:Float,
	z:Float,
	shade:Float,
	worth:Float
}

/** The hall's lights, as assets/m4.json has them. Where a spell light is and how bright a flame is depend on the fight's seconds alone. **/
class Lights {
	final own:Light;

	// How much more another must light the monsters to be chosen over a light that casts, the seconds a shadow fades in or out, and those between choices.
	static inline final KEPT = 1.3;
	static inline final FADE = 0.35;
	static inline final CHOICE = 0.1;
	// The monsters farther from the hero than this are out of the camera's view.
	static inline final NEAR = 14.0;

	final all:Array<Lamp> = [];
	var nearest = false;
	final strength:Float;
	// How many of the hall's lights cast at once where the nearest do: the setting's, but the hero's own.
	var casting = 0;

	/** Whether the lights that cast stay as they are chosen, as in a view of the still test. **/
	public var held = false;

	var chosen:Array<Lamp> = [];
	var waited = CHOICE;
	// Whether the settings are new: the first shadows chosen don't fade in.
	var fresh = true;
	var last = 0.0;

	// The hall's box, 4 m high from the floor, in cells of half a meter; none until the still lights are first baked.
	static inline final HEIGHT = 4.0;
	static inline final CELL = 0.5;

	final layer:Layer3d;
	var volume:LightVolume = (0 : Actor);
	var loaded = false;

	/** Creates them, the hero's own at `strength` times the file's intensity, and the rest as Quality has it. **/
	public function new(layer:Layer3d, strength:Float) {
		this.strength = strength;
		this.layer = layer;
		final hero = Keep.shared.hero_light;
		own = Light.create(LightType.SPOT);
		own.setSpotCone(hero.cone[0], hero.cone[1]);
		own.lookAt(0, -1, 0, 0, 0, -1);
		own.setColor(Data.color(hero.color));
		own.setRange(hero.range);
		// Among the 8 that light a thing wherever it reaches, however many others do.
		own.setPriority(1);
		// It is over the walls, whose tops stay dark.
		own.setLightMask(~Room.TOPS);
		own.setParent(layer);
		for (one in Keep.shared.lights) {
			final light = Light.create(LightType.POINT);
			light.setColor(Data.color(one.color));
			light.setRange(one.range);
			light.setParent(layer);
			all.push({data: one, light: light, x: one.at[0], y: one.at[1], z: one.at[2], shade: 0.0, worth: 0.0});
		}
		apply();
		show(0, Horde.shared.hero_start[0], Horde.shared.hero_start[2], []);
	}

	/** Lights the hall as Quality has it. Where the nearest cast, they are chosen anew. **/
	public function apply() {
		final highlights = Quality.text("highlights"), hero = Keep.shared.hero_light, size = Std.int(Quality.number("shadowmap"));
		nearest = Quality.text("lights.others") == "nearest";
		casting = Std.int(Quality.number("casting")) - (Quality.text("lights.self") == "shadows" ? 1 : 0);
		own.setShadowCasting(hero.casts && Quality.text("lights.self") == "shadows");
		own.setShadowMapSize(size);
		own.setShadowFilter(Quality.filter());
		own.setIntensity(Quality.text("lights.self") == "none" ? 0 : hero.intensity * strength);
		own.setSpecular(highlights == "none" ? 0 : 1);
		for (one in all) {
			final light = one.light, kind = one.data.kind;
			light.setSpecular(highlights == "all" || highlights != "none" && (kind == "spell" || highlights == "torches" && kind == "torch") ? 1 : 0);
			light.setShadowCasting(one.data.casts && Quality.text("lights.others") == "shadows");
			light.setShadowMapSize(size);
			light.setShadowFilter(Quality.filter());
			light.setShadowStrength(1);
			one.shade = 0;
		}
		chosen = [];
		waited = CHOICE;
		fresh = true;
		settle(true);
	}

	/** Bakes the still lights where Quality has it. It is called once the hall's files are loaded and everything is in its place, before the layer's shaders are prepared. **/
	public function bake() {
		loaded = true;
		settle(false);
	}

	/**
		Lights the hall by its box where `hall_bake` is on and no torch casts: the lights that stay in their place are baked once, each at the middle
		of its flicker, and the spells and the hero's own stay live. Elsewhere the box is hidden, and every light is live again.
	**/
	function settle(late:Bool) {
		final wanted = loaded && Quality.text("hall_bake") == "on" && Quality.text("lights.others") == "plain";
		if (wanted && volume.isNone()) {
			final floor = Keep.shared.floor;
			volume = LightVolume.create(floor.to[0] - floor.from[0] + floor.size, HEIGHT, floor.to[2] - floor.from[2] + floor.size, CELL);
			volume.setPosition((floor.from[0] + floor.to[0]) / 2, floor.from[1] + HEIGHT / 2, (floor.from[2] + floor.to[2]) / 2);
			volume.setParent(layer);
			for (one in all)
				if (one.data.path == null) {
					one.light.setBaked(true);
					one.light.setPosition(one.x, one.y, one.z);
					one.light.setIntensity(one.data.intensity * (one.data.flicker == null ? 1 : 1 - one.data.flicker.depth / 2));
				}
			if (!volume.bake()) {
				Log.message(LogLevel.WARN, "the hall's lights couldn't be baked: they stay live");
				volume.destroy(ActorDestroy.DESTROY_CHILDREN);
				volume = (0 : Actor);
				for (one in all)
					one.light.setBaked(false);
			} else if (late)
				// The shaders of what is in a baked box, which a bake behind the cover has built with the rest.
				layer.prepareShaders(Layer3dChangeFlag.NONE);
		}
		if (!volume.isNone())
			volume.setVisible(wanted);
	}

	/** Moves and flickers the lights as of the fight's seconds, the hero's own to the hero, who is at (`x`, `z`), among the monsters. **/
	public function show(seconds:Float, x:Float, z:Float, monsters:Array<Monster>) {
		final from = Keep.shared.hero_light.offset;
		own.setPosition(x + from[0], from[1], z + from[2]);
		for (one in all) {
			final data = one.data, at = data.at, path = data.path, flicker = data.flicker;
			if (path == null)
				one.light.setPosition(at[0], at[1], at[2]);
			else {
				final turn = 2 * Math.PI * (seconds / path.seconds + path.phase);
				one.x = at[0] + path.radius * Math.cos(turn);
				one.z = at[2] + path.radius * Math.sin(turn);
				one.light.setPosition(one.x, one.y, one.z);
			}
			var share = 1.0;
			if (flicker != null) {
				final t = seconds * flicker.rate + flicker.phase;
				share = 1 - flicker.depth / 2 * (1 + Math.sin(2 * Math.PI * t) * Math.sin(2 * Math.PI * (1.7 * t + flicker.phase)));
			}
			one.light.setIntensity(data.intensity * share);
		}
		if (nearest && !held)
			shadow(Math.max(0, Math.min(seconds - last, 0.1)), x, z, monsters);
		last = seconds;
	}

	/** Returns how many lights cast shadows now, the hero's among them. **/
	public function countCasting():Int {
		var count = own.isShadowCasting() ? 1 : 0;
		for (one in all)
			if (one.light.isShadowCasting())
				count++;
		return count;
	}

	/** Returns the MiB the shadow maps of the lights that cast now take: a map each, all of one size, 4 bytes a texel. **/
	public function measureShadows():Float {
		final size = own.isShadowCasting() ? own.getShadowMapSize() : Quality.number("shadowmap");
		return countCasting() * size * size * 4 / (1024 * 1024);
	}

	/** Returns how many lights' ranges reach a view, by whether each one's sphere does. **/
	public function countSeen(reaches:(x:Float, y:Float, z:Float, radius:Float) -> Bool):Int {
		var count = 0;
		for (one in all)
			if (reaches(one.x, one.y, one.z, one.data.range))
				count++;
		return count;
	}

	// Has the chosen lights cast shadows. One that no longer does fades its shadows out before another begins.
	function shadow(delta:Float, x:Float, z:Float, monsters:Array<Monster>) {
		waited += delta;
		if (waited >= CHOICE) {
			waited = 0;
			choose(x, z, monsters);
		}
		var busy = 0;
		for (one in all) {
			if (one.shade > 0 && !chosen.contains(one)) {
				one.shade = Math.max(0, one.shade - delta / FADE);
				one.light.setShadowStrength(one.shade);
				if (one.shade == 0)
					one.light.setShadowCasting(false);
			}
			if (one.shade > 0)
				busy++;
		}
		for (one in chosen) {
			if (one.shade == 1 || one.shade == 0 && busy >= casting)
				continue;
			if (one.shade == 0) {
				busy++;
				one.light.setShadowMapSize(Std.int(Quality.number("shadowmap")));
				one.light.setShadowFilter(Quality.filter());
				one.light.setShadowCasting(true);
			}
			one.shade = fresh ? 1 : Math.min(1, one.shade + Math.max(delta, 0.001) / FADE);
			one.light.setShadowStrength(one.shade);
		}
		fresh = false;
	}

	// Chooses the lights that make up the most of what lights the hero and each monster in view, and then those nearest the hero.
	function choose(x:Float, z:Float, monsters:Array<Monster>) {
		for (one in all) {
			final dx = one.x - x, dz = one.z - z;
			one.worth = 0.001 / (1 + dx * dx + dz * dz);
		}
		weigh(x, z, 3);
		for (monster in monsters)
			if (monster.isAlive() && Math.abs(monster.x - x) < NEAR && Math.abs(monster.z - z) < NEAR)
				weigh(monster.x, monster.z, 1);
		final best = all.copy();
		for (one in best)
			if (one.shade > 0)
				one.worth *= KEPT;
		// Of two worth the same, the earlier in the file is first: this sort keeps their order.
		haxe.ds.ArraySort.sort(best, (a, b) -> a.worth > b.worth ? -1 : a.worth < b.worth ? 1 : 0);
		chosen = best.slice(0, casting);
	}

	// Adds to each light's worth its share of the light at a place, times `count`.
	function weigh(x:Float, z:Float, count:Float) {
		var whole = 0.0;
		for (one in all)
			whole += lit(one, x, z);
		if (whole > 0)
			for (one in all)
				one.worth += lit(one, x, z) / whole * count;
	}

	// How much of a light arrives a meter over the floor, by glTF's falloff.
	static function lit(one:Lamp, x:Float, z:Float):Float {
		final dx = one.x - x, dy = one.y - 1, dz = one.z - z, far2 = dx * dx + dy * dy + dz * dz, r = far2 / (one.data.range * one.data.range);
		return r >= 1 ? 0 : one.data.intensity * (1 - r * r) / Math.max(far2, 0.25);
	}
}
