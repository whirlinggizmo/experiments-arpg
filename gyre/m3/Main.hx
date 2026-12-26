import helix.gyre.Application;
import helix.gyre.Model3d;
import helix.gyre.Resources;
import helix.services.config.Config;

/** The suite's third milestone in Gyre (docs/SPEC.md, M3): the horde. M2's fight with 300 to 600 zombies in a larger room, each dressed in
	parts of its own, one of them changed every quarter second. What both engines share is assets/m2.json and assets/m3.json.

	The controls are M2's: W, A, S and D move the hero, it faces the cursor, a mouse button or Space attacks, and Shift held it stands.

	Options (`--name=value` natively, `?name=value` in a page): M2's, with `monsters` how many of the file's 600 there are, 300 by default;
	and `detail=high` dresses them in the parts for a close camera. */
class Main {
	static function main():Void {
		var application = new Application({title: "Gyre: ARPG M3", designWidth: 1280, designHeight: 720});
		application.graphicsSettings.msaaSampleCount = 4;
		application.run(new HordeScene(application.config));
	}
}

/** M3's fight: its room, its zombies and their changes of a part. */
class HordeScene extends Fight {
	static final horde = Horde.shared;

	final detail:String;
	var wardrobe:Wardrobe;
	// The changes so far, and whether each zombie wears its swap.
	var changeCount = 0;
	final changed:Array<Bool> = [];

	/** Creates the scene.

		@param config  The application's options. */
	public function new(config:Config) {
		super(config, "M3", horde.monsters.length, 300);
		detail = config.getString("detail", "low");
	}

	override public function preload(resources:Resources):Void {
		super.preload(resources);
		Wardrobe.load(resources, detail, monsterCount);
	}

	function createRoom(resources:Resources):Level
		return new Room(resources);

	function heroStart():Array<Float>
		return horde.hero_start;

	function createMonsters(resources:Resources):Void {
		wardrobe = new Wardrobe(resources, detail);
		for (one in horde.monsters.slice(0, monsterCount)) {
			var model = new Model3d(wardrobe.outfit(one.body, one.parts));
			model.materialHandle = wardrobe.materialHandle;
			model.setShaderColor("skin", Data.color(one.tint));
			addMonster(model, one.body, one.feet);
			changed.push(false);
		}
	}

	// The next zombies change their part when it is time, in the file's order and around again.
	override function tickMore(step:Float):Void {
		while (monsterCount > 0 && ticks * step >= (changeCount + 1) * horde.swap_every_seconds - 1e-6) {
			var i = changeCount++ % monsterCount, one = horde.monsters[i];
			changed[i] = !changed[i];
			monsters[i].model.modelHandle = wardrobe.outfit(one.body, changed[i] ? Wardrobe.swapped(one) : one.parts);
		}
	}
}
