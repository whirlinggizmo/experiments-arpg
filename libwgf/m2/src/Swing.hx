import Data.SwingData;

/**
	The hero's swings, worked out from ticks alone: which clip plays and how far into it, when a stroke hits, and how far it steps ahead.
	It doesn't call the engine, so a server without any graphics works out the same from the same input. What is drawn follows it (Hero.show).

	A press plays a stroke. The next follows for a press during it, or while the button is held, the first again after the last. When none
	follows, the stroke's return to rest plays until the hero moves or swings.
**/
class Swing {
	/** The clip that plays, "" for none, the seconds into it at the tick before and now, and whether it is on the whole body. **/
	public var clip(default, null) = "";

	public var before(default, null) = 0.0;
	public var clock(default, null) = 0.0;
	public var whole(default, null) = false;

	/** The heading a swing steps along, which holds until the next stroke. **/
	public var heading(default, null) = 0.0;

	/** Whether a stroke hits in this tick. **/
	public var striking(default, null) = false;

	/** Whether a stroke is on, not only the return from one. **/
	public var swinging(get, never):Bool;

	/** Counts the changes of clip or of the body's part it plays on, for what draws them, and how long the last one blends, in seconds. **/
	public var changes(default, null) = 0;

	public var blend(default, null) = 0.0;

	/** The foot the stroke that has just started turns on, -1 where none: a stroke in place, a return, or none. **/
	public var foot(default, null) = -1;

	/** The hero's move in this tick, in meters across the floor: the stroke's step, and its turn about its foot. **/
	public var moveX(default, null) = 0.0;

	public var moveZ(default, null) = 0.0;

	// How long before and after its hit a stroke cuts, in its clip's seconds.
	static inline final CUT = 0.1;
	// How long the hero is moved about the foot it turns on.
	static inline final TURN = 0.15;

	final data:SwingData;
	var stroke = -1;
	var asked = false;
	// The move left that brings the hero to where the foot it turns on asks, and its seconds.
	var turnX = 0.0;
	var turnZ = 0.0;
	var turning = 0.0;
	// The heading of the clip that stepped in this tick.
	var stepping = 0.0;

	public function new(data:SwingData) {
		this.data = data;
	}

	inline function get_swinging():Bool
		return stroke >= 0;

	/** Returns whether a stroke's blade is on its way through, around its hit, at a time in the clip. **/
	public function cuts(time:Float):Bool
		return stroke >= 0 && Math.abs(time - data.strokes[stroke].hit_seconds) <= CUT;

	/**
		Advances a tick. `aim` is the heading toward the cursor, `facing` the hero's, and `holding` keeps a swing begun standing in place.
	**/
	public function tick(pressed:Bool, held:Bool, moving:Bool, holding:Bool, aim:Float, facing:Float, delta:Float) {
		if (clip == "")
			heading = facing;
		final step = advance(pressed, held, moving, holding, aim, delta);
		moveX = Math.sin(stepping) * step;
		moveZ = Math.cos(stepping) * step;
		stepping = heading;
		if (turning > 0 && whole) {
			final part = Math.min(1, delta / turning);
			moveX += turnX * part;
			moveZ += turnZ * part;
			turnX -= turnX * part;
			turnZ -= turnZ * part;
			turning -= delta;
		}
	}

	// Moves on to what the tick does, and returns how far the clip stepped ahead in it.
	function advance(pressed:Bool, held:Bool, moving:Bool, holding:Bool, aim:Float, delta:Float):Float {
		striking = false;
		if (clip == "") {
			if (pressed || held)
				begin(0, 0.08, moving, holding, aim);
			return 0;
		}
		before = clock;
		clock += delta * data.time_scale;
		final step = whole && !moving ? travelled(clock) - travelled(before) : 0.0;
		if (stroke < 0) {
			if (pressed || held)
				begin(0, 0.08, moving, holding, aim);
			else if (moving || clock >= lasts())
				end();
			return step;
		}
		asked = asked || pressed;
		final now = data.strokes[stroke];
		striking = before < now.hit_seconds && clock >= now.hit_seconds;
		if (clock < now.end_seconds) {
			// A swing begun standing leaves the legs to the run once the hero moves.
			if (whole && moving) {
				whole = false;
				change(0.12);
			}
		} else if (asked || held) {
			// Each stroke may turn; the last one's follow-through is eased back to the first's stance.
			final next = (stroke + 1) % data.strokes.length;
			begin(next, next == 0 ? 0.2 : 0.08, moving, holding, aim);
		} else if (whole) {
			stroke = -1;
			if (now.back != now.clip)
				play(now.back, 0.08); // a clip that holds its own return runs on
		} else
			end();
		return step;
	}

	function begin(next:Int, fade:Float, moving:Bool, holding:Bool, aim:Float) {
		final feet = stroke >= 0 ? data.strokes[stroke].ends : data.stance, was = heading;
		final from = whole || clip == "", now = data.strokes[next];
		stroke = next;
		asked = false;
		heading = aim;
		whole = !moving && !holding;
		play(now.clip, fade);
		turning = 0;
		if (!whole || !from)
			return;
		// The foot stays where the last stroke left it, so the hero moves to where that foot is this stroke's.
		foot = now.turns_on == "left" ? 0 : 1;
		final left = feet[foot], right = now.at;
		turnX = across(left, was) - across(right, heading);
		turnZ = along(left, was) - along(right, heading);
		turning = TURN;
	}

	// A place (ahead, left) of a heading, on the world's x and z.
	static function across(at:Array<Float>, heading:Float):Float
		return at[0] * Math.sin(heading) + at[1] * Math.cos(heading);

	static function along(at:Array<Float>, heading:Float):Float
		return at[0] * Math.cos(heading) - at[1] * Math.sin(heading);

	function play(next:String, fade:Float) {
		clip = next;
		before = clock = 0;
		change(fade);
	}

	function end() {
		stroke = -1;
		clip = "";
		whole = false;
		change(0.2);
	}

	function change(fade:Float) {
		changes++;
		blend = fade;
		foot = -1;
	}

	// The clip's length, from its steps.
	function lasts():Float {
		return (data.steps[clip].length - 1) / data.step_rate;
	}

	// How far the clip has stepped ahead by a time in it.
	function travelled(time:Float):Float {
		final along = data.steps[clip];
		final f = time * data.step_rate, i = Std.int(f);
		return i >= along.length - 1 ? along[along.length - 1] : along[i] + (along[i + 1] - along[i]) * (f - i);
	}
}
