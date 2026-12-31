import helix.gyre.AnimationData;
import helix.gyre.AnimationLayer3d;
import helix.gyre.BlendSpace;
import helix.gyre.Model3d;
import helix.gyre.NavigationMesh3d;
import helix.gyre.ResourceHandle;
import helix.gyre.Trail3d;
import helix.math.Vector3;

/** The hero: moved by the keys with M1's two runs and their warp, facing the cursor, and swinging (`Swing`), with its whole body while it
	stands and its upper body while it runs. */
class Hero extends Fighter {
	static final data = Data.shared.hero;
	static inline final WHOLE = "pelvis";
	static inline final UPPER = "spine_01";
	static inline final BLEND_RATE = 10.;

	/** Gets the health. At 0 the hero is back at its start, whole. */
	public var health(default, null) = data.health;

	/** Gets or sets whether hits don't count, as in the timed run. */
	public var isUnhurt = false;

	/** Gets the trail its blade leaves as it cuts, or null without one. */
	public var trail(default, null):Null<Trail3d> = null;

	/** Gets the damage it strikes with in this tick, 0 where it doesn't. */
	public var damage(get, never):Float;

	function get_damage():Float
		return swing.hits ? data.swing.damage : 0;

	/** Gets the swing. */
	public final swing = new Swing(data.swing);

	final warp:Warp;
	var running:BlendSpace;
	final arms:AnimationLayer3d;
	final start:Array<Float>;
	var changesDrawn = 0;
	var clipsDrawn = 0;
	var blended = 0.;
	// The way it moves in this tick, and the heading it turns toward.
	var directionX = 0.;
	var directionZ = 0.;
	var wanted = 0.;

	/** Creates the hero at its start.

		@param model  Its character.
		@param clips  Its clips.
		@param navigation  The level's navigation mesh.
		@param start  Its start's feet, x, y and z.
		@param trailed  Whether its blade leaves a trail. */
	public function new(model:Model3d, clips:ResourceHandle<AnimationData>, navigation:NavigationMesh3d, start:Array<Float>, trailed:Bool) {
		super(model, navigation, data.turn_rate);
		this.start = start;
		model.animations.addAnimations(clips);
		running = runningFrom(data.clips.idle);
		model.animator.base.playBlendSpace(running, 0);
		arms = model.animator.createAnimationLayer(UPPER);
		warp = new Warp(model.animator, WHOLE, [UPPER, "spine_02", "spine_03"], "neck_01", "Head");
		if (trailed) {
			// From the blade's end at the hand, along it and .7 m past its point: about as far as a stroke hits.
			trail = model.createBoneNode("hand_r").add(new Trail3d(new Vector3(-.03, .1, .11), new Vector3(.122, .403, 1.393)));
			trail.emitting = false;
			trail.lifetime = .2;
			trail.color = 0x7090c0ff;
			trail.endColor = 0x004070ff;
		}
		stand(start);
	}

	// Its runs, about a clip it stands in.
	static function runningFrom(idle:String):BlendSpace {
		var space = new BlendSpace();
		space.add(idle, 0, 0);
		space.add(data.clips.forward, 0, 1);
		space.add(data.clips.backward, 0, -1);
		return space;
	}

	/** Moves, turns and swings for a tick.

		@param x  The way it moves across x, a direction, or 0 with z.
		@param z  The way it moves across z.
		@param aim  The heading toward the cursor.
		@param pressed  Whether the attack was pressed since the last tick.
		@param held  Whether it is held.
		@param standing  Whether it is held where it is.
		@param step  The tick's seconds. */
	public function tick(x:Float, z:Float, aim:Float, pressed:Bool, held:Bool, standing:Bool, step:Float):Void {
		directionX = x;
		directionZ = z;
		var moving = x != 0 || z != 0;
		swing.tick(pressed, held, moving, standing, aim, facing, step);
		if (trail != null)
			trail.emitting = swing.cuts;
		if (moving)
			walk(x * data.run_speed, z * data.run_speed);
		else
			walk(swing.moveX / step, swing.moveZ / step);
		wanted = swing.whole ? swing.heading : aim;
		turnTo(wanted, step);
	}

	/** Takes health.

		@param damage  How much. */
	public function harm(damage:Float):Void {
		if (isUnhurt)
			return;
		health -= damage;
		if (health <= 0) {
			health = data.health;
			stand(start);
		}
	}

	/** Draws it as the last tick left it: its run, its warp and its swing's clip.

		@param delta  The frame's seconds. */
	public function show(delta:Float):Void {
		var base = model.animator.base;
		var moving = directionX != 0 || directionZ != 0;
		if (warp.update(delta, facing, Warp.wrap(wanted - facing), directionX, directionZ)) {
			var time = base.time;
			base.playBlendSpace(running, .2);
			base.time = time;
		}
		blended += ((moving ? 1 : 0) - blended) * (1 - Math.exp(-BLEND_RATE * delta));
		base.setBlendPosition(0, warp.backward ? -blended : blended);
		base.speed = moving ? data.run_speed / (warp.backward ? data.clips.backward_speed : data.clips.forward_speed) : 1;
		if (changesDrawn == swing.changeCount)
			return;
		changesDrawn = swing.changeCount;
		if (swing.clip == null) {
			arms.stop(swing.blend);
			return;
		}
		var bone = swing.whole ? WHOLE : UPPER;
		if (arms.bone != bone)
			arms.setBone(bone, arms.state == Stopped ? 0 : swing.blend);
		if (clipsDrawn != swing.clipCount) {
			clipsDrawn = swing.clipCount;
			arms.play(swing.clip, swing.blend, false);
			arms.speed = data.swing.time_scale;
		}
	}
}
