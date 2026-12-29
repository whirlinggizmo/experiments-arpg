import helix.geometry.Frustum;
import helix.gyre.Application;
import helix.gyre.HemisphereLight;
import helix.gyre.LightVolume3d;
import helix.gyre.Material3d;
import helix.gyre.Model3d;
import helix.gyre.ResourceHandle;
import helix.gyre.Resources;
import helix.gyre.Scene;
import helix.gyre.TextData;
import helix.math.Random;
import helix.math.Vector3;
import helix.platform.Key;
import helix.platform.MouseButton;
import helix.services.shaders.Shader;
import helix.services.config.Config;

/** The suite's fourth milestone in Gyre (docs/SPEC.md, M4): it looks like a dungeon. M2's fight with 50 of M3's zombies, in a hall lit by
	torches, candles and spells. What both engines share is assets/m2.json, assets/m4.json and assets/graphics.json.

	The controls are M2's: W, A, S and D move the hero, it faces the cursor, a mouse button or Space attacks, and Shift held it stands.

	Options (`--name=value` natively, `?name=value` in a page): M2's; `bloodied`, 1 to 7, has every zombie so bloody from the start; `quality`, a level of assets/graphics.json; and each setting of a level by its
	name (`Quality`). */
class Main {
	static function main():Void {
		var application = new Application({title: "Gyre: ARPG M4", designWidth: 1280, designHeight: 720});
		// A file that fails is listed over the cover.
		application.failedLoadsDisplayed = true;
		application.defaultFontHandle = application.resources.loadFontData("assets/JetBrainsMono.ttf", 20);
		application.run(new Levels());
	}
}

/** The first scene: the cover, as the graphics levels are read and then as the hall loads what its level draws. */
class Levels extends Scene {
	var file:ResourceHandle<TextData>;
	var cover:Cover;
	var asked = false;
	// The most loads there were at once, the frames without any since the hall was asked for, and how much is shown as loaded.
	var most = 0;
	var idle = 0;
	var share = 0.;

	/** Creates the scene. */
	public function new() {
		super();
		background = Data.color(Keep.shared.background);
	}

	override public function enter():Void {
		cover = new Cover(this);
		file = application.resources.loadTextData("assets/graphics.json");
	}

	override public function update(delta:Float):Void {
		if (!asked) {
			if (file.ready) {
				asked = true;
				application.changeScene(new KeepScene(application.config, new Quality(file.resource.text, application.config)));
			} else if (file.failed)
				cover.fail("assets/graphics.json couldn't be loaded.");
			return;
		}
		var pending = application.resources.pendingCount;
		if (pending > most)
			most = pending;
		if (most > 0)
			share = Math.max(share, 1 - pending / most);
		cover.load(share);
		// The hall is entered in the frame its last file is there, so this scene is still here only when one failed.
		if (pending > 0)
			idle = 0;
		else if (++idle > 2)
			cover.fail("The keep couldn't be loaded. What failed is at the top left.");
	}
}

/** What the hall is doing. */
enum abstract Stage(Int) {
	/** The hall is drawn behind the cover, so its shaders are compiled. */
	var Warming;

	/** The hall is seen, and waits for the player. */
	var Waiting;

	var Playing;
}

/** M4's fight: its hall, its lights and its zombies. */
class KeepScene extends ZombieFight {
	static final keep = Keep.shared;
	// Gyre doesn't say when a shader is compiled, so a fixed number of frames is drawn behind the cover.
	static inline final WARM_FRAMES = 10;

	final quality:Quality;
	var hall:Hall;
	var lamps:Lamps;
	var flames:Flames;
	var blood:Blood;
	var gore:Gore;
	var smoke:Smoke;
	var spray:Spray;
	// The still test, in place of the fight, or null.
	var still:Null<Still> = null;
	var shadowMiB = 0.;
	var stage = Playing;
	var cover:Null<Cover> = null;
	var warmed = 0;
	// Whether the hall's lights are being baked.
	var baking = false;
	var stained:Null<helix.gyre.Decal3d> = null;
	// The seconds before the fight, which the lights go on from.
	var waited = 0.;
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

	override function loadRoom(resources:Resources):Void {
		Hall.load(resources);
		Blood.load(resources);
		Gore.load(resources);
		Smoke.load(resources);
		Spray.load(resources);
	}

	function createRoom(resources:Resources):Level
		return hall = new Hall(resources, quality);

	function heroStart():Array<Float>
		return keep.hero_start;

	function createShader():Shader
		return Material3d.compileSurface("zombie.glsl");

	override public function enter():Void {
		quality.apply(application.graphicsSettings);
		super.enter();
		hero.model.castShadowType = quality.shadowOf("self");
		hero.model.decalLayers = Blood.CHARACTERS;
		for (monster in monsters) {
			monster.model.castShadowType = quality.shadowOf("others");
			monster.model.decalLayers = Blood.CHARACTERS;
		}
		blood = new Blood(world, application.resources, quality.word("decals") == "full");
		var stills = application.config.getInt("still", 0) == 1;
		// It plays itself, as a measured run does.
		scripted = scripted || stills;
		gore = new Gore(wardrobe.materialHandle.resource, application.resources);
		var bloodied = application.config.getInt("bloodied", 0);
		if (bloodied > 0)
			for (monster in monsters)
				gore.show(monster, bloodied);
		flames = new Flames(world, hall);
		// Another fight each time, but the same one in every run that plays itself.
		var random = scripted ? new Random(4) : application.random;
		smoke = new Smoke(world, hall, application.resources, random);
		spray = new Spray(world, application.resources, random);
		if (measurement != null)
			measurement.add("settings", quality.describe());
		if (stills) {
			still = new Still(hero, monsters, blood, gore, application.config.getInt("view", -1), application.config.getInt("frame", 60));
			if (measurement != null)
				measurement.lookFrom(Still.data.views.length, Still.data.settle_frames, Still.data.timed_frames);
			ui.visible = false;
			smoke.clear();
		}
		stage = Warming;
		// A run that plays itself starts once its shaders are compiled, without a cover.
		if (scripted)
			return;
		cover = new Cover(this);
		cover.load(1);
		ui.opacity = 0;
		application.actions.bind("start", Mouse(MouseButton.Left), Mouse(MouseButton.Right), Keyboard(Key.Space), Keyboard(Key.Enter), Keyboard(Key.W),
			Keyboard(Key.A), Keyboard(Key.S), Keyboard(Key.D));
	}

	override public function fixedUpdate(step:Float):Void {
		if (stage == Playing) {
			if (still == null)
				super.fixedUpdate(step);
			return;
		}
		waited += step;
		lamps.tick(waited, step, hero, monsters);
		if (stage == Warming)
			lamps.warm();
	}

	// What is before the fight, in a frame.
	function wait(delta:Float):Void {
		if (stage == Warming) {
			if (!room.navigation.ready || baking)
				return;
			// What the fight draws later is drawn now, so its shaders are compiled: the blade's trail and the spray's drops, out of sight
			// behind the cover, a stain on a wall that opens, and such a wall's shadow (Lamps.warm).
			warmed++;
			// A measured run's blade leaves none.
			if (hero.trail != null)
				hero.trail.emitting = warmed < WARM_FRAMES;
			if (warmed == 1) {
				spray.warm(hero.transform.position);
				if (quality.word("decals") != "none")
					stained = blood.warm(hero.transform.position.x, hero.transform.position.z);
			}
			if (warmed > WARM_FRAMES && stained != null) {
				stained.dispose();
				stained = null;
			}
			if (warmed > WARM_FRAMES)
				stage = scripted ? Playing : Waiting;
			// Each such run is lit alike, however many ticks the warming had.
			if (stage == Playing)
				waited = 0;
			return;
		}
		cover.ask(delta);
		if (!application.actions.isPressed("start"))
			return;
		stage = Playing;
		strikes = false;
		ui.opacity = 1;
		cover.remove();
	}

	override function light():Void {
		var ambient = world.root.add(new HemisphereLight());
		ambient.skyColor = ambient.groundColor = Data.color(keep.ambient.color);
		ambient.intensity = keep.ambient.intensity;
		lamps = new Lamps(world, quality);
		if (quality.baked) {
			var volume = world.root.add(new LightVolume3d(42, 5, 34));
			volume.transform.position.y = 2;
			baking = true;
			volume.bake(() -> baking = false);
		}
		// How the hall's picture is finished. An option of a value's name tries another.
		var config = application.config, bloom = keep.bloom, grading = keep.grading;
		world.exposure = config.getFloat("exposure", keep.exposure);
		world.bloomStrength = config.getFloat("bloom_strength", bloom.strength);
		world.bloomThreshold = config.getFloat("bloom_threshold", bloom.threshold);
		world.bloomRadius = config.getFloat("bloom_radius", bloom.radius);
		world.contrast = config.getFloat("contrast", grading.contrast);
		world.saturation = config.getFloat("saturation", grading.saturation);
		world.colorFilter = Data.color(grading.filter);
		world.camera.fieldOfView = lens.fieldOfView = .87;
		world.camera.near = lens.near = .3;
		world.camera.far = lens.far = 120;
	}

	override function tickMore(step:Float):Void {
		super.tickMore(step);
		lamps.tick(waited + ticks * step, step, hero, monsters);
		smoke.tick(monsters, step);
	}

	override function burstFrom(x:Float, floor:Float, z:Float):Void {
		var from = hero.transform.position;
		spray.throwFrom(x, floor, z, from.x, from.z);
	}

	override function struck(monster:Monster, floor:Float, died:Bool):Void {
		var p = monster.transform.position, from = hero.transform.position;
		if (died)
			blood.pool(p.x, floor, p.z);
		else
			blood.splash(p.x, floor, p.z, from.x, from.z);
		gore.strike(monster, from.x, from.z);
	}

	override public function update(delta:Float):Void {
		if (stage != Playing)
			wait(delta);
		else if (still != null) {
			look();
			return;
		}
		if (measurement != null && world.camera.target != null) {
			countLights();
			measurement.count("decals", quality.word("decals") == "none" ? 0 : blood.countShown());
		}
		super.update(delta);
		if (world.camera.target == null)
			return;
		world.camera.computeDrawnPosition(eye);
		hero.computeDrawnPosition(middle);
		hall.open(delta, eye, middle);
		flames.feed(delta, middle.x, middle.z);
		smoke.show();
		blood.show(delta);
		gore.clean(monsters);
	}

	// A frame of the still test.
	function look():Void {
		if (still.view < 0)
			// The frames before it, behind the cover, aren't its.
			frames = 0;
		var moved = still.next();
		lamps.tick(still.seconds, 0, hero, monsters);
		if (moved)
			lamps.settle(hero, monsters);
		lamps.stay();
		world.camera.resetInterpolation();
		frames++;
		if (measurement != null) {
			countLights();
			measurement.count("decals", blood.countShown());
			measurement.count("in_view", countInView());
			if (measurement.record(frames, monsters.length))
				application.quit();
		}
		world.camera.computeDrawnPosition(eye);
		hero.computeDrawnPosition(middle);
		hall.open(Still.STEP, eye, middle);
		flames.feed(Still.STEP, middle.x, middle.z);
	}

	function countInView():Int {
		var seen = 0;
		for (monster in monsters) {
			var p = monster.transform.position;
			if (world.camera.isInView(p.x, p.y, p.z))
				seen++;
		}
		return seen;
	}

	function countLights():Void {
		world.camera.computeDrawnPosition(lens.transform.position);
		lens.transform.rotation.copyFrom(world.camera.transform.rotation);
		var window = application.window;
		lens.computeFrustum(window.viewportWidth / window.viewportHeight, view);
		measurement.count("lights", lamps.countSeen(view));
		measurement.count("casting", lamps.countCasting());
		if (still != null || Measurement.isTimed(frames + 1)) {
			shadowMiB = Math.max(shadowMiB, lamps.measureShadows());
			measurement.add("shadow_mb", Math.round(shadowMiB * 10) / 10);
		}
	}
}
