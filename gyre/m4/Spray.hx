import helix.gyre.ParticleEmitter3d;
import helix.gyre.Resources;
import helix.gyre.SceneLayer3d;
import helix.math.Quaternion;
import helix.math.Random;
import helix.math.Vector3;

/** The blood that flies from some of the monsters as they die, away from the hero (docs/SPEC.md, `spray` of assets/m4.json): drops lit by the
	hall's lights, which fall to the floor. */
class Spray {
	static inline final PICTURE = "assets/keep/Spray.png";
	// The deaths whose blood is in the air at once, each an emitter of its own, so near drops are drawn over far ones. The oldest one's is
	// used again.
	static inline final DEATHS = 12;

	static final data = Keep.shared.spray;

	final emitters:Array<ParticleEmitter3d> = [];
	// Which deaths have it and where the drops start.
	final random:Random;
	final place = new Vector3();
	var next = 0;

	/** Loads the picture.

		@param resources  The scene's resources. */
	public static function load(resources:Resources):Void
		resources.loadImageData(PICTURE);

	/** Creates the emitters.

		@param world  The layer they are in.
		@param resources  The scene's resources.
		@param random  What chooses the deaths. */
	public function new(world:SceneLayer3d, resources:Resources, random:Random) {
		this.random = random;
		for (_ in 0...DEATHS) {
			var emitter = world.root.add(new ParticleEmitter3d(data.count));
			emitter.particlesPerSecond = 0;
			emitter.imageHandle = resources.loadImageData(PICTURE);
			emitter.columnCount = emitter.rowCount = 2;
			emitter.frameOrder = Random;
			emitter.lit = true;
			emitter.blend = Alpha;
			emitter.minLifetime = data.life[0];
			emitter.maxLifetime = data.life[1];
			emitter.size = data.size;
			emitter.sizeVariation = data.size_varies;
			emitter.minSpeed = data.speed[0];
			emitter.maxSpeed = data.speed[1];
			emitter.spread = data.spread;
			emitter.gravity = -data.gravity;
			emitter.stretchSeconds = data.stretch_seconds;
			emitter.color = emitter.endColor = Data.color(data.color);
			emitters.push(emitter);
		}
	}

	/** Draws one drop where it isn't seen, so its picture is on the GPU before the first death.

		@param at  A place in view. */
	public function warm(at:Vector3):Void
		emitters[0].burst(1, at.x, at.y, at.z);

	/** Throws the blood of a monster that died, for some of them.

		@param x  The monster's place.
		@param floor  The floor's height under it.
		@param z  The monster's place.
		@param fromX  The place the blow came from.
		@param fromZ  The place the blow came from. */
	public function throwFrom(x:Float, floor:Float, z:Float, fromX:Float, fromZ:Float):Void {
		if (!random.nextBool(data.chance))
			return;
		var emitter = emitters[next];
		next = (next + 1) % DEATHS;
		// Its up direction leaned from straight up to the way the blood goes, away from the hero.
		Quaternion.fromAxisAngle(z - fromZ, 0, fromX - x, (90 - data.rise_degrees) * Math.PI / 180, emitter.transform.rotation);
		for (_ in 0...data.count) {
			random.nextInSphere(data.around, place);
			emitter.burst(1, x + place.x, floor + data.height + place.y, z + place.z);
		}
	}
}
