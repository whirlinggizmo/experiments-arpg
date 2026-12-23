import wgf.*;

/**
	M1's locomotion: a forward and a backward run, and an orientation warp, as the 360run testbed plays them.

	The run nearer the travel, measured from the hero's facing, plays (switched with HYSTERESIS). The rest of the angle is the warp:
	the lowest joint that carries both the legs and the spine (the pivot) turns about the world's up toward the travel, and the
	spine and the head turn back, so the chest and the head stay on the aim. The warp is a bounded angle, eased by an unwrapped
	difference and held within MOST_WARP: a wrapped difference went the long way at the switch between the runs.

	The turns are made on the pose the clips set this frame, so they don't add up from frame to frame.
**/
class Warp {
	static final DEG = Math.PI / 180;
	static final HYSTERESIS = 12 * DEG;
	static final MOST_WARP = 105 * DEG;
	// The most the spine turns on top of the pivot, and the most of the aim it takes ahead of the facing.
	static final MOST_SPINE = 90 * DEG;
	static final MOST_AIM = 70 * DEG;
	// The share of the warp's counter-turn the spine takes; the head takes the rest.
	static inline final TORSO = 0.85;
	static inline final WARP_RATE = 18.0;
	static inline final LOCO_RATE = 14.0;

	// Filled by each turn, so a frame doesn't make any.
	static final vector = new Vec3();
	static final turned = new Quat();
	static final pose = new Quat();

	final pivot:Actor;
	final spine:Array<{joint:Actor, share:Float}>;
	final head:Array<{joint:Actor, share:Float}>;

	// Whether the backward run plays, the warp (radians, toward the hero's left), and how much the hero runs (0 standing, 1 running).
	public var backward(default, null) = false;
	public var warp(default, null) = 0.0;
	var loco = 0.0;
	var theta = 0.0;

	/**
		Finds the joints on `model`: `thigh` and `spineBase` name a thigh and the spine's lowest joint, from which the pivot is found;
		`spine` and `head` name the joints that turn back, each with its share of the turn.
	**/
	public function new(model:Model, thigh:String, spineBase:String, spine:Array<{name:String, share:Float}>,
			head:Array<{name:String, share:Float}>) {
		final above:Array<Actor> = [];
		var joint = model.findNode(spineBase).getParent();
		while (joint != 0 && joint != model) {
			above.push(joint);
			joint = joint.getParent();
		}
		joint = model.findNode(thigh).getParent();
		while (joint != 0 && above.indexOf(joint) < 0)
			joint = joint.getParent();
		pivot = joint;
		this.spine = [for (s in spine) {joint: model.findNode(s.name), share: s.share}];
		this.head = [for (h in head) {joint: model.findNode(h.name), share: h.share}];
	}

	/**
		Chooses the run and eases the warp: `facing` is the hero's heading (radians about y, 0 along +z), `vx` and `vz` its velocity
		across the floor, and `runSpeed` its full speed. Returns true when the run switches.
	**/
	public function update(delta:Float, facing:Float, vx:Float, vz:Float, runSpeed:Float):Bool {
		final speed = Math.sqrt(vx * vx + vz * vz);
		final aheadX = Math.sin(facing), aheadZ = Math.cos(facing);
		// The travel from the facing, toward the hero's left (its left is +x when it faces +z).
		if (speed > 0.05)
			theta = Math.atan2(vx * aheadZ - vz * aheadX, vx * aheadX + vz * aheadZ);
		loco += (smoothstep(0.1, 0.45, speed / runSpeed) - loco) * (1 - Math.exp(-LOCO_RATE * delta));
		final fromForward = Math.abs(theta), fromBackward = Math.PI - fromForward;
		final was = backward;
		if (backward ? fromForward < fromBackward - HYSTERESIS : fromBackward < fromForward - HYSTERESIS)
			backward = !backward;
		final target = loco > 0.01 ? clamp(wrap(theta - (backward ? Math.PI : 0)), MOST_WARP) : 0;
		warp = clamp(warp + (target - warp) * (1 - Math.exp(-WARP_RATE * delta)), MOST_WARP);
		return backward != was;
	}

	/**
		Turns the joints over this frame's pose: the pivot by the warp, the spine and the head back. `aim` is the angle the aim is
		ahead of the facing (toward the hero's left), which the spine takes too.
	**/
	public function apply(aim:Float) {
		final w = warp * loco;
		turn(pivot, w);
		final torso = clamp(-w * TORSO + clamp(aim, MOST_AIM), MOST_SPINE);
		for (s in spine)
			turn(s.joint, torso * s.share);
		for (h in head)
			turn(h.joint, -w * (1 - TORSO) * h.share);
	}

	// Turns a joint about the world's up by `radians`, over its pose: the world's up in its parent's directions is the axis.
	static function turn(joint:Actor, radians:Float) {
		if (Math.abs(radians) < 1e-5)
			return;
		final parent = joint.getParent();
		final ex = parent.getWorldDirection(1, 0, 0, vector).y, ey = parent.getWorldDirection(0, 1, 0, vector).y;
		final ez = parent.getWorldDirection(0, 0, 1, vector).y;
		Quat.fromAxisAngle(vector.set(ex, ey, ez), radians, turned);
		Quat.fromEuler(joint.getRotation(vector), pose);
		turned.mul(pose, pose).toEuler(vector);
		joint.setRotation(vector.x, vector.y, vector.z);
	}

	public static function wrap(radians:Float):Float {
		var a = radians % (2 * Math.PI);
		if (a > Math.PI)
			a -= 2 * Math.PI;
		if (a < -Math.PI)
			a += 2 * Math.PI;
		return a;
	}

	static function clamp(value:Float, most:Float):Float {
		return value > most ? most : value < -most ? -most : value;
	}

	static function smoothstep(a:Float, b:Float, x:Float):Float {
		final t = Math.max(0, Math.min(1, (x - a) / (b - a)));
		return t * t * (3 - 2 * t);
	}
}
