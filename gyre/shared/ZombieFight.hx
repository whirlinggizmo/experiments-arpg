import helix.gyre.Model3d;
import helix.gyre.Resources;
import helix.services.config.Config;
import helix.services.shaders.Shader;
import Wardrobe.ZombieData;

/** A fight with zombies, each dressed in parts of its own, one of them changed at a time as the fight goes (docs/SPEC.md, M3). A
	milestone's scene extends it with its room and its zombies. */
abstract class ZombieFight extends Fight {
	final zombies:Array<ZombieData>;
	final swapSeconds:Float;
	final detail:String;
	var wardrobe:Wardrobe;
	// The changes so far, and whether each zombie wears its swap.
	var changeCount = 0;
	final changed:Array<Bool> = [];

	/** Creates the scene.

		@param config  The application's options.
		@param milestone  The milestone's name in the timed run's line.
		@param zombies  Its file's zombies.
		@param usualMonsters  How many of them there are without the `monsters` option.
		@param swapSeconds  The seconds between two changes of a part.
		@param detail  The parts' detail: `low` or `high`. */
	public function new(config:Config, milestone:String, zombies:Array<ZombieData>, usualMonsters:Int, swapSeconds:Float, detail:String) {
		super(config, milestone, zombies.length, usualMonsters);
		this.zombies = zombies;
		this.swapSeconds = swapSeconds;
		this.detail = detail;
	}

	override public function preload(resources:Resources):Void {
		super.preload(resources);
		Wardrobe.load(resources, detail, zombies.slice(0, monsterCount));
	}

	// The zombies' surface shader, whose instance uniform `skin` colors the skin.
	abstract function createShader():Shader;

	function createMonsters(resources:Resources):Void {
		var some = zombies.slice(0, monsterCount);
		wardrobe = new Wardrobe(resources, detail, createShader(), some);
		for (one in some) {
			var model = new Model3d(wardrobe.outfit(one.body, one.parts));
			model.shadowModelHandle = wardrobe.shadow(one.body);
			model.materialHandle = wardrobe.materialHandle;
			model.setShaderColor("skin", Data.color(one.tint));
			addMonster(model, one.body, one.feet);
			changed.push(false);
		}
	}

	// The next zombies change their part when it is time, in the file's order and around again.
	override function tickMore(step:Float):Void {
		while (monsterCount > 0 && ticks * step >= (changeCount + 1) * swapSeconds - 1e-6) {
			var i = changeCount++ % monsterCount, one = zombies[i];
			changed[i] = !changed[i];
			monsters[i].model.modelHandle = wardrobe.outfit(one.body, changed[i] ? Wardrobe.swapped(one) : one.parts);
		}
	}
}
