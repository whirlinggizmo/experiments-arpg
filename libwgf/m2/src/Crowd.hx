import wgf.*;

/**
	How many zombies a machine draws at 60 frames a second (`crowd=<most>`), which isn't one of the suite's milestones: they stand around the
	hero, all of them on the screen, running in place, more of them at each step. It prints one line of JSON, each step's times in `steps`.

	A step whose frames come late while the main thread's time in them (`frame_ms`) is well short of 16.7 ms is held up by the GPU.
**/
class Crowd {
	static final COUNTS = [0, 50, 100, 150, 200, 250, 300, 400, 500, 600];
	static inline final WARM_UP = 90;
	static inline final TIMED = 240;
	static inline final SPACING = 0.5;
	// Past this many milliseconds between frames, more zombies aren't tried.
	static inline final ENOUGH = 34.0;

	/** Where the hero stands: open floor, the crowd's places around it nearest first. **/
	public static final CENTER = [0.0, 0.0, 6.2];

	final monsters:Array<Monster>;
	final machine:String;
	final done:Array<Dynamic> = [];
	var step = 0;
	var frames = 0;
	var last = 0.0;
	var cost:Array<Float> = [];
	var between:Array<Float> = [];
	final parts:Map<String, Float> = [];

	public function new(monsters:Array<Monster>, machine:String) {
		this.monsters = monsters;
		this.machine = machine;
		show();
	}

	/** Returns `count` places on the lower floor, clear of its walls and stairs, nearest the center first. **/
	public static function places(count:Int):Array<Array<Float>> {
		final all = [];
		for (i in -18...19)
			for (j in -18...19) {
				final x = CENTER[0] + i * SPACING, z = CENTER[2] + j * SPACING;
				final far = Math.sqrt(i * i + j * j) * SPACING;
				final wall = Math.abs(x) < 2.1 && Math.abs(z - 4.5) < 0.8 || Math.abs(Math.abs(x) - 6.75) < 0.8 && z > 1.7 && z < 8.8;
				if (far > 0.8 && !wall && z > -0.6 && z < 10.0)
					all.push({x: x, z: z, far: far});
			}
		all.sort((a, b) -> a.far < b.far ? -1 : a.far > b.far ? 1 : 0);
		return [for (p in all.slice(0, count)) [p.x, 0.0, p.z]];
	}

	function show() {
		for (i in 0...monsters.length)
			monsters[i].actor.setEnabled(i < COUNTS[step]);
		frames = 0;
		cost = [];
		between = [];
		parts.clear();
	}

	function means():Dynamic {
		final all = {};
		for (name => time in parts)
			Reflect.setField(all, name, Measurement.round(time));
		return all;
	}

	/** Times a frame, and returns whether the crowd is done, its line printed. **/
	public function record():Bool {
		final now = haxe.Timer.stamp();
		if (++frames > WARM_UP + 1) {
			cost.push(Loop.getFrameCost() * 1000);
			between.push((now - last) * 1000);
			for (name => part in ["physics" => FramePart.PHYSICS, "animation" => FramePart.ANIMATION, "skinning" => FramePart.SKINNING, "draw" => FramePart.DRAW, "game" => FramePart.APP])
				parts[name] = (parts.exists(name) ? parts[name] : 0) + Debug.getFramePartTime(part) * 1000 / TIMED;
		}
		last = now;
		if (cost.length < TIMED)
			return false;
		final interval = Measurement.summary(between);
		done.push({
			monsters: COUNTS[step],
			frame_ms: Measurement.summary(cost),
			interval_ms: interval,
			parts_ms: means(),
			draws: Render.getDrawCalls(),
			triangles: Render.getTriangleCount()
		});
		step++;
		if (step < COUNTS.length && COUNTS[step] <= monsters.length && interval.mean < ENOUGH) {
			show();
			return false;
		}
		Measurement.print({
			suite: 1,
			engine: "libwgf",
			engine_version: Commit.get(),
			milestone: "M2 crowd",
			machine: machine,
			resolution: [Render.getWidth(), Render.getHeight(), 1],
			msaa: Window.getMsaaSamples(),
			frame_ms: done[done.length - 1].frame_ms,
			interval_ms: interval,
			steps: done
		});
		return true;
	}
}
