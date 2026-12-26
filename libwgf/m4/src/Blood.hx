import wgf.*;

/** A stain in use: its decal, the seconds it has lain there, how wide it is, and whether it spreads. **/
private typedef Stain = {
	decal:Decal3d,
	age:Float,
	size:Float,
	spreads:Bool
}

/**
	The blood on the floor, and the soot, as assets/m4.json has them: a splash where a blow lands, thrown away from the hero, and a pool that spreads under the dead. They dry up after a while,
	and past `most` the oldest is used again. They are laid on the hall alone, not on who walks over them.
**/
class Blood {
	/** The decal layer of the characters, which the floor's stains leave out. **/
	public static inline final BODIES = 2;

	static final data = Keep.shared.decals;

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
		layer.setDecalMode(switch Quality.text("decals") {
			case "full": DecalMode.FULL;
			case "simple": DecalMode.SIMPLE;
			default: DecalMode.NONE;
		});
		splashes = [for (name in data.hit.pictures) Texture.create('keep/$name.png')];
		pools = [for (name in data.death.pictures) Texture.create('keep/$name.png')];
		for (one in data.scorches) {
			final picture = Texture.create('keep/${one.picture}.png'), decal = lay(picture, one.roughness);
			Resource.release(picture);
			decal.setSize(one.size, data.reach, one.size);
			decal.setPosition(one.at[0], one.at[1], one.at[2]);
			decal.setRotation(0, one.yaw_degrees * Math.PI / 180, 0);
		}
	}

	/** Lays a blow's blood behind who it hit, at (`x`, `z`) on the floor at `y`, away from (`fromX`, `fromZ`). **/
	public function splash(x:Float, y:Float, z:Float, fromX:Float, fromZ:Float) {
		final dx = x - fromX, dz = z - fromZ, far = Math.max(1e-6, Math.sqrt(dx * dx + dz * dz)), ahead = data.hit.ahead;
		// The picture's top, -z, is the way it was thrown.
		stain(splashes, data.hit.size, false, x + dx / far * ahead, y, z + dz / far * ahead, Math.atan2(-dx, -dz) + (part(3) - 0.5) * 0.5);
	}

	/** Lays the pool of one that died at (`x`, `z`), on the floor at `y`. **/
	public function pool(x:Float, y:Float, z:Float)
		stain(pools, data.death.size, true, x, y, z, part(3) * 2 * Math.PI);

	/** Has the pools spread and the old stains fade. **/
	public function show(delta:Float) {
		for (one in stains) {
			if (one.age > data.stays_seconds + data.fade_seconds)
				continue;
			one.age += delta;
			if (one.spreads && one.age < data.death.grow_seconds + delta) {
				final t = Math.min(1, one.age / data.death.grow_seconds), size = one.size * (data.death.from + (1 - data.death.from) * (1 - (1 - t) * (1 - t)));
				one.decal.setSize(size, data.reach, size);
			}
			final left = 1 - (one.age - data.stays_seconds) / data.fade_seconds;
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
				spreads: false
			});
		final one = stains[next];
		next = (next + 1) % data.most;
		one.age = 0;
		one.size = size;
		one.spreads = spreads;
		one.decal.setTexture(picture);
		one.decal.setTint(color);
		one.decal.setVisible(true);
		final now = spreads ? size * data.death.from : size;
		one.decal.setSize(now, data.reach, now);
		one.decal.setPosition(x, y, z);
		one.decal.setRotation(0, yaw, 0);
	}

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
