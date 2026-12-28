import wgf.*;

/** A stain in use: its decal, the seconds it has lain there, how wide it is, whether it spreads, its place, how far it reaches from there along x and z, and the seconds it has left once it makes room for others. **/
private typedef Stain = {
	decal:Decal3d,
	age:Float,
	size:Float,
	spreads:Bool,
	x:Float,
	z:Float,
	reach:Float,
	leaves:Null<Float>
}

/**
	The blood on the floor, and the soot, as assets/m4.json has them: a splash where a blow lands, thrown away from the hero, and a pool that spreads under the dead. They dry up after a while,
	past `most` the oldest is used again, and where many lie on one part of the floor the oldest there fades first. They are laid on the hall alone, not on who walks over them.
**/
class Blood {
	/** The decal layer of the characters, which the floor's stains leave out. **/
	public static inline final BODIES = 2;

	static final data = Keep.shared.decals;

	// A part of the floor (2 m square, from even places) shows MOST stains, libwgf's own most, the soot too, and cuts off any others at its edge. So past CROWDED, the oldest
	// one there fades over LEAVES seconds, and past MOST it goes at once, whole.
	static inline final PART = 2.0;
	static inline final MOST = 8;
	static inline final CROWDED = 6;
	static inline final LEAVES = 0.8;

	final layer:Layer3d;
	// The options are for trying others.
	public final color = Data.color(App.hasOption("blood_color") ? "#" + App.getOption("blood_color") : data.color);
	public final roughness = App.getOptionFloat("blood_roughness", data.roughness);
	final splashes:Array<Texture>;
	final pools:Array<Texture>;
	final stains:Array<Stain> = [];
	// The stain to use next, and how many there have been, which the pictures, sizes and turns go by, so that every run has the same.
	var next = 0;
	var count = 0;

	public function new(layer:Layer3d) {
		this.layer = layer;
		apply();
		splashes = [for (name in data.hit.pictures) Loads.texture('keep/$name.png')];
		pools = [for (name in data.death.pictures) Loads.texture('keep/$name.png')];
		for (one in data.scorches) {
			final picture = Loads.texture('keep/${one.picture}.png'), decal = lay(picture, one.roughness);
			Resource.release(picture);
			decal.setSize(one.size, data.reach, one.size);
			decal.setPosition(one.at[0], one.at[1], one.at[2]);
			decal.setRotation(0, one.yaw_degrees * Math.PI / 180, 0);
		}
	}

	/** Draws the decals as Quality has them. **/
	public function apply()
		layer.setDecalMode(switch Quality.text("decals") {
			case "full": DecalMode.FULL;
			case "simple": DecalMode.SIMPLE;
			default: DecalMode.NONE;
		});

	/** Lays a blow's blood behind who it hit, at (`x`, `z`) on the floor at `y`, away from (`fromX`, `fromZ`). **/
	public function splash(x:Float, y:Float, z:Float, fromX:Float, fromZ:Float) {
		final dx = x - fromX, dz = z - fromZ, far = Math.max(1e-6, Math.sqrt(dx * dx + dz * dz)), ahead = data.hit.ahead;
		// The picture's top, -z, is the way it was thrown.
		stain(splashes, data.hit.size, false, x + dx / far * ahead, y, z + dz / far * ahead, Math.atan2(-dx, -dz) + (part(3) - 0.5) * 0.5);
	}

	/** Lays the pool of one that died at (`x`, `z`), on the floor at `y`. **/
	public function pool(x:Float, y:Float, z:Float)
		stain(pools, data.death.size, true, x, y, z, part(3) * 2 * Math.PI);

	/** Lays a stain that stays, whole, for the still test. **/
	public function lie(picture:String, x:Float, y:Float, z:Float, size:Float, yaw:Float) {
		final splash = data.hit.pictures.indexOf(picture), pool = data.death.pictures.indexOf(picture);
		final decal = lay(splash >= 0 ? splashes[splash] : pools[pool], roughness);
		decal.setTint(color);
		decal.setSize(size, data.reach, size);
		decal.setPosition(x, y, z);
		decal.setRotation(0, yaw, 0);
		stains.push({decal: decal, age: 0, size: size, spreads: false, x: x, z: z, reach: 0, leaves: null});
	}

	/** Has the pools spread and the old stains fade. **/
	public function show(delta:Float) {
		for (one in stains) {
			if (!one.decal.isVisible())
				continue;
			one.age += delta;
			if (one.spreads && one.age < data.death.grow_seconds + delta) {
				final t = Math.min(1, one.age / data.death.grow_seconds), size = one.size * (data.death.from + (1 - data.death.from) * (1 - (1 - t) * (1 - t)));
				one.decal.setSize(size, data.reach, size);
			}
			var left = Math.min(1, 1 - (one.age - data.stays_seconds) / data.fade_seconds);
			if (one.leaves != null) {
				one.leaves -= delta;
				left = Math.min(left, one.leaves / LEAVES);
			}
			if (left <= 0)
				one.decal.setVisible(false);
			else if (left < 1)
				one.decal.setTint(Color.withAlpha(color, Math.round(255 * left)));
		}
	}

	/** Returns how many stains show. **/
	public function countShown():Int {
		var shown = 0;
		if (layer.getDecalMode() == DecalMode.NONE)
			return 0;
		for (one in stains)
			if (one.decal.isVisible())
				shown++;
		return shown;
	}

	function stain(pictures:Array<Texture>, sizes:Array<Float>, spreads:Bool, x:Float, y:Float, z:Float, yaw:Float) {
		final picture = pictures[count % pictures.length], size = sizes[0] + (sizes[1] - sizes[0]) * part(7);
		count++;
		if (stains.length < data.most)
			stains.push({
				decal: lay(picture, roughness),
				age: 0,
				size: 0,
				spreads: false,
				x: 0,
				z: 0,
				reach: 0,
				leaves: null
			});
		final one = stains[next];
		next = (next + 1) % data.most;
		one.age = 0;
		one.size = size;
		one.spreads = spreads;
		one.x = x;
		one.z = z;
		one.reach = size / 2 * (Math.abs(Math.cos(yaw)) + Math.abs(Math.sin(yaw)));
		one.leaves = null;
		one.decal.setTexture(picture);
		one.decal.setTint(color);
		one.decal.setVisible(true);
		final now = spreads ? size * data.death.from : size;
		one.decal.setSize(now, data.reach, now);
		one.decal.setPosition(x, y, z);
		one.decal.setRotation(0, yaw, 0);
		thin(one);
	}

	// Makes room on each part of the floor that a new stain reaches.
	function thin(added:Stain) {
		for (px in Math.floor((added.x - added.reach) / PART)...Math.floor((added.x + added.reach) / PART) + 1)
			for (pz in Math.floor((added.z - added.reach) / PART)...Math.floor((added.z + added.reach) / PART) + 1) {
				final here = stains.filter(one -> one.decal.isVisible() && isOn(one.x, one.z, one.reach, px, pz));
				here.sort((a, b) -> a.age < b.age ? 1 : a.age > b.age ? -1 : 0);
				var soot = 0;
				for (one in data.scorches)
					// As wide as it can be, turned.
					if (isOn(one.at[0], one.at[2], one.size * 0.7072, px, pz))
						soot++;
				while (here.length + soot > MOST)
					here.shift().decal.setVisible(false);
				for (i in 0...here.length + soot - CROWDED)
					if (here[i].leaves == null)
						here[i].leaves = LEAVES;
			}
	}

	static function isOn(x:Float, z:Float, reach:Float, px:Int, pz:Int):Bool
		return x + reach > px * PART && x - reach < (px + 1) * PART && z + reach > pz * PART && z - reach < (pz + 1) * PART;

	function lay(picture:Texture, roughness:Float):Decal3d {
		final decal = Decal3d.create(picture);
		decal.setParent(layer);
		decal.setRoughness(roughness);
		decal.setDecalMask(~BODIES);
		return decal;
	}

	// A number from 0 to 1 for the stain to come, another for each `kind`.
	inline function part(kind:Int):Float
		return (count * 0.618034 + kind * 0.37) % 1;
}
