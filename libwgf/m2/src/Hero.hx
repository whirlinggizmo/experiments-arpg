import wgf.*;

/**
	The hero, moving as M1's does with the keys: two runs with an orientation warp, facing the aim, and a swing of several strokes, on the
	upper body while running.

	Each tick decides where the hero is, which way it faces, and what its swing does. Each frame only draws that, between the last two ticks as
	the hero's place is drawn: the clips, the warp, and a foot kept where it stands move the model, not the hero.
**/
class Hero extends Walker {
	static final data = Data.shared.hero;
	static final SPEED = data.run_speed;
	static final TOES = ["ball_l", "ball_r"];
	// The bones a swing plays from: the whole body's while standing, the upper body's while running or in place.
	static inline final WHOLE = "pelvis";
	static inline final UPPER = "spine_01";
	static inline final BLEND_RATE = 10.0;
	static inline final FADE = 0.2;
	// A struck hero's flinch is held this long before it eases off, and another waits this long after it began.
	static inline final FLINCHES = 0.2;
	static inline final FLINCH_APART = 0.45;
	// It comes on fast and eases off slowly, starting before its clip ends, so the hero doesn't snap back.
	static inline final FLINCH_IN = 0.06;
	static inline final FLINCH_OUT = 0.35;
	// How long the foot a stroke turns on is kept where it stands, and how fast the model is then eased back over the hero.
	static inline final PIN = 0.2;
	static inline final UNPIN_RATE = 3.0;
	// How far under the capsule's foot the toes may be.
	static inline final SOLE = 0.035;
	static final toe = new Vec3();

	/** The hero's health; without any left, the hero starts again. **/
	public var health(default, null) = data.health;

	/** Whether hits don't count, as in the timed run. **/
	public var unhurt = false;

	/** Whether the blade leaves a trail as it cuts; set before the start. **/
	public var trailed = true;

	/** Whether a stroke hits in this tick. **/
	public var striking(get, never):Bool;

	final swing:Swing;
	// The tick's: where the hero was and faced at the tick before, the way it turns toward, and the direction it moves in.
	var wasX = 0.0;
	var wasZ = 0.0;
	var wasFacing = 0.0;
	var wanted = 0.0;

	/** The way the keys move the hero in this tick, a direction or 0. **/
	public var moveX(default, null) = 0.0;

	public var moveZ(default, null) = 0.0;

	// The frame's, from here on.
	var trail:Trail3d = 0;
	var warp:Warp;
	var space:BlendSpace;
	var speed = 0.0;

	/** The heading the hero is drawn facing, in this frame. **/
	public var drawnFacing(default, null) = 0.0;

	// The swing's change that is drawn.
	var drawn = 0;
	// The seconds since the flinch that is on began, or since the last one did.
	var flinch = FLINCH_APART;
	var struck = false;
	// The seconds a foot is still kept in its place, which foot, that place, and how far the model is off the hero for it; and how far the
	// model is lifted, so that a blend of two stances stays on the floor.
	var pinned = 0.0;
	var pinFoot = 0;
	var pinX = 0.0;
	var pinZ = 0.0;
	var offX = 0.0;
	var offZ = 0.0;
	var lift = 0.0;

	public function new(layer:Layer3d, mesh:Mesh, clips:Mesh, x:Float, feet:Float, z:Float) {
		super(layer, mesh, clips, data.turn_rate, x, feet, z);
		swing = new Swing(data.swing);
	}

	inline function get_striking():Bool
		return swing.striking;

	override function start() {
		super.start();
		rig();
		space = BlendSpace.create();
		space.add(data.clips.idle, 0, 0);
		space.add(data.clips.forward, 0, 1);
		space.add(data.clips.backward, 0, -1);
		body.setAnimationLoop(true);
		body.playBlendSpace(space, 0);
		body.setLayerTimeScale(0, 0);
		wasX = x;
		wasZ = z;
	}

	/** Finds the joints the body turns, and hangs the trail on it. **/
	function rig() {
		warp = new Warp(body, "thigh_l", "spine_01", [
			{name: "spine_01", share: 0.3},
			{name: "spine_02", share: 0.35},
			{name: "spine_03", share: 0.35}
		], [{name: "neck_01", share: 0.4}, {name: "Head", share: 0.6}]);
		if (trailed) {
			// From the blade's end at the hand, along it and 0.7 m past its point: about as far as a stroke hits.
			trail = Trail3d.create();
			trail.setParent(body.findNode("hand_r"));
			trail.setEdge(-0.03, 0.1, 0.11, 0.122, 0.403, 1.393);
			trail.setLife(0.2);
			trail.setColor(Color.make(144, 192, 255, 112), Color.make(64, 112, 255, 0));
		}
	}

	/** Moves toward (`mx`, `mz`), a direction or 0, facing the aim, and swings, once a tick. **/
	public function tick(mx:Float, mz:Float, ax:Float, az:Float, pressed:Bool, held:Bool, holding:Bool, delta:Float) {
		look();
		wasX = x;
		wasZ = z;
		wasFacing = facing;
		moveX = mx;
		moveZ = mz;
		final moving = mx != 0 || mz != 0;
		final aim = Math.atan2(ax - x, az - z);
		swing.tick(pressed, held, moving, holding, aim, facing, delta);
		if (moving)
			move(mx * SPEED, mz * SPEED);
		else
			move(swing.moveX / delta, swing.moveZ / delta);
		if (swing.whole)
			wanted = swing.heading;
		else
			wanted = aim;
		facing = turned(wanted, delta);
	}

	/** Hurts the hero. **/
	public function harm(damage:Float) {
		if (unhurt)
			return;
		health -= damage;
		flash = 1;
		struck = true;
		if (health <= 0) {
			final start = data.start;
			health = data.health;
			stand(start[0], start[1], start[2]);
			if (trailed)
				trail.clear();
			wasX = x;
			wasZ = z;
		}
	}

	/** Draws the hero as of this frame: its clips, then the joints turned over the pose. **/
	public function show(delta:Float) {
		final part = Loop.getTickFraction();
		drawnFacing = Warp.wrap(wasFacing + Warp.wrap(facing - wasFacing) * part);
		body.setRotation(0, drawnFacing, 0);
		if (warp.update(delta, drawnFacing, moveX * SPEED, moveZ * SPEED)) {
			final time = body.getAnimationTime();
			body.playBlendSpace(space, FADE);
			body.setAnimationTime(time);
		}
		speed += ((moveX != 0 || moveZ != 0 ? 1 : 0) - speed) * (1 - Math.exp(-BLEND_RATE * delta));
		body.setBlendPosition(0, warp.backward ? -speed : speed);
		body.setAnimationTimeScale(SPEED / (warp.backward ? data.clips.backward_speed : data.clips.forward_speed));
		showSwing(part);
		showFlinch(delta);
		dim(delta);
		warp.apply(Warp.wrap(wanted - drawnFacing));
		plant(part, delta);
	}

	// Plays the swing's clip at its place in it: the layer's own time is held, so what is drawn is the tick's, between the last two as the
	// hero is. A clip fades in over the one before it, which holds still.
	function showSwing(part:Float) {
		if (drawn != swing.changes) {
			drawn = swing.changes;
			if (swing.clip == "")
				body.stopLayerAnimation(0, swing.blend);
			else {
				if (swing.foot >= 0)
					pin(swing.foot, part);
				body.playLayerAnimation(0, body.findAnimation(swing.clip), swing.whole ? WHOLE : UPPER, swing.blend, false);
			}
		}
		final time = swing.before + (swing.clock - swing.before) * part;
		if (swing.clip != "")
			body.setLayerTime(0, time);
		if (trailed)
			trail.setEmitting(swing.cuts(time));
	}

	// Plays the flinch over the upper body, unless a stroke is on, which nothing stops: then a hit only flashes.
	function showFlinch(delta:Float) {
		final was = flinch;
		flinch += delta;
		if (struck && swing.clip == "" && flinch >= FLINCH_APART) {
			flinch = 0;
			body.playLayerAnimation(1, body.findAnimation(Data.shared.monster.hit.clip), UPPER, FLINCH_IN, false);
			// Its 0.33 s are stretched over the easing, so the pose doesn't stand still in it.
			body.setLayerTimeScale(1, 0.6);
		} else if (was < FLINCHES && (flinch >= FLINCHES || swing.clip != "")) {
			flinch = Math.max(flinch, FLINCHES);
			body.stopLayerAnimation(1, FLINCH_OUT);
		}
		struck = false;
	}

	// Notes where the foot a stroke turns on is drawn, to be kept there.
	function pin(foot:Int, part:Float) {
		pinned = PIN;
		pinFoot = foot;
		find(foot, part);
		pinX = toe.x;
		pinZ = toe.z;
	}

	// Sets `toe` to where a toe is drawn: its place on the hero, from where the hero is drawn.
	function find(i:Int, part:Float) {
		body.findNode(TOES[i]).getWorldPosition(toe);
		look();
		toe.x += (wasX - x) * (1 - part);
		toe.z += (wasZ - z) * (1 - part);
	}

	// Moves the model, not the hero, so that the pinned foot stays in its place, and so that the toes stay on the floor.
	function plant(part:Float, delta:Float) {
		if (pinned > 0 && swing.whole) {
			pinned -= delta;
			find(pinFoot, part);
			offX += pinX - toe.x;
			offZ += pinZ - toe.z;
		} else {
			final keep = Math.exp(-UNPIN_RATE * delta);
			pinned = 0;
			offX *= keep;
			offZ *= keep;
		}
		var low = 0.0;
		if (swing.whole)
			for (i in 0...2) {
				find(i, part);
				low = Math.min(low, toe.y - (y - Walker.HEIGHT / 2) - lift + SOLE);
			}
		lift = -low;
		body.setPosition(offX, -Walker.HEIGHT / 2 + lift, offZ);
	}

	/** Logs where the toes are drawn, for measuring the feet (`feet=1`): the clip, its time, the hero's place and facing, then each toe's
		place. **/
	public function log() {
		final part = Loop.getTickFraction();
		look();
		final parts = [swing.clip == "" ? "-" : swing.clip, Std.string(swing.before + (swing.clock - swing.before) * part),
			Std.string(wasX + (x - wasX) * part), Std.string(wasZ + (z - wasZ) * part), Std.string(drawnFacing)];
		for (i in 0...2) {
			find(i, part);
			parts.push('${toe.x} ${toe.y} ${toe.z}');
		}
		Log.message(LogLevel.INFO, "feet " + parts.join(" "));
	}
}
