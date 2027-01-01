import helix.gyre.ParticleEmitter3d;
import helix.gyre.Resources;
import helix.gyre.SceneLayer3d;
import helix.math.Random;
import Keep.PuffData;

/** What hangs in the hall's air, lit by its lights (docs/SPEC.md, `smoke` and `dust` of assets/m4.json): the smoke over each torch, and the
	dust some of the monsters throw up from the floor as they fall dead on it and as they rise out of it. */
class Smoke {
	static inline final PICTURE = "assets/keep/Smoke.png";
	// How far a speed is from the file's, as a share of it.
	static inline final VARIES = .4;
	// The dust starts this far over the floor.
	static inline final LIFT = .08;
	// The falls whose dust is in the air at once, each an emitter of its own, so near dust is drawn over far dust. The oldest one's is used
	// again.
	static inline final FALLS = 12;

	// Torches farther from the hero than this, along x or z, don't smoke, as the flames aren't fed there (Flames).
	static inline final NEAR = 17.;

	static final data = Keep.shared;

	final hall:Hall;
	final plumes:Array<Plume> = [];
	final dusts:Array<ParticleEmitter3d> = [];
	// Which falls have dust and where it starts.
	final random:Random;
	var next = 0;

	/** Loads the picture.

		@param resources  The scene's resources. */
	public static function load(resources:Resources):Void
		resources.loadImageData(PICTURE);

	/** Creates them, the smoke already risen.

		@param world  The layer they are in.
		@param hall  The hall, whose open walls' torches don't smoke in the hole.
		@param resources  The scene's resources.
		@param random  What chooses the falls. */
	public function new(world:SceneLayer3d, hall:Hall, resources:Resources, random:Random) {
		this.random = random;
		this.hall = hall;
		for (flame in Flames.find(Flames.TORCH)) {
			var emitter = world.root.add(puffs(data.smoke, Math.ceil(data.smoke.rate * data.smoke.life[1]) + 1, resources));
			emitter.transform.position.set(flame.x, flame.y + data.smoke.above, flame.z);
			emitter.particlesPerSecond = data.smoke.rate;
			emitter.advance(data.smoke.life[1]);
			plumes.push(new Plume(emitter, flame));
		}
		for (_ in 0...FALLS) {
			var emitter = world.root.add(puffs(data.dust, data.dust.count, resources));
			emitter.particlesPerSecond = 0;
			emitter.drag = data.dust.drag;
			dusts.push(emitter);
		}
	}

	/** Takes the smoke and the dust out of the hall, for the still test. */
	public function clear():Void
		for (emitter in [for (plume in plumes) plume.emitter].concat(dusts))
			emitter.visible = false;

	static function puffs(look:PuffData, most:Int, resources:Resources):ParticleEmitter3d {
		var emitter = new ParticleEmitter3d(most), color = Data.color(look.color) & 0xffffff;
		emitter.imageHandle = resources.loadImageData(PICTURE);
		emitter.columnCount = emitter.rowCount = 4;
		emitter.lit = true;
		emitter.blend = Alpha;
		emitter.minLifetime = look.life[0];
		emitter.maxLifetime = look.life[1];
		emitter.size = look.size[0];
		emitter.endScale = look.size[1] / look.size[0];
		emitter.sizeVariation = .3;
		emitter.angleVariation = Math.PI;
		emitter.minSpeed = look.speed * (1 - VARIES);
		emitter.maxSpeed = look.speed * (1 + VARIES);
		emitter.spread = look.spread;
		emitter.color = Math.round(255 * look.alpha) << 24 | color;
		emitter.endColor = color;
		emitter.fadeIn = look.thickest;
		return emitter;
	}

	/** Throws up the dust of the monsters that land or break out of the floor in a tick.

		@param monsters  The monsters.
		@param step  The tick's seconds. */
	public function tick(monsters:Array<Monster>, step:Float):Void
		for (monster in monsters) {
			var fall = switch monster.doing {
				case Dead: data.dust.falls[monster.index % data.dust.falls.length];
				case Rising: data.dust.rises;
				default: continue;
			}
			if (monster.since < fall.seconds || monster.since - step >= fall.seconds || !random.nextBool(data.dust.chance))
				continue;
			var p = monster.transform.position;
			puff(p.x + Math.sin(monster.facing) * fall.ahead, p.y - Data.shared.agent.height / 2, p.z + Math.cos(monster.facing) * fall.ahead);
		}

	function puff(x:Float, floor:Float, z:Float):Void {
		var emitter = dusts[next], around = data.dust.around;
		next = (next + 1) % FALLS;
		for (_ in 0...data.dust.count)
			emitter.burst(1, x + random.nextRange(-around, around), floor + LIFT, z + random.nextRange(-around, around));
	}

	/** Has the torches near the hero smoke, but one whose wall is in the hole.

		@param x  The hero's x.
		@param z  The hero's z. */
	public function show(x:Float, z:Float):Void
		for (one in plumes) {
			var near = Math.abs(one.flame.x - x) < NEAR && Math.abs(one.flame.z - z) < NEAR;
			one.emitter.particlesPerSecond = !near || one.flame.yaw != null && hall.isOpen(one.flame.x, one.flame.y, one.flame.z, one.flame.yaw) ? 0 : data.smoke.rate;
		}
}

/** A torch's smoke, and where it burns. */
private class Plume {
	public final emitter:ParticleEmitter3d;
	public final flame:Flames.Flame;

	public function new(emitter:ParticleEmitter3d, flame:Flames.Flame) {
		this.emitter = emitter;
		this.flame = flame;
	}
}
