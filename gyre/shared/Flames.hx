import helix.gyre.ParticleEmitter3d;
import helix.gyre.SceneLayer3d;

/** The flames on the torches and the candles, where assets/m4.json states each piece burns. They are drawn alone: the light is Lamps'. */
class Flames {
	// Flames farther from the hero than this, along x or z, aren't fed, as they are out of the camera's view.
	static inline final NEAR = 17.;
	static final data = Keep.shared;

	/** The piece that is a torch. */
	public static inline final TORCH = "Torch_Metal";

	final hall:Hall;
	final torches:Fire;
	final wicks:Fire;

	/** Creates the flames.

		@param world  The layer they are in.
		@param hall  The hall, whose open walls' torches don't burn in the hole. */
	public function new(world:SceneLayer3d, hall:Hall) {
		this.hall = hall;
		torches = new Fire(.03, 40, .35, .6, .34, .05, 1.1);
		wicks = new Fire(.06, 8, .18, .28, .085, .02, .28);
		for (piece in data.flames.keys())
			for (flame in find(piece))
				(piece == TORCH ? torches : wicks).places.push(flame);
		for (fire in [torches, wicks])
			world.root.add(fire.light());
	}

	/** Returns where every piece of a kind burns.

		@param piece  The piece.
		@return  Its flames, in the file's order. */
	public static function find(piece:String):Array<Flame> {
		var found = [], places = data.flames.get(piece);
		for (prop in data.props) {
			if (prop.piece != piece || places == null)
				continue;
			var yaw = prop.yaw_degrees * Math.PI / 180, sin = Math.sin(yaw), cos = Math.cos(yaw);
			for (f in places)
				found.push({
					x: prop.at[0] + f[0] * cos + f[2] * sin,
					y: prop.at[1] + f[1],
					z: prop.at[2] - f[0] * sin + f[2] * cos,
					yaw: prop.opens == true ? prop.yaw_degrees : null
				});
		}
		return found;
	}

	/** Feeds the flames near the hero.

		@param delta  The frame's seconds.
		@param x  The hero's x.
		@param z  The hero's z. */
	public function feed(delta:Float, x:Float, z:Float):Void
		for (fire in [torches, wicks]) {
			fire.waited = Math.min(fire.waited + delta, .1);
			while (fire.waited >= fire.every) {
				fire.waited -= fire.every;
				for (p in fire.places)
					if (Math.abs(p.x - x) < NEAR && Math.abs(p.z - z) < NEAR && (p.yaw == null || !hall.isOpen(p.x, p.y, p.z, p.yaw)))
						fire.emitter.burst(1, p.x, p.y, p.z);
			}
		}
}

/** Where a flame burns, and its wall's yaw in degrees where that wall opens, or null. */
typedef Flame = {
	x:Float,
	y:Float,
	z:Float,
	yaw:Null<Float>
}

/** The flames of one kind: a particle each at a steady rate, from one emitter. */
private class Fire {
	public final every:Float;
	public final places:Array<Flame> = [];
	public var emitter:ParticleEmitter3d;
	public var waited = 0.;

	final alive:Int;
	final life:Array<Float>;
	final size:Array<Float>;
	final speed:Float;

	public function new(every:Float, alive:Int, least:Float, most:Float, from:Float, to:Float, speed:Float) {
		this.every = every;
		this.alive = alive;
		life = [least, most];
		size = [from, to];
		this.speed = speed;
	}

	// The emitter, once the places are known.
	public function light():ParticleEmitter3d {
		emitter = new ParticleEmitter3d(places.length * alive);
		emitter.particlesPerSecond = 0;
		emitter.minLifetime = life[0];
		emitter.maxLifetime = life[1];
		emitter.size = size[0];
		emitter.endScale = size[1] / size[0];
		emitter.minSpeed = speed * .6;
		emitter.maxSpeed = speed * 1.4;
		emitter.spread = .25;
		emitter.color = 0xc8ffbe5a;
		emitter.endColor = 0x00ff3c0a;
		emitter.blend = Add;
		return emitter;
	}
}
