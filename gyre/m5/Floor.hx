import helix.geometry.Ray3d;
import helix.gyre.ColliderHit3d;
import helix.gyre.Model3d;
import helix.gyre.Node3d;
import helix.gyre.Resources;
import helix.gyre.SceneLayer3d;
import helix.math.Random;
import Labels.Label;
import Table.Carried;

/** What lies on the hall's floor: the items and the gold, where each falls and lands, and its label. */
class Floor {
	/** Gets what lies there. */
	public final all:Array<Lying> = [];

	// The colliders' group of the hall, and the turn from one place tried for a drop to the next.
	static inline final SOLID = 1;
	static inline final TURN = 2.399963;

	final ray = new Ray3d();
	final hit = new ColliderHit3d();
	final world:SceneLayer3d;
	final labels:Labels;
	final random:Random;
	// Each model that may lie there, merged into as few draws as its materials allow, by its name.
	final looks = new Map<String, Look>();

	/** Loads the models, for a scene's preload.

		@param resources  The application's.
		@param detail  The graphics level's: `low` or `high`. */
	public static function load(resources:Resources, detail:String):Void
		for (name in lyingNames())
			resources.loadModelData(file(name, detail));

	/** Creates it, empty.

		@param world  The hall's layer.
		@param labels  The labels.
		@param resources  The application's, the models loaded.
		@param detail  The graphics level's: `low` or `high`.
		@param random  Which way each lies, and where drops land. */
	public function new(world:SceneLayer3d, labels:Labels, resources:Resources, detail:String, random:Random) {
		this.world = world;
		this.labels = labels;
		this.random = random;
		for (name in lyingNames())
			looks.set(name, new Look(name, new Model3d(resources.loadModelData(file(name, detail)))));
	}

	/** Lays an item, or gold, exactly at a place.

		@param item  The item, or null for gold.
		@param gold  How much gold.
		@param x  The place's x.
		@param z  The place's z.
		@return  What lies there. */
	public function lay(item:Null<Carried>, gold:Int, x:Float, z:Float):Lying {
		var shared = Table.shared, piles = shared.gold;
		var look = looks.get(item != null ? Table.item(item).model : gold >= piles.many.from ? piles.many.model : piles.model);
		var node = world.root.add(new Node3d()), model = node.add(look.create()), turn = random.nextFloat() * Math.PI;
		node.transform.position.set(x, 0, z);
		node.transform.rotation.set(0, Math.sin(turn), 0, Math.cos(turn));
		var name = item != null ? Table.item(item).name : '$gold gold';
		var color = Data.color(item != null ? shared.rarities.get(item.rarity).color : piles.color);
		var one = new Lying(item, gold, x, z, node, model, look.radius, labels.add(name, color, x, Labels.OVER, z, item != null));
		all.push(one);
		return one;
	}

	/** Takes away what lies there.

		@param one  What lies there. */
	public function remove(one:Lying):Void {
		all.remove(one);
		labels.remove(one.label);
		one.node.dispose();
	}

	/** Rolls a row of the table's drops, and has what it gives fall around a place.

		@param name  The row's name.
		@param x  The place's x.
		@param z  The place's z. */
	public function roll(name:String, x:Float, z:Float):Void {
		var row = Table.shared.drops.get(name);
		if (random.nextFloat() >= row.chance)
			return;
		for (_ in 0...row.rolls)
			switch pick(row.table) {
				case "gold": drop(null, row.gold[0] + random.nextInt(row.gold[1] - row.gold[0] + 1), x, z);
				case "gear": drop(pickGear(), 0, x, z);
				case id: drop({id: id, rarity: "common"}, 0, x, z);
			}
	}

	// The rarity first, then one of the items with a slot that may have it.
	function pickGear():Carried {
		var shared = Table.shared, weights:haxe.DynamicAccess<Float> = {};
		for (name => row in shared.rarities)
			weights.set(name, row.weight);
		var rarity = pick(weights);
		var fits = Table.names(shared.items).filter(id -> {
			var item = shared.items.get(id);
			return item.slot != null && (item.rarity == null || item.rarity == rarity);
		});
		return {id: random.pick(fits), rarity: rarity};
	}

	function pick(weights:haxe.DynamicAccess<Float>):String {
		var names = Table.names(weights);
		return names[random.pickWeighted([for (name in names) weights.get(name)])];
	}

	/** Has an item, or gold, fall from a place and land around it, apart from what lies there and clear of the walls.

		@param item  The item, or null for gold.
		@param gold  How much gold.
		@param x  The place's x.
		@param z  The place's z. */
	public function drop(item:Null<Carried>, gold:Int, x:Float, z:Float):Void {
		var toX = x, toZ = z, start = random.nextFloat() * 2 * Math.PI, play = Table.shared.play;
		for (i in 0...400) {
			var far = .45 * Math.sqrt(i + 1), angle = start + i * TURN, dx = Math.cos(angle), dz = Math.sin(angle);
			if (!isApart(x + dx * far, z + dz * far))
				continue;
			ray.origin.set(x, .3, z);
			ray.direction.set(dx, 0, dz);
			if (world.castRay(ray, far + play.drops_clear, SOLID, hit) != null)
				continue;
			toX = x + dx * far;
			toZ = z + dz * far;
			break;
		}
		var one = lay(item, gold, toX, toZ);
		one.fromX = x;
		one.fromZ = z;
		one.fallen = 0;
		one.place();
	}

	/** Goes on with what falls.

		@param delta  The frame's seconds. */
	public function show(delta:Float):Void
		for (one in all)
			if (one.fallen < 1) {
				one.fallen = Math.min(1, one.fallen + delta / Table.shared.play.fall_seconds);
				one.place();
			}

	/** Returns what a ray points at: the one its line passes nearest to the middle of, for its size, or null.

		@param ray  The ray. */
	public function find(ray:Ray3d):Null<Lying> {
		var best = 1., found:Null<Lying> = null, from = ray.origin, along = ray.direction;
		for (one in all) {
			var dx = one.x - from.x, dy = .1 - from.y, dz = one.z - from.z, t = dx * along.x + dy * along.y + dz * along.z;
			var ox = dx - along.x * t, oy = dy - along.y * t, oz = dz - along.z * t;
			var off = Math.sqrt(ox * ox + oy * oy + oz * oz) / one.radius;
			if (t > 0 && off < best) {
				best = off;
				found = one;
			}
		}
		return found;
	}

	/** Returns the one nearest to a place, the first of two as near, or null.

		@param x  The place's x.
		@param z  The place's z. */
	public function findNearest(x:Float, z:Float):Null<Lying> {
		var best = Math.POSITIVE_INFINITY, found:Null<Lying> = null;
		for (one in all) {
			var far = (one.x - x) * (one.x - x) + (one.z - z) * (one.z - z);
			if (far < best) {
				best = far;
				found = one;
			}
		}
		return found;
	}

	function isApart(x:Float, z:Float):Bool {
		var apart = Table.shared.play.drops_apart;
		for (one in all)
			if ((one.x - x) * (one.x - x) + (one.z - z) * (one.z - z) < apart * apart)
				return false;
		return true;
	}

	// The models that may lie there: each item's, and the gold's.
	static function lyingNames():Array<String> {
		var shared = Table.shared, names = [shared.gold.model, shared.gold.many.model];
		for (id in Table.names(shared.items)) {
			var name = shared.items.get(id).model;
			if (!names.contains(name))
				names.push(name);
		}
		return names;
	}

	static function file(name:String, detail:String):String {
		var look = Table.shared.models.get(name);
		return 'assets/${detail == "low" && look.low != null ? look.low : look.alone != null ? look.alone : look.file}';
	}
}

/** An item, or gold, on the floor. */
class Lying {
	public final item:Null<Carried>;
	public final gold:Int;
	public final x:Float;
	public final z:Float;
	public final node:Node3d;
	public final model:Model3d;
	public final label:Label;

	/** How near a ray passes to point at it, in meters. */
	public final radius:Float;

	/** Where it falls from, and how much of its fall is over, 0 to 1. */
	public var fromX:Float;

	public var fromZ:Float;
	public var fallen = 1.;

	public function new(item:Null<Carried>, gold:Int, x:Float, z:Float, node:Node3d, model:Model3d, radius:Float, label:Label) {
		this.item = item;
		this.gold = gold;
		this.x = x;
		this.z = z;
		this.node = node;
		this.model = model;
		this.radius = radius;
		this.label = label;
		fromX = x;
		fromZ = z;
	}

	/** Places it where its fall has it. */
	public function place():Void
		node.transform.position.set(fromX + (x - fromX) * fallen, 4 * Table.shared.play.fall_height * fallen * (1 - fallen), fromZ + (z - fromZ) * fallen);
}

/** How a model lies: what is held and a body's clothes on their flat side, the rest upright, around its place and on the floor. */
private class Look {
	/** Gets how near a ray passes to point at it, in meters. */
	public final radius:Float;

	final merged:Model3d;
	var x = 0.;
	var y = 0.;
	var z = 0.;
	// Its turn, a quarter about x or about z.
	var turnX = 0.;
	var turnZ = 0.;

	public function new(name:String, model:Model3d) {
		merged = Model3d.fromModels([model]);
		model.dispose();
		var box = merged.computeBounds();
		if (box == null)
			throw 'items.json: the model $name isn\'t loaded, or is empty';
		var look = Table.shared.models.get(name);
		var middleX = (box.minX + box.maxX) / 2, middleY = (box.minY + box.maxY) / 2, middleZ = (box.minZ + box.maxZ) / 2;
		x = -middleX;
		y = -box.minY;
		z = -middleZ;
		var lies = look.hold != null || look.wear == "body", across = box.maxX - box.minX;
		if (lies && box.maxZ - box.minZ > across)
			across = box.maxZ - box.minZ;
		radius = Math.max(.25, Math.min(.5, Math.max(across, box.maxY - box.minY) / 2));
		if (!lies)
			return;
		if (box.maxZ - box.minZ <= box.maxX - box.minX) {
			turnX = -Math.PI / 2;
			y = -box.minZ;
			z = middleY;
		} else {
			turnZ = Math.PI / 2;
			x = middleY;
			y = -box.minX;
		}
	}

	public function create():Model3d {
		var model = new Model3d(merged.modelHandle);
		model.transform.position.set(x, y, z);
		model.transform.rotation.set(Math.sin(turnX / 2), 0, Math.sin(turnZ / 2), Math.cos((turnX + turnZ) / 2));
		model.castShadowType = None;
		model.decalLayers = 0;
		return model;
	}
}
