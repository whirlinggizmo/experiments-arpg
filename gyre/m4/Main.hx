import helix.geometry.Frustum;
import helix.gyre.Application;
import helix.gyre.HemisphereLight;
import helix.gyre.Model3d;
import helix.gyre.ResourceHandle;
import helix.gyre.Resources;
import helix.gyre.Scene;
import helix.gyre.TextData;
import helix.math.Vector3;
import helix.services.config.Config;

/** The suite's fourth milestone in Gyre (docs/SPEC.md, M4): it looks like a dungeon. M2's fight with 50 of M3's zombies, in a hall lit by
	torches, candles and spells. What both engines share is assets/m2.json, assets/m4.json and assets/graphics.json.

	The controls are M2's: W, A, S and D move the hero, it faces the cursor, a mouse button or Space attacks, and Shift held it stands.

	Options (`--name=value` natively, `?name=value` in a page): M2's; `quality`, a level of assets/graphics.json; and each setting of a level by its
	name (`Quality`). */
class Main {
	static function main():Void
		new Application({title: "Gyre: ARPG M4", designWidth: 1280, designHeight: 720}).run(new Levels());
}

/** The first scene, which reads the graphics levels, so that the hall loads what its level draws. */
class Levels extends Scene {
	var file:ResourceHandle<TextData>;

	/** Creates the scene. */
	public function new()
		super();

	override public function preload(resources:Resources):Void
		file = resources.loadTextData("assets/graphics.json");

	override public function enter():Void
		application.changeScene(new KeepScene(application.config, new Quality(file.resource.text, application.config)));
}

/** M4's fight: its hall, its lights and its zombies. */
class KeepScene extends ZombieFight {
	static final keep = Keep.shared;

	final quality:Quality;
	var hall:Hall;
	var lamps:Lamps;
	var flames:Flames;
	var shadowMiB = 0.;
	// The camera's view, for the count of the lights in it.
	final lens = new helix.geometry.Camera3d();
	final view = new Frustum();
	final eye = new Vector3();
	final middle = new Vector3();

	/** Creates the scene.

		@param config  The application's options.
		@param quality  The settings it is drawn with. */
	public function new(config:Config, quality:Quality) {
		super(config, "M4", keep.monsters, 50, keep.swap_every_seconds, quality.word("detail"));
		this.quality = quality;
		background = Data.color(keep.background);
	}

	override function loadRoom(resources:Resources):Void
		Hall.load(resources);

	function createRoom(resources:Resources):Level
		return hall = new Hall(resources, quality);

	function heroStart():Array<Float>
		return keep.hero_start;

	override public function enter():Void {
		quality.apply(application.graphicsSettings);
		super.enter();
		hero.model.castShadowType = quality.shadowOf("self");
		for (monster in monsters)
			monster.model.castShadowType = quality.shadowOf("others");
		flames = new Flames(world, hall);
		if (measurement != null)
			measurement.add("settings", quality.describe());
	}

	override function light():Void {
		var ambient = world.root.add(new HemisphereLight());
		ambient.skyColor = ambient.groundColor = Data.color(keep.ambient.color);
		ambient.intensity = keep.ambient.intensity;
		lamps = new Lamps(world, quality);
		world.camera.fieldOfView = lens.fieldOfView = .87;
		world.camera.near = lens.near = .3;
		world.camera.far = lens.far = 120;
	}

	override function tickMore(step:Float):Void {
		super.tickMore(step);
		lamps.tick(ticks * step, step, hero, monsters);
	}

	override public function update(delta:Float):Void {
		if (measurement != null && world.camera.target != null)
			countLights();
		super.update(delta);
		if (world.camera.target == null)
			return;
		world.camera.computeDrawnPosition(eye);
		hero.computeDrawnPosition(middle);
		hall.open(delta, eye, middle);
		flames.feed(delta, middle.x, middle.z);
	}

	function countLights():Void {
		world.camera.computeDrawnPosition(lens.transform.position);
		lens.transform.rotation.copyFrom(world.camera.transform.rotation);
		var window = application.window;
		lens.computeFrustum(window.viewportWidth / window.viewportHeight, view);
		measurement.count("lights", lamps.countSeen(view));
		measurement.count("casting", lamps.countCasting());
		if (Measurement.isTimed(frames + 1)) {
			shadowMiB = Math.max(shadowMiB, lamps.measureShadows());
			measurement.add("shadow_mb", Math.round(shadowMiB * 10) / 10);
		}
	}
}
