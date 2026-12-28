import helix.gyre.Decal3d;
import helix.gyre.Resources;
import helix.gyre.SceneLayer3d;
import helix.math.Quaternion;

/** The blood and the soot laid on the hall (docs/SPEC.md, `decals` of assets/m4.json): a splash behind the monster a blow lands on, a pool that
	spreads under one that dies, and the scorches that lie from the start. A stain fades out once it is old, and past the file's most, the oldest is
	used again. The characters leave them out, by their decal layer. */
class Blood {
	/** The decal layer of the characters. */
	public static inline final CHARACTERS = 2;

	// The floor's tile is drawn in parts this wide (docs/SPEC.md), and at the full quality each shows 8 decals (Decal3d), the last in the tree.
	// The stains on a part that aren't fading are this many at most with its scorches, so there is room for those on their way out, and those
	// past it fade in HURRIES seconds, the oldest first.
	static inline final PART = 2.;
	static inline final MOST_ON_PART = 7;
	static inline final HURRIES = .5;

	static final data = Keep.shared.decals;

	final layer:SceneLayer3d;
	final resources:Resources;
	final limited:Bool;
	final stains:Array<Stain> = [];
	// The stain used next, and how many there have been, by which the pictures, sizes and turns vary, the same in every run.
	var next = 0;
	var count = 0;

	/** Loads the pictures.

		@param resources  The scene's resources. */
	public static function load(resources:Resources):Void
		for (picture in data.hit.pictures.concat(data.death.pictures).concat([for (one in data.scorches) one.picture]))
			resources.loadImageData(file(picture));

	static function file(picture:String):String
		return 'assets/keep/$picture.png';

	/** Lays the scorches.

		@param layer  The hall's layer.
		@param resources  The scene's resources.
		@param limited  Whether a part of the floor shows a few decals alone, as at the full quality. */
	public function new(layer:SceneLayer3d, resources:Resources, limited:Bool) {
		this.layer = layer;
		this.limited = limited;
		this.resources = resources;
		for (one in data.scorches) {
			var scorch = lay(one.picture, one.size, one.roughness);
			scorch.transform.position.set(one.at[0], one.at[1], one.at[2]);
			Quaternion.fromAxisAngle(0, 1, 0, one.yaw_degrees * Math.PI / 180, scorch.transform.rotation);
		}
	}

	/** Lays a stain against the wall nearest a place of those that open, so what draws one there is compiled before the fight.

		@param x  A place in view.
		@param z  A place in view.
		@return  The stain, for the caller to remove, or null in a hall without such a wall. */
	public function warm(x:Float, z:Float):Null<Decal3d> {
		var nearest:Null<Array<Float>> = null, least = 0.;
		for (wall in Keep.shared.walls)
			if (wall.opens == true) {
				var dx = wall.at[0] - x, dz = wall.at[2] - z;
				if (nearest == null || dx * dx + dz * dz < least) {
					nearest = wall.at;
					least = dx * dx + dz * dz;
				}
			}
		if (nearest == null)
			return null;
		var decal = lay(data.hit.pictures[0], 4, data.roughness);
		decal.transform.position.set(nearest[0], nearest[1], nearest[2]);
		return decal;
	}

	/** Lays a blow's blood behind a monster that lives through it.

		@param x  The monster's place.
		@param floor  The floor's height under it.
		@param z  The monster's place.
		@param fromX  The place the blow came from.
		@param fromZ  The place the blow came from. */
	public function splash(x:Float, floor:Float, z:Float, fromX:Float, fromZ:Float):Void {
		var dx = x - fromX, dz = z - fromZ;
		var length = Math.max(1e-6, Math.sqrt(dx * dx + dz * dz)), ahead = data.hit.ahead;
		// The picture's top, -z, is the way the blood was thrown.
		stain(data.hit.pictures, data.hit.size, false, x + dx / length * ahead, floor, z + dz / length * ahead,
			Math.atan2(-dx, -dz) + (vary(3) - .5) * .5);
	}

	/** Lays the pool of a monster that died.

		@param x  The monster's place.
		@param floor  The floor's height under it.
		@param z  The monster's place. */
	public function pool(x:Float, floor:Float, z:Float):Void
		stain(data.death.pictures, data.death.size, true, x, floor, z, vary(3) * 2 * Math.PI);

	/** Lays a stain that stays, whole, for the still test.

		@param picture  Its picture.
		@param size  Its width.
		@param at  Its place, x, y and z.
		@param yaw  Its turn, in radians. */
	public function place(picture:String, size:Float, at:Array<Float>, yaw:Float):Void {
		var one = new Stain(lay(picture, size, data.roughness));
		one.age = Math.NEGATIVE_INFINITY;
		one.size = size;
		one.decal.tint = tint(1);
		one.decal.transform.position.set(at[0], at[1], at[2]);
		Quaternion.fromAxisAngle(0, 1, 0, yaw, one.decal.transform.rotation);
		stains.push(one);
	}

	/** Spreads the pools and fades the old stains.

		@param delta  The seconds since the last frame, by the game's clock. */
	public function show(delta:Float):Void
		for (one in stains) {
			if (!one.decal.visible)
				continue;
			one.age += delta;
			if (one.spreads) {
				var t = Math.min(1, one.age / data.death.grow_seconds);
				one.decal.width = one.decal.height = one.size * (data.death.from + (1 - data.death.from) * (1 - (1 - t) * (1 - t)));
				one.spreads = t < 1;
			}
			var left = 1 - (one.age - data.stays_seconds) / data.fade_seconds;
			if (one.hurried > 0) {
				one.hurried -= delta;
				left = Math.min(left, one.hurried / HURRIES);
			}
			if (left <= 0)
				one.decal.visible = false;
			else if (left < 1)
				one.decal.tint = tint(left);
		}

	/** Returns how many stains lie on the floor.

		@return  The count, without the scorches. */
	public function countShown():Int {
		var shown = 0;
		for (one in stains)
			if (one.decal.visible)
				shown++;
		return shown;
	}

	function stain(pictures:Array<String>, sizes:Array<Float>, spreads:Bool, x:Float, y:Float, z:Float, yaw:Float):Void {
		var picture = pictures[count % pictures.length], size = sizes[0] + (sizes[1] - sizes[0]) * vary(7);
		count++;
		if (stains.length < data.most)
			stains.push(new Stain(lay(picture, size, data.roughness)));
		var one = stains[next];
		next = (next + 1) % data.most;
		one.age = one.hurried = 0;
		one.order = count;
		one.size = size;
		one.spreads = spreads;
		var decal = one.decal;
		decal.imageHandle = resources.loadImageData(file(picture));
		decal.tint = tint(1);
		decal.visible = true;
		decal.width = decal.height = spreads ? size * data.death.from : size;
		decal.transform.position.set(x, y, z);
		// The newest is the last in the tree, so it is on top.
		layer.root.add(decal);
		if (limited)
			makeRoom(x, z, size);
		Quaternion.fromAxisAngle(0, 1, 0, yaw, decal.transform.rotation);
	}

	// The oldest stains hurried out of each part of the floor a stain of a size at a place is on, where there are too many.
	function makeRoom(x:Float, z:Float, size:Float):Void {
		var reach = size * Math.sqrt(.5);
		for (i in part(x - reach)...part(x + reach) + 1)
			for (k in part(z - reach)...part(z + reach) + 1) {
				var left = i * PART, top = k * PART, room = MOST_ON_PART;
				for (scorch in data.scorches)
					if (touches(scorch.at[0], scorch.at[2], scorch.size, left, top))
						room--;
				while (true) {
					var there = 0, oldest:Null<Stain> = null;
					for (one in stains) {
						var p = one.decal.transform.position;
						if (!one.decal.visible || one.hurried > 0 || !touches(p.x, p.z, one.size, left, top))
							continue;
						there++;
						if (oldest == null || one.order < oldest.order)
							oldest = one;
					}
					if (there <= room || there <= 1)
						break;
					oldest.hurried = HURRIES;
				}
			}
	}

	// The part of the floor a place is on, along x or z: the tiles' edges are whole parts from the origin.
	static function part(at:Float):Int
		return Math.floor(at / PART);

	// Whether a decal of a size at a place reaches a part of the floor, by its least x and z.
	static function touches(x:Float, z:Float, size:Float, left:Float, top:Float):Bool {
		var reach = size * Math.sqrt(.5);
		return x + reach > left && x - reach < left + PART && z + reach > top && z - reach < top + PART;
	}

	function lay(picture:String, size:Float, roughness:Float):Decal3d {
		var decal = layer.root.add(new Decal3d(resources.loadImageData(file(picture)), size, size, data.reach));
		decal.roughness = roughness;
		decal.decalMask = ~CHARACTERS;
		return decal;
	}

	// The blood's color, as much of it as is left.
	static function tint(left:Float):Int
		return (Math.round(255 * left) << 24) | (Data.color(data.color) & 0xffffff);

	// A number from 0 to 1 for the stain to come, another for each kind.
	function vary(kind:Int):Float
		return (count * .618034 + kind * .37) % 1;
}

/** A stain: its decal, its age in seconds, how wide it is, whether it still spreads, its place in their order, and the seconds it has left once it
	is hurried out, 0 before. */
private class Stain {
	public final decal:Decal3d;
	public var age = 0.;
	public var size = 0.;
	public var spreads = false;
	public var order = 0;
	public var hurried = 0.;

	public function new(decal:Decal3d)
		this.decal = decal;
}
