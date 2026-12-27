import wgf.*;

/**
	Draws behind the cover, once, what the waiting hall hasn't but the fight will: every item as it lies and as it is held, the outlines, and what the
	skills launch and burn. A shader first drawn in the fight holds its frame up. The burning ground comes later than the rest, as its light has libwgf
	draw all that it reaches with other shaders, and both kinds are needed.
**/
class Warm {
	/** The frame at which the fire comes. **/
	static inline final FIRE = 10;

	static final models:Array<Model> = [];

	/** Goes on for a frame of the warm-up, the first of which is 1. **/
	public static function step(frame:Int, layer:Layer3d, hero:Fighter, monster:Null<Zombie>, shots:Shots) {
		if (frame == 1) {
			var i = 0;
			for (look in Table.names(Table.shared.models)) {
				final lies = Model.create(Table.alone(look)), held = Model.create(Table.mesh(look));
				lies.setShadowCasting(false);
				lies.setMaxDecals(0);
				Quality.dress(held, "self");
				held.setDecalLayer(Blood.BODIES);
				// One of the two is outlined, each kind of material so by one model or another.
				(i % 2 == 0 ? lies : held).setOutline(Outline.VISIBLE);
				for (model in [lies, held]) {
					final angle = i * 2.4, far = 0.4 * Math.sqrt(i + 1);
					model.setPosition(hero.x + Math.cos(angle) * far, 0.1, hero.z + Math.sin(angle) * far);
					model.setParent(layer);
					models.push(model);
					i++;
				}
			}
			hero.body.setOutline(Outline.VISIBLE);
			if (monster != null)
				monster.body.setOutline(Outline.VISIBLE);
		} else if (frame == FIRE)
			shots.warm(Table.shared.skills.iterator(), hero);
	}

	/** Takes it all away. **/
	public static function end(hero:Fighter, monster:Null<Zombie>, shots:Shots) {
		for (model in models)
			model.destroy(ActorDestroy.DESTROY_CHILDREN);
		models.resize(0);
		hero.body.setOutline(Outline.NONE);
		if (monster != null)
			monster.body.setOutline(Outline.NONE);
		shots.clear();
	}
}
