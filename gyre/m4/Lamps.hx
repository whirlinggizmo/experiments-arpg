import helix.geometry.Frustum;
import helix.geometry.Sphere;
import helix.gyre.PointLight3d;
import helix.gyre.SceneLayer3d;
import helix.gyre.SpotLight3d;
import helix.math.Vector3;
import Keep.LightData;

/** The hall's lights (docs/SPEC.md, M4): the hero's own, and the torches, the candles, the stands and the spells, whose places and flicker
	depend on the fight's seconds alone. Where the level has it, those that light the hero and the monsters most cast shadows. */
class Lamps {
	// How much more another light must be worth to cast in the place of one that does, the seconds a shadow fades over, and those between two
	// choices.
	static inline final KEPT = 1.3;
	static inline final FADE = .35;
	static inline final CHOICE = .1;
	// The monsters farther from the hero than this, along x or z, don't count.
	static inline final NEAR = 14.;
	// A light's intensity in the file is in candelas, and Gyre's 1 draws a white surface 1 m away at its own color.
	static final CANDELA = 1 / Math.PI;
	static final data = Keep.shared;

	final quality:Quality;
	final own = new SpotLight3d();
	final lamps:Array<Lamp> = [];
	// The lights by their worth, sorted in choose, and the first of them.
	final ranked:Array<Lamp> = [];
	final chosen:Array<Lamp> = [];
	// How many of the hall's lights cast at once.
	final casting:Int;
	var waited = CHOICE;
	final sphere = new Sphere();

	/** Creates the lights.

		@param world  The layer they light.
		@param quality  The settings they are drawn with. */
	public function new(world:SceneLayer3d, quality:Quality) {
		this.quality = quality;
		var highlights = quality.word("highlights"),
			self = quality.word("lights.self"),
			others = quality.word("lights.others");
		var look = data.hero_light;
		own.color = Data.color(look.color);
		own.intensity = self == "none" ? 0 : look.intensity * CANDELA;
		own.range = look.range;
		own.outerAngle = look.cone[1];
		own.innerAngle = look.cone[0];
		own.castsShadows = self == "shadows";
		own.lightMask = ~Hall.TOPS;
		own.specularIntensity = highlights == "none" ? 0 : 1;
		world.root.add(own);
		casting = others == "nearest" ? Std.int(quality.number("casting")) - (own.castsShadows ? 1 : 0) : 0;
		for (one in data.lights) {
			var light = world.root.add(new PointLight3d());
			light.color = Data.color(one.color);
			light.range = one.range;
			light.specularIntensity = switch highlights {
				case "all": 1;
				case "torches": one.kind == "spell" || one.kind == "torch" ? 1 : 0;
				case "few": one.kind == "spell" ? 1 : 0;
				default: 0;
			}
			light.castsShadows = others == "shadows" && one.casts;
			var lamp = new Lamp(one, light);
			lamps.push(lamp);
			if (quality.baked && one.path == null) {
				light.baked = true;
				// At the middle of its flicker.
				light.intensity = one.intensity * (one.flicker != null ? 1 - one.flicker.depth / 2 : 1) * CANDELA;
			}
		}
	}

	/** Lights a wall that opens with the hero's light, so what its shadow is drawn with is compiled before the hero comes near one. */
	public function warm():Void {
		var wall = Lambda.find(data.walls, wall -> wall.opens == true), from = data.hero_light.offset;
		if (wall != null)
			own.transform.position.set(wall.at[0], wall.at[1] + from[1], wall.at[2]);
	}

	/** Moves and flickers the lights in a tick of the fight, and chooses those that cast.

		@param seconds  The fight's seconds.
		@param step  The tick's.
		@param hero  The hero.
		@param monsters  The monsters. */
	public function tick(seconds:Float, step:Float, hero:Hero, monsters:Array<Monster>):Void {
		var p = hero.transform.position, from = data.hero_light.offset;
		own.transform.position.set(p.x + from[0], p.y - Data.shared.agent.height / 2 + from[1], p.z + from[2]);
		for (lamp in lamps)
			lamp.tick(seconds, CANDELA);
		if (casting == 0)
			return;
		waited += step;
		if (waited >= CHOICE - 1e-6) {
			waited = 0;
			choose(p.x, p.z, monsters);
		}
		fade(step);
	}

	/** Draws the lights where they are now, not between their last two ticks, for the still test. */
	public function stay():Void {
		own.resetInterpolation();
		for (lamp in lamps)
			lamp.light.resetInterpolation();
	}

	/** Chooses the lights that cast at once, whichever did before, for a view of the still test.

		@param hero  The hero.
		@param monsters  The monsters. */
	public function settle(hero:Hero, monsters:Array<Monster>):Void {
		if (casting == 0)
			return;
		for (lamp in lamps)
			lamp.shade = 0;
		var p = hero.transform.position;
		choose(p.x, p.z, monsters);
		fade(FADE);
		waited = Math.NEGATIVE_INFINITY;
	}

	/** Returns how many lights cast shadows now, the hero's among them.

		@return  The count. */
	public function countCasting():Int {
		var count = own.castsShadows ? 1 : 0;
		for (lamp in lamps)
			if (lamp.light.castsShadows)
				count++;
		return count;
	}

	/** Returns the MiB the shadow maps of the lights that cast now occupy: one each, of 4 bytes a texel.

		@return  The MiB. */
	public function measureShadows():Float {
		var size = quality.number("shadowmap");
		return countCasting() * size * size * 4 / (1024 * 1024);
	}

	/** Returns how many of the hall's lights reach a view, by the spheres of their ranges.

		@param view  The view.
		@return  The count. */
	public function countSeen(view:Frustum):Int {
		var count = 0;
		for (lamp in lamps) {
			sphere.center.set(lamp.x, lamp.y, lamp.z);
			sphere.radius = lamp.data.range;
			if (view.intersectsSphere(sphere))
				count++;
		}
		return count;
	}

	// Those chosen fade in, and those left out fade out, still casting until they have, so a new one waits for its place.
	function fade(step:Float):Void {
		var busy = 0;
		for (lamp in lamps) {
			if (lamp.shade > 0 && !chosen.contains(lamp))
				lamp.shade = Math.max(0, lamp.shade - step / FADE);
			if (lamp.shade > 0)
				busy++;
		}
		for (lamp in chosen)
			if (lamp.shade > 0 || busy < casting) {
				if (lamp.shade == 0)
					busy++;
				lamp.shade = Math.min(1, lamp.shade + step / FADE);
			}
		for (lamp in lamps) {
			lamp.light.castsShadows = lamp.shade > 0;
			lamp.light.shadowStrength = lamp.shade;
		}
	}

	// The lights that are the most of what lights the hero, counted three times, and each monster near it, then those nearest the hero.
	function choose(x:Float, z:Float, monsters:Array<Monster>):Void {
		for (lamp in lamps) {
			var dx = lamp.x - x, dz = lamp.z - z;
			lamp.worth = .001 / (1 + dx * dx + dz * dz);
		}
		weigh(x, z, 3);
		for (monster in monsters) {
			var p = monster.transform.position;
			if (monster.isAlive && Math.abs(p.x - x) < NEAR && Math.abs(p.z - z) < NEAR)
				weigh(p.x, p.z, 1);
		}
		for (lamp in lamps)
			if (lamp.shade > 0)
				lamp.worth *= KEPT;
		ranked.resize(0);
		for (lamp in lamps)
			ranked.push(lamp);
		// The sort is stable, so of two worth the same the earlier in the file is first.
		haxe.ds.ArraySort.sort(ranked, (a, b) -> a.worth > b.worth ? -1 : a.worth < b.worth ? 1 : 0);
		chosen.resize(0);
		for (i in 0...(ranked.length < casting ? ranked.length : casting))
			chosen.push(ranked[i]);
	}

	// Each light's share of the light at a place added to its worth, times a count.
	function weigh(x:Float, z:Float, count:Float):Void {
		var whole = 0.;
		for (lamp in lamps)
			whole += lamp.reach(x, z);
		if (whole > 0)
			for (lamp in lamps)
				lamp.worth += lamp.reach(x, z) / whole * count;
	}
}

/** One of the hall's lights: where it is now, how dark its shadows are (0 when it doesn't cast) and what it is worth to cast them. */
class Lamp {
	public final data:LightData;
	public final light:PointLight3d;
	public var x:Float;
	public var y:Float;
	public var z:Float;
	public var shade = 0.;
	public var worth = 0.;

	public function new(data:LightData, light:PointLight3d) {
		this.data = data;
		this.light = light;
		x = data.at[0];
		y = data.at[1];
		z = data.at[2];
		light.transform.position.set(x, y, z);
	}

	public function tick(seconds:Float, unit:Float):Void {
		if (light.baked)
			return;
		var path = data.path, flicker = data.flicker;
		if (path != null) {
			var turn = 2 * Math.PI * (seconds / path.seconds + path.phase);
			x = data.at[0] + path.radius * Math.cos(turn);
			z = data.at[2] + path.radius * Math.sin(turn);
			light.transform.position.set(x, y, z);
		}
		var share = 1.;
		if (flicker != null) {
			var s = seconds * flicker.rate + flicker.phase;
			share = 1 - flicker.depth / 2 * (1 + Math.sin(2 * Math.PI * s) * Math.sin(2 * Math.PI * (1.7 * s + flicker.phase)));
		}
		light.intensity = data.intensity * share * unit;
	}

	// How much of its light reaches a place a meter over the floor, without its flicker.
	public function reach(px:Float, pz:Float):Float {
		var dx = x - px, dy = y - 1, dz = z - pz, d2 = dx * dx + dy * dy + dz * dz, r = d2 / (data.range * data.range);
		return r >= 1 ? 0 : data.intensity * (1 - r * r) / Math.max(d2, .25);
	}
}
