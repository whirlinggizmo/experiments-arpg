import wgf.*;

/** A torch's smoke, and its wall's yaw in degrees where that wall opens, or null. **/
private typedef Plume = {emitter:Emitter3d, at:Array<Float>, yaw:Null<Float>}

/**
	What hangs in the hall's air, lit by its lights, as assets/m4.json's `smoke` and `dust` have it: smoke over each torch, and the dust a blow throws up around
	who it hit. Each place has an emitter of its own, as an emitter's particles share the lights that reach them most.
**/
class Smoke {
	// Smoke farther from the hero than this isn't fed, as it is out of the camera's view.
	static inline final NEAR = 17.0;
	// The blows whose dust is in the air at once; the oldest one's emitter is used again.
	static inline final BLOWS = 12;

	final plumes:Array<Plume> = [];
	final dusts:Array<Emitter3d>;
	var next = 0;

	/** Creates them; `torches` are where they burn. **/
	public function new(layer:Layer3d, torches:Array<{at:Array<Float>, yaw:Null<Float>}>) {
		final picture = Texture.create("keep/Smoke.png"), smoke = Keep.shared.smoke, dust = Keep.shared.dust;
		// For looking at the scene without them.
		if (App.getOptionInt("smoke", 1) == 1)
			for (i => torch in torches) {
				final emitter = puffs(layer, picture, smoke, i);
				emitter.setRate(smoke.rate);
				emitter.setMax(Math.ceil(smoke.rate * smoke.life[1]) + 1);
				emitter.setPosition(torch.at[0], torch.at[1] + smoke.above, torch.at[2]);
				emitter.setVelocity(0, smoke.speed, 0, smoke.spread, 0.3);
				emitter.setWander(smoke.wander, 0.5);
				// It rises already as the scene starts.
				emitter.prewarm(smoke.life[1]);
				plumes.push({emitter: emitter, at: torch.at, yaw: torch.yaw});
			}
		dusts = [
			for (i in 0...(App.getOptionInt("dust", 1) == 1 ? BLOWS : 0)) {
				final emitter = puffs(layer, picture, dust, 100 + i);
				emitter.setMax(dust.count * 2);
				emitter.setSpawnBox(dust.around, 0.02, dust.around);
				emitter.setVelocity(0, dust.speed, 0, dust.spread, 0.5);
				emitter.setDrag(dust.drag);
				emitter;
			}
		];
		Resource.release(picture);
	}

	static function puffs(layer:Layer3d, picture:Texture, look:Keep.Puffs, seed:Int):Emitter3d {
		final e = Emitter3d.create(), color = Data.color(look.color);
		e.setParent(layer);
		e.setSeed(seed + 1);
		e.setTexture(picture);
		// Each plays its pictures once over its life.
		e.setFrames(4, 4, 16, 0);
		e.setLife(look.life[0], look.life[1]);
		e.setSize(look.size[0], look.size[1], 0.3);
		e.setSpin(-0.5, 0.5);
		e.clearColorKeys();
		e.addColorKey(0, Color.withAlpha(color, 0));
		e.addColorKey(look.thickest, Color.withAlpha(color, Math.round(look.alpha * 255)));
		e.addColorKey(1, Color.withAlpha(color, 0));
		e.setAlphaMode(AlphaMode.BLEND, 0);
		e.setLit(1);
		return e;
	}

	/** Throws up a blow's dust, at (`x`, `z`) on the floor at `y`. **/
	public function puff(x:Float, y:Float, z:Float) {
		if (dusts.length == 0)
			return;
		dusts[next].burstAt(Keep.shared.dust.count, x, y + 0.08, z);
		next = (next + 1) % dusts.length;
	}

	/** Has the torches near the hero smoke, but one whose holder is in the hole. **/
	public function show(x:Float, z:Float, room:Room) {
		for (one in plumes) {
			final p = one.at, near = Math.abs(p[0] - x) < NEAR && Math.abs(p[2] - z) < NEAR;
			final smokes = near && (one.yaw == null || !room.isOpen(p[0], p[1], p[2], one.yaw));
			if (one.emitter.isEmitting() != smokes)
				one.emitter.setEmitting(smokes);
		}
	}
}
