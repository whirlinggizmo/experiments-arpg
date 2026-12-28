import wgf.*;

/**
	The blood on the zombies, as assets/m4.json's `decals.bodies` has it: on the side a blow landed, more the more health it has lost, and gone when they rise again. It is
	in their material (shaders/zombie.glsl), one for all of them, and each one's wound is in its models' instance value beside the hit's flash.
**/
class Gore {
	static final data = Keep.shared.decals;
	static inline final SIDES = 8;
	static inline final NUMBERS = 16;
	static inline final MOST = 7;

	final material:Material;
	// For looking at it: every zombie as bloody as this from the start, 0 to 7.
	final always = App.getOptionInt("bloodied", 0);

	public function new(roughness:Float, color:Int) {
		final shader = Loads.shader("shaders/zombie.wgfshader"), look = data.bodies;
		material = Material.createCustom(shader);
		Resource.release(shader);
		for (name => file in [
			"color_tex" => "models/horde/BaseColor.png",
			"normal_tex" => "models/horde/Normal.jpg",
			"surface_tex" => "models/horde/ORM.jpg",
			"noise_tex" => 'keep/${look.picture}.png'
		]) {
			final texture = Loads.texture(file);
			material.setTexture(name, texture);
			material.setTextureSampling(name, TextureWrap.REPEAT, TextureWrap.REPEAT, TextureFilter.LINEAR);
			Resource.release(texture);
		}
		material.setColor("blood", color);
		material.setFloat("roughness", roughness);
		material.setFloat("height", look.height);
		material.setFloat("depth", look.depth);
		material.setFloat("reach", look.reach);
		material.setFloat("spots", look.spots);
	}

	/** Draws a zombie's model with the material, once its mesh is loaded, its skin in the shade `skin`. **/
	public function dress(model:Model, skin:Int) {
		model.setTint(skin);
		paint(model);
	}

	/** Has the one numbered `index` start as the options say. **/
	public function begin(monster:Monster, index:Int)
		if (always > 0)
			monster.mark(value(index, 0, always));

	/** Bloodies a monster struck from (`fromX`, `fromZ`), the `index`th; a wound it has already stays on the side it is. **/
	public function strike(monster:Monster, index:Int, fromX:Float, fromZ:Float) {
		final had = Std.int(monster.marks), look = data.bodies, level = Math.round(look.least + (look.most - look.least) * monster.lost());
		final turn = Math.atan2(fromX - monster.x, fromZ - monster.z) - monster.facing;
		final side = had > 0 ? Std.int(had / (MOST + 1)) % SIDES : ((Math.round(turn / (2 * Math.PI) * SIDES) % SIDES) + SIDES) % SIDES;
		monster.mark(value(index, side, level));
	}

	/** Bloodies the `index`th monster as much as `level`, of 7, on a `side`, for the still test. **/
	public function wound(monster:Monster, index:Int, side:Int, level:Int)
		monster.mark(level > 0 ? value(index, side, level) : 0);

	static function value(index:Int, side:Int, level:Int):Float
		return level + (MOST + 1) * (side + SIDES * (index % NUMBERS));

	function paint(actor:Actor) {
		for (i in 0...actor.getChildCount())
			paint(actor.getChild(i));
		if (actor.getKind() == ActorKind.MODEL && !(actor : Model).getMesh().isNone())
			(actor : Model).setMaterial(-1, material);
	}
}
