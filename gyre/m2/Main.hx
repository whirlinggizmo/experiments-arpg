import helix.gyre.Application;
import helix.gyre.Material3d;
import helix.gyre.Model3d;
import helix.gyre.Resources;
import helix.services.config.Config;

/** The suite's second milestone in Gyre (docs/SPEC.md, M2): a pack fight. 50 monsters find the hero through the room, surround it, fight,
	die and come back. What both engines share is assets/m2.json.

	- W, A, S and D move the hero relative to the camera. It faces the cursor, standing or moving.
	- A mouse button or Space attacks, stroke after stroke while held. Shift held, the hero stands where it is and attacks in place.
	- The bar is the hero's health. At the top left are the frames a second, a frame's milliseconds on the main thread and the monsters alive.

	Options (`--name=value` natively, `?name=value` in a page): `quit_after_frame` quits after that frame; `script=1` plays the hero as the
	timed run does; `measure=1` does too, warms up 120 frames, times 600 and prints the suite's measurement line (docs/MEASUREMENTS.md),
	then quits; `machine` names the machine in the line (`desk` by default); `monsters` is how many of the file's 50 there are. */
class Main {
	static function main():Void {
		var application = new Application({title: "Gyre: ARPG M2", designWidth: 1280, designHeight: 720});
		application.graphicsSettings.msaaSampleCount = 4;
		application.run(new Pack(application.config));
	}
}

/** M2's fight: its room, and 50 monsters in the pack's four outfits. */
class Pack extends Fight {
	static final data = Data.shared;

	/** Creates the scene.

		@param config  The application's options. */
	public function new(config:Config)
		super(config, "M2", data.monsters.length, data.monsters.length);

	override public function preload(resources:Resources):Void {
		super.preload(resources);
		for (outfit in data.outfits)
			resources.loadModelData(Fight.character(outfit.body, outfit.name));
	}

	function createRoom(resources:Resources):Level
		return new Room(resources);

	function heroStart():Array<Float>
		return data.hero.start;

	function createMonsters(resources:Resources):Void {
		// Each outfit's material with its skin in each monster's own color.
		var skin = resources.createShader(Material3d.compileSurface("../shared/skin.glsl"));
		var skins = [
			for (outfit in data.outfits) {
				var worn = new Model3d(resources.loadModelData(Fight.character(outfit.body, outfit.name)));
				var clone = resources.cloneMaterial3d(worn.meshes[0].materialHandle, skin);
				worn.dispose();
				clone;
			}
		];
		for (i in 0...monsterCount) {
			var one = data.monsters[i];
			var outfit = data.outfits[one.outfit];
			var model = new Model3d(resources.loadModelData(Fight.character(outfit.body, outfit.name)));
			model.materialHandle = skins[one.outfit];
			model.setShaderColor("skin", Data.color(one.tint));
			addMonster(model, outfit.body, one.feet);
		}
	}
}
