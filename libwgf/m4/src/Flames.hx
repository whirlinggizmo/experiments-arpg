import wgf.*;

/** A flame's place, its wall's yaw in degrees where that wall opens, or null. **/
private typedef Flame = {at:Array<Float>, yaw:Null<Float>}

/** The flames on the torches and the candles, where assets/m4.json says each piece burns. They are drawn alone: the light is Lights'. **/
class Flames {
	// Flames farther from the hero than this aren't fed, as they are out of the camera's view.
	static inline final NEAR = 17.0;

	/** Where the torches burn. **/
	public final torches:Array<Flame> = [];

	final candles:Array<Flame> = [];
	final fire:Emitter3d;
	final wicks:Emitter3d;
	var fireTime = 0.0;
	var wickTime = 0.0;

	public function new(layer:Layer3d) {
		final at = Keep.shared.flames;
		for (p in Keep.shared.props) {
			final places:Null<Array<Array<Float>>> = Reflect.field(at, p.piece);
			if (places == null)
				continue;
			final yaw = p.yaw_degrees * Math.PI / 180, sin = Math.sin(yaw), cos = Math.cos(yaw);
			final torch = p.piece == "Torch_Metal";
			for (f in places) {
				final at = [p.at[0] + f[0] * cos + f[2] * sin, p.at[1] + f[1], p.at[2] - f[0] * sin + f[2] * cos];
				(torch ? torches : candles).push({at: at, yaw: p.opens == true ? p.yaw_degrees : null});
			}
		}
		final glow = Texture.create("keep/Glow.png");
		fire = emitter(layer, glow, 0.35, 0.6, 0.34, 0.05, 1.1);
		wicks = emitter(layer, glow, 0.18, 0.28, 0.085, 0.02, 0.28);
		fire.setMax(torches.length * 40);
		wicks.setMax(candles.length * 8);
		Resource.release(glow);
	}

	static function emitter(layer:Layer3d, glow:Texture, least:Float, most:Float, from:Float, to:Float, speed:Float):Emitter3d {
		final e = Emitter3d.create();
		e.setParent(layer);
		e.setTexture(glow);
		e.setLife(least, most);
		e.setSize(from, to, 0.3);
		e.setColor(Color.make(255, 190, 90, 200), Color.make(255, 60, 10, 0));
		e.setVelocity(0, speed, 0, 0.25, 0.4);
		e.setAlphaMode(AlphaMode.ADD, 0);
		return e;
	}

	/** Feeds the flames near the hero, a particle each at a steady rate. **/
	public function show(delta:Float, x:Float, z:Float, room:Room) {
		fireTime += delta;
		while (fireTime >= 0.03) {
			fireTime -= 0.03;
			feed(fire, torches, x, z, room);
		}
		wickTime += delta;
		while (wickTime >= 0.06) {
			wickTime -= 0.06;
			feed(wicks, candles, x, z, room);
		}
		if (fireTime > 1 || wickTime > 1)
			fireTime = wickTime = 0;
	}

	// A flame whose holder is in the hole isn't fed, so it doesn't hang in the air.
	static function feed(emitter:Emitter3d, places:Array<Flame>, x:Float, z:Float, room:Room)
		for (place in places) {
			final p = place.at;
			final burns = place.yaw == null || !room.isOpen(p[0], p[1], p[2], place.yaw);
			if (burns && Math.abs(p[0] - x) < NEAR && Math.abs(p[2] - z) < NEAR)
				emitter.burstAt(1, p[0], p[1], p[2]);
		}
}
