import wgf.*;

/** The hall's lights, as assets/m4.json has them. Where a spell light is and how bright a flame is depend on the fight's seconds alone. **/
class Lights {
	// A layer draws the first 64 lights it finds (libwgf ddf1f06d), so those that reach nearest the hero are the ones shown.
	static inline final MOST = 64;

	final own:Light;

	final all:Array<{data:Keep.Lit, light:Light, away:Float}> = [];

	/** Creates them, the hero's own at `strength` times the file's intensity. **/
	public function new(layer:Layer3d, strength:Float) {
		final hero = Keep.shared.hero_light;
		own = Light.create(LightType.SPOT);
		own.setSpotCone(hero.cone[0], hero.cone[1]);
		own.lookAt(0, -1, 0, 0, 0, -1);
		own.setShadowCasting(hero.casts);
		own.setShadowMapSize(1024);
		own.setColor(Data.color(hero.color));
		own.setIntensity(hero.intensity * strength);
		own.setRange(hero.range);
		own.setParent(layer);
		for (one in Keep.shared.lights) {
			final light = Light.create(LightType.POINT);
			light.setColor(Data.color(one.color));
			light.setRange(one.range);
			light.setParent(layer);
			all.push({data: one, light: light, away: 0});
		}
		show(0, Horde.shared.hero_start[0], Horde.shared.hero_start[2]);
	}

	/** Moves and flickers the lights as of the fight's seconds, and shows those near the hero, who is at (`x`, `z`). **/
	public function show(seconds:Float, x:Float, z:Float) {
		final from = Keep.shared.hero_light.offset;
		own.setPosition(x + from[0], from[1], z + from[2]);
		for (one in all) {
			final dx = one.data.at[0] - x, dz = one.data.at[2] - z;
			one.away = Math.sqrt(dx * dx + dz * dz) - one.data.range;
		}
		all.sort((a, b) -> a.away < b.away ? -1 : a.away > b.away ? 1 : 0);
		for (i in 0...all.length)
			all[i].light.setVisible(i < MOST - 1);
		for (one in all) {
			final data = one.data, at = data.at, path = data.path, flicker = data.flicker;
			if (path == null)
				one.light.setPosition(at[0], at[1], at[2]);
			else {
				final turn = 2 * Math.PI * (seconds / path.seconds + path.phase);
				one.light.setPosition(at[0] + path.radius * Math.cos(turn), at[1], at[2] + path.radius * Math.sin(turn));
			}
			var share = 1.0;
			if (flicker != null) {
				final t = seconds * flicker.rate + flicker.phase;
				share = 1 - flicker.depth / 2 * (1 + Math.sin(2 * Math.PI * t) * Math.sin(2 * Math.PI * (1.7 * t + flicker.phase)));
			}
			one.light.setIntensity(data.intensity * share);
		}
	}
}
