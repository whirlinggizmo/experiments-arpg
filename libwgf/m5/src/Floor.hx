import Table.Carried;
import wgf.*;

/** What lies on the floor: an item, or an amount of gold, in its place, and its label. **/
class Lying {
	public final item:Null<Carried>;
	public final gold:Int;
	public final x:Float;
	public final z:Float;
	public final label:Label;

	/** The model, under an actor in its place, and how near a ray must pass to point at it. **/
	public final actor:Actor;

	public final model:Model;
	public final radius:Float;

	/** Where it falls from, and the seconds since. **/
	public final fromX:Float;

	public final fromZ:Float;
	public var fallen = 0.0;

	public function new(item:Null<Carried>, gold:Int, model:Model, actor:Actor, radius:Float, x:Float, z:Float, fromX:Float, fromZ:Float) {
		this.item = item;
		this.gold = gold;
		this.model = model;
		this.actor = actor;
		this.radius = radius;
		this.x = x;
		this.z = z;
		this.fromX = fromX;
		this.fromZ = fromZ;
		label = item != null ? new Label(Table.item(item).name, Data.color(Table.shared.rarities[item.rarity].color)) : new Label('$gold gold',
			Data.color(Table.shared.gold.color));
	}
}

/** The items and the gold on the hall's floor: what falls, where it lands, and what the mouse points at. **/
class Floor {
	static inline final APART = 0.6;
	// The seconds a thing falls, and how high it goes.
	static inline final FALLS = 0.4;
	static inline final RISES = 1.2;
	// How near a wall's face one may land.
	static inline final CLEAR = 0.4;
	static final TURN = Math.PI * (3 - Math.sqrt(5));
	static final low = new Vec3();
	static final high = new Vec3();
	static final actors:Array<Actor> = [0];
	static final hits:Array<Float> = [for (_ in 0...7) 0.0];

	public final all:Array<Lying> = [];

	final layer:Layer3d;

	public function new(layer:Layer3d)
		this.layer = layer;

	/** Rolls a row of the table's drops, and has what it gives fall around a place. **/
	public function roll(name:String, x:Float, z:Float) {
		final fall = Table.shared.drops[name], rng = Rng.GLOBAL;
		if (rng.nextFloat() >= fall.chance)
			return;
		for (_ in 0...fall.rolls)
			switch pick(fall.table) {
				case "gold": drop(null, rng.nextInt(fall.gold[0], fall.gold[1]), x, z);
				case "gear": drop(gear(), 0, x, z);
				case id: drop({id: id, rarity: "common"}, 0, x, z);
			}
	}

	/** Has an item, or gold where it is null, fall around a place, or exactly there. **/
	public function drop(item:Null<Carried>, gold:Int, x:Float, z:Float, exactly = false):Lying {
		final piles = Table.shared.gold, name = item != null ? Table.item(item).model : gold >= piles.many.from ? piles.many.model : piles.model;
		final look = Table.shared.models[name], model = Model.create(Table.lying(name)), actor = Actor.create();
		// What is held, and a body's clothes, lie on their flat side, the rest stands. It is drawn around its place, on the floor.
		model.getBoundsMin(low);
		model.getBoundsMax(high);
		final wide = high.x - low.x, tall = high.y - low.y, deep = high.z - low.z;
		final cx = (low.x + high.x) / 2, cy = (low.y + high.y) / 2, cz = (low.z + high.z) / 2;
		final lies = look.hold != null || look.wear == "body";
		var radius = Math.max(wide, tall) / 2;
		if (lies && deep <= wide) {
			model.setRotation(-Math.PI / 2, 0, 0);
			model.setPosition(-cx, -low.z, cy);
		} else if (lies) {
			model.setRotation(0, 0, Math.PI / 2);
			model.setPosition(cy, -low.x, -cz);
			radius = Math.max(deep, tall) / 2;
		} else
			model.setPosition(-cx, -low.y, -cz);
		model.setShadowCasting(false);
		// Blood goes under it.
		model.setMaxDecals(0);
		model.setMaxLights(Std.int(Quality.number("item_lights")));
		model.setParent(actor);
		actor.setRotation(0, Rng.GLOBAL.nextRange(0, 2 * Math.PI), 0);
		actor.setParent(layer);
		final spot = exactly ? {x: x, z: z} : clear(x, z), one = new Lying(item, gold, model, actor, Math.max(0.25, Math.min(radius, 0.5)), spot.x, spot.z, x, z);
		all.push(one);
		place(one);
		return one;
	}

	/** Draws them as Quality has it. **/
	public function apply()
		for (one in all)
			one.model.setMaxLights(Std.int(Quality.number("item_lights")));

	public function remove(one:Lying) {
		all.remove(one);
		one.actor.destroy(ActorDestroy.DESTROY_CHILDREN);
	}

	/** Goes on with what falls. **/
	public function show(delta:Float) {
		for (one in all)
			if (one.fallen < FALLS) {
				one.fallen = Math.min(FALLS, one.fallen + delta);
				place(one);
			}
	}

	/** Returns what a ray points at: the one its line passes nearest to the middle of, for its size, or null. **/
	public function point(from:Vec3, along:Vec3):Null<Lying> {
		var best = 1.0, found:Null<Lying> = null;
		for (one in all) {
			final dx = one.x - from.x, dy = 0.1 - from.y, dz = one.z - from.z, t = dx * along.x + dy * along.y + dz * along.z;
			final ox = dx - along.x * t, oy = dy - along.y * t, oz = dz - along.z * t, off = Math.sqrt(ox * ox + oy * oy + oz * oz) / one.radius;
			if (t > 0 && off < best) {
				best = off;
				found = one;
			}
		}
		return found;
	}

	static function place(one:Lying) {
		final part = one.fallen / FALLS;
		one.actor.setPosition(one.fromX + (one.x - one.fromX) * part, 4 * RISES * part * (1 - part), one.fromZ + (one.z - one.fromZ) * part);
	}

	// Returns a place near one that is apart from what lies there and has no wall between, going around it farther and farther out.
	function clear(x:Float, z:Float):{x:Float, z:Float} {
		final start = Rng.GLOBAL.nextRange(0, 2 * Math.PI);
		for (i in 0...400) {
			final far = 0.45 * Math.sqrt(i + 1), angle = start + i * TURN, dx = Math.cos(angle), dz = Math.sin(angle);
			final to = {x: x + dx * far, z: z + dz * far};
			if (isApart(to.x, to.z) && (layer : Collider).castRay(x, 0.3, z, dx, 0, dz, far + CLEAR, Room.SOLID, actors, hits) == 0)
				return to;
		}
		return {x: x, z: z};
	}

	function isApart(x:Float, z:Float):Bool {
		for (one in all)
			if ((one.x - x) * (one.x - x) + (one.z - z) * (one.z - z) < APART * APART)
				return false;
		return true;
	}

	static function gear():Carried {
		final weights:haxe.DynamicAccess<Float> = {}, rows = Table.shared.rarities;
		for (name => row in rows)
			weights[name] = row.weight;
		final rarity = pick(weights);
		final fits = Table.names(Table.shared.items).filter(id -> {
			final item = Table.shared.items[id];
			return item.slot != null && (item.rarity == null || item.rarity == rarity);
		});
		return {id: fits[Rng.GLOBAL.nextInt(0, fits.length - 1)], rarity: rarity};
	}

	/** Returns a name by its weight. **/
	static function pick(weights:haxe.DynamicAccess<Float>):String {
		final names = Table.names(weights);
		var sum = 0.0;
		for (name in names)
			sum += weights[name];
		var at = Rng.GLOBAL.nextFloat() * sum;
		for (name in names) {
			at -= weights[name];
			if (at < 0)
				return name;
		}
		return names[names.length - 1];
	}
}
