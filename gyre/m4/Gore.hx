import helix.gyre.Material3d;
import helix.gyre.Resources;

/** The blood on the zombies (docs/SPEC.md, `decals.bodies` of assets/m4.json): on the side the first blow came from, more the more health one has
	lost, and gone as it rises. It is in their material (zombie.glsl), each one's wound a value of its model. */
class Gore {
	static inline final SIDES = 8;
	static inline final NUMBERS = 16;

	static final data = Keep.shared.decals;
	static final look = data.bodies;

	// Each zombie's side, by its number, -1 while it is clean.
	final sides:Array<Int> = [];

	/** Loads the noise.

		@param resources  The scene's resources. */
	public static function load(resources:Resources):Void
		resources.loadImageData(noise());

	static function noise():String
		return 'assets/keep/${look.picture}.png';

	/** Sets the blood's look on the zombies' material.

		@param material  The material, of zombie.glsl.
		@param resources  The scene's resources. */
	public function new(material:Material3d, resources:Resources) {
		material.setShaderTexture("noise", resources.loadImageData(noise()));
		material.setShaderColor("blood", Data.color(data.color));
		material.setShaderValue("bloodRoughness", data.roughness);
		material.setShaderValue("height", look.height);
		material.setShaderValue("depth", look.depth);
		material.setShaderValue("reach", look.reach);
		material.setShaderValue("spots", look.spots);
	}

	/** Bloodies a zombie a blow has landed on. One already bloody stays so on its side.

		@param monster  The zombie, its health already lost.
		@param fromX  The place the blow came from.
		@param fromZ  The place the blow came from. */
	public function strike(monster:Monster, fromX:Float, fromZ:Float):Void {
		if (!isBloody(monster)) {
			var p = monster.transform.position;
			var turn = Math.atan2(fromX - p.x, fromZ - p.z) - monster.facing;
			sides[monster.index] = ((Math.round(turn / (2 * Math.PI) * SIDES) % SIDES) + SIDES) % SIDES;
		}
		bloody(monster, Math.round(look.least + (look.most - look.least) * monster.lost));
	}

	/** Cleans the zombies that rise.

		@param monsters  The zombies. */
	public function clean(monsters:Array<Monster>):Void
		for (monster in monsters)
			if (monster.doing == Rising && isBloody(monster)) {
				sides[monster.index] = -1;
				monster.model.setShaderValue("wound", 0);
			}

	/** Bloodies a zombie, to look at it and in the still test.

		@param monster  The zombie.
		@param level  How bloody, 1 to 7.
		@param side  Optional. The side of it, 0 to 7, its front by default. */
	public function show(monster:Monster, level:Int, side = 0):Void {
		isBloody(monster);
		sides[monster.index] = side;
		bloody(monster, level);
	}

	inline function isBloody(monster:Monster):Bool {
		while (sides.length <= monster.index)
			sides.push(-1);
		return sides[monster.index] >= 0;
	}

	function bloody(monster:Monster, level:Int):Void
		monster.model.setShaderValue("wound", level + 8 * (sides[monster.index] + SIDES * (monster.index % NUMBERS)));
}
