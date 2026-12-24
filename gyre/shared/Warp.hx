import helix.gyre.Animator3d;
import helix.math.Quaternion;

/** The hero's run toward any direction with two runs, one ahead and one behind, and an orientation warp (docs/SPEC.md, M1).

	The run nearer the travel plays. The angle left between its direction and the travel's is the warp: the pivot, the lowest bone that
	carries both the legs and the spine, turns by it, and the spine, the neck and the head turn back, so the head stays on the aim. */
class Warp {
	static final DEGREE = Math.PI / 180;
	// How much nearer the other run is before it plays.
	static final HYSTERESIS = 12 * DEGREE;
	static final MOST_WARP = 105 * DEGREE;
	// The most the spine turns, and the most of the angle the facing hasn't reached it takes.
	static final MOST_SPINE = 90 * DEGREE;
	static final MOST_AIM = 70 * DEGREE;
	// The spine's part of the turn back; the neck and the head take the rest.
	static inline final SPINE = .85;
	// How fast the warp follows its angle, and fades in and out as the hero starts and stops, a second.
	static inline final WARP_RATE = 18.;
	static inline final MOVING_RATE = 14.;

	/** Gets whether the run behind plays. */
	public var backward(default, null) = false;

	// The warp and the travel's angle from the facing, toward the hero's left, and how much of the warp is applied (0 standing, 1 moving).
	var warp = 0.;
	var travel = 0.;
	var moving = 0.;

	final animator:Animator3d;
	final pivot:String;
	final spine:Array<String>;
	final neck:String;
	final head:String;
	final turn = new Quaternion();

	/** Creates the warp of a character's bones.

		@param animator  The character's animator.
		@param pivot  The lowest bone that carries both the legs and the spine.
		@param spine  The spine's three bones, from the lowest.
		@param neck  The neck's bone.
		@param head  The head's bone. */
	public function new(animator:Animator3d, pivot:String, spine:Array<String>, neck:String, head:String) {
		this.animator = animator;
		this.pivot = pivot;
		this.spine = spine;
		this.neck = neck;
		this.head = head;
	}

	/** Chooses the run and turns the bones for a frame.

		@param delta  The frame's seconds.
		@param facing  The hero's facing, radians about y, 0 along +z.
		@param unreached  The angle to the aim the facing hasn't reached.
		@param moveX  The hero's direction across x, 0 with moveZ while it stands.
		@param moveZ  The hero's direction across z.
		@return  True when the other run plays from now. */
	public function update(delta:Float, facing:Float, unreached:Float, moveX:Float, moveZ:Float):Bool {
		var moves = moveX != 0 || moveZ != 0;
		if (moves)
			travel = wrap(Math.atan2(moveX, moveZ) - facing);
		moving += ((moves ? 1 : 0) - moving) * (1 - Math.exp(-MOVING_RATE * delta));
		var fromAhead = Math.abs(travel), fromBehind = Math.PI - fromAhead;
		var changes = backward ? fromAhead < fromBehind - HYSTERESIS : fromBehind < fromAhead - HYSTERESIS;
		if (changes)
			backward = !backward;
		// Eased by the plain difference: a wrapped one would go the long way round as the runs change.
		var target = clamp(backward ? wrap(travel - Math.PI) : travel, MOST_WARP);
		warp += (target - warp) * (1 - Math.exp(-WARP_RATE * delta));

		var applied = warp * moving;
		var bend = clamp(clamp(unreached, MOST_AIM) - applied * SPINE, MOST_SPINE);
		var nod = -applied * (1 - SPINE);
		turnBone(pivot, applied);
		turnBone(spine[0], bend * .3);
		turnBone(spine[1], bend * .35);
		turnBone(spine[2], bend * .35);
		turnBone(neck, nod * .4);
		turnBone(head, nod * .6);
		return changes;
	}

	function turnBone(bone:String, radians:Float):Void {
		turn.set(0, Math.sin(radians / 2), 0, Math.cos(radians / 2));
		animator.setBoneTurn(bone, turn);
	}

	/** Returns an angle within half a turn either way.

		@param radians  The angle.
		@return  The angle, from -PI to PI. */
	public static function wrap(radians:Float):Float
		return radians - 2 * Math.PI * Math.fround(radians / (2 * Math.PI));

	static function clamp(value:Float, most:Float):Float
		return value > most ? most : value < -most ? -most : value;
}
