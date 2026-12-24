import Data.StrokeData;
import Data.SwingData;

/** The hero's swing (docs/SPEC.md, M2), worked out from the ticks alone: which clip is on and how far into it, when a stroke hits, and how
	far it carries the hero. What is drawn follows it, so the same input gives the same fight whatever draws it. */
class Swing {
	// The seconds over which the hero is moved about the foot a stroke turns on.
	static inline final TURN_SECONDS = .15;
	// How long before and after its hit a stroke cuts, in its clip's seconds.
	static inline final CUT_SECONDS = .1;
	// The blends' seconds: into a stroke, from the last stroke to the first, off the legs as the hero moves, and out of the swing.
	static inline final STROKE_BLEND = .08;
	static inline final AGAIN_BLEND = .2;
	static inline final LEGS_BLEND = .12;
	static inline final END_BLEND = .2;

	/** Gets the clip that is on, or null. */
	public var clip(default, null):Null<String> = null;

	/** Gets the time in the clip, in its own seconds. */
	public var time(default, null) = 0.;

	/** Gets whether it moves the whole body and steps, rather than the upper body alone. */
	public var whole(default, null) = false;

	/** Gets the heading a stroke steps along, which stays until the next. */
	public var heading(default, null) = 0.;

	/** Gets whether a stroke hits in this tick. */
	public var hits(default, null) = false;

	/** Gets how far it moves the hero in this tick, across x. */
	public var moveX(default, null) = 0.;

	/** Gets how far it moves the hero in this tick, across z. */
	public var moveZ(default, null) = 0.;

	/** Gets how many clips have started. */
	public var clipCount(default, null) = 0;

	/** Gets how many times the clip, or the bones it moves, changed. */
	public var changeCount(default, null) = 0;

	/** Gets the last change's blend, in seconds. */
	public var blend(default, null) = 0.;

	/** Gets whether a stroke's blade is on its way through, around the time it hits. */
	public var cuts(get, never):Bool;

	function get_cuts():Bool
		return stroke >= 0 && Math.abs(time - data.strokes[stroke].hit_seconds) <= CUT_SECONDS;

	final data:SwingData;
	// The stroke that is on, or -1 during its way back, or without a swing.
	var stroke = -1;
	// Whether a press during this stroke asks for the next.
	var queued = false;
	// The move left about the foot the stroke turns on, and its seconds.
	var footX = 0.;
	var footZ = 0.;
	var footSeconds = 0.;

	/** Creates a swing that isn't on.

		@param data  The strokes. */
	public function new(data:SwingData)
		this.data = data;

	/** Works out a tick.

		@param pressed  Whether the attack was pressed since the last tick.
		@param held  Whether it is held.
		@param moving  Whether the keys move the hero.
		@param standing  Whether the hero is held where it is.
		@param aim  The heading toward the cursor.
		@param facing  The hero's heading.
		@param step  The tick's seconds. */
	public function tick(pressed:Bool, held:Bool, moving:Bool, standing:Bool, aim:Float, facing:Float, step:Float):Void {
		hits = false;
		moveX = moveZ = 0;
		var starts = pressed || held;
		if (clip == null) {
			heading = facing;
			if (starts)
				begin(0, STROKE_BLEND, moving, standing, aim);
		} else {
			var before = time;
			time += step * data.time_scale;
			if (whole && !moving) {
				var by = travelled(time) - travelled(before);
				moveX = Math.sin(heading) * by;
				moveZ = Math.cos(heading) * by;
			}
			if (stroke < 0) {
				if (starts)
					begin(0, STROKE_BLEND, moving, standing, aim);
				else if (moving || time >= (data.steps[clip].length - 1) / data.step_rate)
					end();
			} else {
				queued = queued || pressed;
				var now = data.strokes[stroke];
				hits = before < now.hit_seconds && time >= now.hit_seconds;
				if (time >= now.end_seconds)
					follow(now, queued || held, moving, standing, aim);
				else if (whole && moving) {
					// The legs are the run's once the hero moves.
					whole = false;
					changed(LEGS_BLEND);
				}
			}
		}
		if (footSeconds > 0 && whole) {
			var part = Math.min(1, step / footSeconds);
			moveX += footX * part;
			moveZ += footZ * part;
			footX -= footX * part;
			footZ -= footZ * part;
			footSeconds -= step;
		}
	}

	// What follows a stroke that ended: the next one, its way back, or the end.
	function follow(now:StrokeData, again:Bool, moving:Bool, standing:Bool, aim:Float):Void {
		if (again) {
			var next = (stroke + 1) % data.strokes.length;
			begin(next, next == 0 ? AGAIN_BLEND : STROKE_BLEND, moving, standing, aim);
		} else if (!whole)
			end();
		else {
			stroke = -1;
			if (now.back != now.clip) {
				play(now.back, STROKE_BLEND);
			}
		}
	}

	function begin(next:Int, blend:Float, moving:Bool, standing:Bool, aim:Float):Void {
		var feet = stroke < 0 ? data.stance : data.strokes[stroke].ends;
		var turns = clip == null || whole;
		var last = heading, now = data.strokes[next];
		stroke = next;
		queued = false;
		heading = aim;
		whole = !moving && !standing;
		footSeconds = 0;
		if (whole && turns) {
			// The foot stays where it was, so the hero moves to where that foot is this stroke's.
			var was = feet[now.turns_on == "left" ? 0 : 1];
			footX = acrossX(was, last) - acrossX(now.at, heading);
			footZ = acrossZ(was, last) - acrossZ(now.at, heading);
			footSeconds = TURN_SECONDS;
		}
		play(now.clip, blend);
	}

	function play(next:String, blend:Float):Void {
		clip = next;
		time = 0;
		clipCount++;
		changed(blend);
	}

	function end():Void {
		stroke = -1;
		clip = null;
		whole = false;
		changed(END_BLEND);
	}

	function changed(blend:Float):Void {
		changeCount++;
		this.blend = blend;
	}

	// How far the clip has gone by a time in it.
	function travelled(time:Float):Float {
		var steps = data.steps[clip];
		var at = time * data.step_rate, i = Std.int(at);
		return i >= steps.length - 1 ? steps[steps.length - 1] : steps[i] + (steps[i + 1] - steps[i]) * (at - i);
	}

	// A place (ahead, left) of a heading, on the world's x and z.
	static function acrossX(place:Array<Float>, heading:Float):Float
		return place[0] * Math.sin(heading) + place[1] * Math.cos(heading);

	static function acrossZ(place:Array<Float>, heading:Float):Float
		return place[0] * Math.cos(heading) - place[1] * Math.sin(heading);
}
