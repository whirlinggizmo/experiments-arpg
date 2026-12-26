import helix.gyre.Application;
import helix.gyre.Resources;
import helix.gyre.Material3d;
import helix.services.config.Config;
import helix.services.shaders.Shader;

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

/** M3's fight: its room and its zombies. */
class HordeScene extends ZombieFight {
	static final horde = Horde.shared;

	/** Creates the scene.

		@param config  The application's options. */
	public function new(config:Config)
		super(config, "M3", horde.monsters, 300, horde.swap_every_seconds, config.getString("detail", "low"));

	function createRoom(resources:Resources):Level
		return new Room(resources);

	function heroStart():Array<Float>
		return horde.hero_start;

	function createShader():Shader
		return Material3d.compileSurface("../shared/skin.glsl");
}
