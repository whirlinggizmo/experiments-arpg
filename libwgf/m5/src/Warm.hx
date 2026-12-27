import wgf.*;

/**
	Draws behind the cover, once, what the waiting hall hasn't but the fight will: every item as it lies and as it is held, the outlines, and what the
	skills launch and burn. A shader first drawn in the fight holds its frame up. libwgf builds those of all that is in the hall with these there, which
	are all that the fight needs: the shaders for whatever else may change are three times as many, and keep the player waiting.
**/
class Warm {
	static final models:Array<Model> = [];

	/** Goes on for a frame of the warm-up, the first of which is 1. **/
	public static function step(frame:Int, layer:Layer3d, hero:Fighter, monster:Null<Zombie>, shots:Shots) {
		if (frame == 1) {
			var i = 0;
			for (look in Table.names(Table.shared.models)) {
				final lies = Model.create(Table.lying(look)), held = Model.create(Table.mesh(look));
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
			shots.warm(Table.shared.skills.iterator(), hero);
			layer.prepareShaders(Layer3dChangeFlag.NONE);
		}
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
