import wgf.*;

/**
	The blood that flies from some of those who die, away from the hero, as assets/m4.json's `spray` has it: drops lit by the hall's lights, which fall to the floor. Each
	death has an emitter of its own, as an emitter's particles share the lights that reach them most.
**/
class Spray {
	// The deaths whose blood is in the air at once; the oldest one's emitter is used again.
	static inline final DEATHS = 12;

	final look = Keep.shared.spray;
	final emitters:Array<Emitter3d>;
	// The option is for trying others.
	final chance = App.getOptionFloat("spray_chance", Keep.shared.spray.chance);
	var next = 0;
	// The deaths so far, which who sprays goes by, so that every run has the same.
	var deaths = 0;

	public function new(layer:Layer3d) {
		final picture = Texture.create("keep/Spray.png");
		final color = Data.color(App.hasOption("spray_color") ? "#" + App.getOption("spray_color") : look.color);
		emitters = [
			// For looking at the scene without it.
			for (i in 0...(App.getOptionInt("spray", 1) == 1 ? DEATHS : 0)) {
				final e = Emitter3d.create();
				e.setParent(layer);
				e.setSeed(200 + i);
				e.setMax(look.count * 2);
				e.setTexture(picture);
				// Each has one of the pictures, at random: they change too slowly to be seen to.
				e.setFrames(2, 2, 4, 0.001);
				e.setLife(look.life[0], look.life[1]);
				e.setSize(look.size, look.size, look.size_varies);
				e.setSpawnSphere(look.around);
				e.setGravity(0, -look.gravity, 0);
				e.setStretch(look.stretch_seconds);
				e.setColor(color, color);
				e.setAlphaMode(AlphaMode.BLEND, 0);
				e.setLit(1);
				e;
			}
		];
		Resource.release(picture);
	}

	/** Throws the blood, for some of the deaths, of one that died at (`x`, `z`), its feet at `y`, away from (`fromX`, `fromZ`). **/
	public function burst(x:Float, y:Float, z:Float, fromX:Float, fromZ:Float) {
		if (emitters.length == 0 || (deaths++ * 0.618034) % 1 >= chance)
			return;
		final dx = x - fromX, dz = z - fromZ, far = Math.max(1e-6, Math.sqrt(dx * dx + dz * dz));
		final speed = (look.speed[0] + look.speed[1]) / 2, rise = look.rise_degrees * Math.PI / 180, along = speed * Math.cos(rise) / far;
		final e = emitters[next];
		next = (next + 1) % emitters.length;
		e.setVelocity(dx * along, speed * Math.sin(rise), dz * along, look.spread, (look.speed[1] - speed) / speed);
		e.burstAt(look.count, x, y + look.height, z);
	}
}
