import wgf.*;

/** The suite's timed run (docs/MEASUREMENTS.md): 120 frames to warm up, then 600 timed, each part's milliseconds on the main thread
	from libwgf's figures for the frame before, printed as one line of JSON.

	- A frame's time is its cost (Loop.getFrameCost): from its start to its drawing's end.
	- The parts are libwgf's frame parts (Debug.getFramePartTime): `game` is APP, the tick and frame callbacks.
	- The warp's turns are made in the frame callback but pose the hero, so their time is moved from `game` to `animation`.
	- The steps are the frame's ticks (Debug.getFrameTicks).

	The sizes on the web (`code_gzip`, `assets_gzip`) are the runner's to add, as it serves the files. */
class Measurement {
	static inline final WARM_UP = 120;
	static inline final TIMED = 600;

	final milestone:String;
	final machine:String;
	final counts:Null<Dynamic>;
	final settings:Null<Dynamic>;
	final frame:Array<Float> = [];
	// The milliseconds between two frames past which they are a stall.
	static inline final STALL = 250;

	final interval:Array<Float> = [];
	final physics:Array<Float> = [];
	final animation:Array<Float> = [];
	final skinning:Array<Float> = [];
	final draw:Array<Float> = [];
	final game:Array<Float> = [];
	final steps:Array<Float> = [];
	final alive:Array<Float> = [];
	final means:Map<String, Array<Float>> = [];
	final mosts:Map<String, Array<Float>> = [];
	final leasts:Map<String, Float> = [];
	final marks:Array<String> = [];
	var draws = 0.0;
	var triangles = 0.0;
	var last = 0.0;
	// The seconds the warp's turns ran, this frame and the frame before.
	var posing = 0.0;
	var posedBefore = 0.0;
	// The views of the still test (docs/SPEC.md), 0 for the usual run, the frames from each that aren't timed and those that are, and whether
	// this frame's counts are a timed frame's.
	var views = 0;
	var settled = 0;
	var viewed = 0;
	var counting = true;

	/** Creates a run.

		@param milestone  The milestone's name in the line: `M1`.
		@param machine  The machine's name in the line: `desk` or `laptop`.
		@param counts  What the milestone's bar counts (`{monsters: 50}`), or null, which is left out.
		@param settings  The graphics settings of the run, or null, which is left out. */
	public function new(milestone:String, machine:String, ?counts:Dynamic, ?settings:Dynamic) {
		this.milestone = milestone;
		this.machine = machine;
		this.counts = counts;
		this.settings = settings;
		// The parts are timed from the frame after the first ask.
		Debug.getFramePartTime(FramePart.APP);
	}

	/** Times views in turn, in place of the usual run's frames, for the still test.
		@param count  How many views.
		@param settleFrames  The frames from each that aren't timed, its first.
		@param timedFrames  The frames after them, which are. */
	public function lookFrom(count:Int, settleFrames:Int, timedFrames:Int) {
		views = count;
		settled = settleFrames;
		viewed = timedFrames;
		counting = false;
	}

	/** Notes the seconds this frame's callback spent posing the hero's joints. */
	public function posed(seconds:Float)
		posing = seconds;

	/** Notes how many monsters are alive in this frame. **/
	public function living(count:Int)
		if (counting)
			alive.push(count);

	/** Notes a count of this frame's, whose mean over the timed frames is in the line under its name. **/
	public function counted(name:String, count:Float) {
		if (!counting)
			return;
		if (!means.exists(name))
			means[name] = [];
		means[name].push(count);
	}

	/** Notes a figure of this frame's, whose most over the timed frames is in the line under its name. **/
	public function peaked(name:String, value:Float) {
		if (!counting)
			return;
		if (!mosts.exists(name))
			mosts[name] = [];
		mosts[name].push(value);
	}

	/** Has the line say `true` under a name. **/
	public function mark(name:String)
		marks.push(name);

	/** Notes a figure of this frame's, whose least over the timed frames is in the line under its name. For the usual run alone. **/
	public function lowest(name:String, value:Float) {
		// The frames noted before the first record of a timed one are the warm-up's.
		if (counting && frame.length > 0 && (!leasts.exists(name) || value < leasts[name]))
			leasts[name] = value;
	}

	/** Records the frame before's figures, and prints the line after the last timed frame.

		@param count  The frames run so far, this one included.
		@return  True once the line is printed. */
	public function record(count:Int):Bool {
		final now = haxe.Timer.stamp();
		// The figures read in a frame are the frame before's, so the timed frames are those before WARM_UP + TIMED + 1.
		if (views > 0 ? count > 1 && (count - 2) % (settled + viewed) >= settled : count > WARM_UP + 1) {
			frame.push(Loop.getFrameCost() * 1000);
			interval.push((now - last) * 1000);
			physics.push(Debug.getFramePartTime(FramePart.PHYSICS) * 1000);
			animation.push((Debug.getFramePartTime(FramePart.ANIMATION) + posedBefore) * 1000);
			skinning.push(Debug.getFramePartTime(FramePart.SKINNING) * 1000);
			draw.push(Debug.getFramePartTime(FramePart.DRAW) * 1000);
			game.push((Debug.getFramePartTime(FramePart.APP) - posedBefore) * 1000);
			steps.push(Debug.getFrameTicks());
			draws += Render.getDrawCalls();
			triangles += Render.getTriangleCount();
		}
		last = now;
		posedBefore = posing;
		// This frame's figures come with the next one's record.
		if (views > 0)
			counting = count % (settled + viewed) >= settled;
		final timed = views > 0 ? views * viewed : TIMED;
		if (frame.length < timed)
			return false;
		final line:Dynamic = {
			suite: 1,
			engine: "libwgf",
			engine_version: Commit.get(),
			milestone: milestone,
			target: #if js "web" #else "native" #end,
			machine: machine,
			threads: 1,
			resolution: [Render.getWidth(), Render.getHeight(), round(Render.getDpiScale())],
			scale_3d: round(Render.get3dScale()),
			msaa: Render.get3dMsaaSamples(),
			frames: timed,
			frame_ms: summary(frame),
			interval_ms: summary(interval),
			stalls: stalls(interval),
			parts_ms: {
				physics: summary(physics),
				animation: summary(animation),
				skinning: summary(skinning),
				draw: summary(draw),
				game: summary(game)
			},
			steps: {mean: round(mean(steps)), max: Std.int(most(steps))},
			draws: Math.round(draws / timed),
			triangles: Math.round(triangles / timed)
		};
		if (counts != null)
			Reflect.setField(line, "counts", counts);
		if (settings != null)
			Reflect.setField(line, "settings", settings);
		if (alive.length > 0)
			Reflect.setField(line, "alive", round(mean(alive.slice(-timed))));
		for (name => values in means)
			Reflect.setField(line, name, round(mean(values.slice(-timed))));
		for (name => values in mosts)
			Reflect.setField(line, name, round(most(values.slice(-timed))));
		for (name in marks)
			Reflect.setField(line, name, true);
		for (name => value in leasts)
			Reflect.setField(line, name, round(value));
		if (views > 0) {
			line.still = true;
			line.views = [
				for (i in 0...views) {
					final part = (values:Array<Float>) -> round(mean(values.slice(i * viewed, (i + 1) * viewed)));
					final one:Dynamic = {interval_ms: part(interval), frame_ms: part(frame), stalls: stalls(interval.slice(i * viewed, (i + 1) * viewed))};
					for (name in ["in_view", "lights", "casting", "decals"])
						if (means.exists(name))
							Reflect.setField(one, name, part(means[name]));
					one;
				}
			];
		}
		print(line);
		return true;
	}

	/** Prints a line, with the browser's name, the GPU's, and whether the page is isolated added on the web. **/
	public static function print(line:Dynamic) {
		var text = haxe.Json.stringify(line);
		#if js
		// The browser's name and whether the page is cross-origin isolated, from the page.
		text = text.substr(0, text.length - 1)
			+ ',"browser":'
			+ haxe.Json.stringify(browser())
			+ ',"gpu":'
			+ haxe.Json.stringify(gpu())
			+ ',"isolated":'
			+ (js.Syntax.code("globalThis.crossOriginIsolated === true") ? "true" : "false")
			+ "}";
		js.Syntax.code("console.log({0})", text);
		#else
		Sys.println(text);
		#end
	}

	#if js
	// The GPU's name, from a context of its own, which is let go.
	public static function gpu():String {
		return js.Syntax.code("(() => { const g = document.createElement('canvas').getContext('webgl2', {powerPreference: 'high-performance'});
			if (!g) return 'unknown'; const e = g.getExtension('WEBGL_debug_renderer_info');
			const name = g.getParameter(e ? e.UNMASKED_RENDERER_WEBGL : g.RENDERER);
			g.getExtension('WEBGL_lose_context')?.loseContext(); return name; })()");
	}

	static function browser():String {
		final agent:String = js.Syntax.code("navigator.userAgent");
		// Edge's agent names Chrome too, before itself.
		for (name in ["Edg", "Chromium", "Chrome"]) {
			final found = new EReg(name + "/([0-9]+)", "");
			if (found.match(agent))
				return (name == "Edg" ? "Edge" : name) + " " + found.matched(1);
		}
		return agent;
	}
	#end

	/** Returns the values' mean and 95th percentile. **/
	public static function summary(values:Array<Float>):{mean:Float, p95:Float} {
		final sorted = values.copy();
		sorted.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return {mean: round(mean(values)), p95: round(sorted[Std.int(Math.ceil(sorted.length * 0.95)) - 1])};
	}

	// The times between frames over STALL, and their sum.
	static function stalls(intervals:Array<Float>):{count:Int, ms:Float} {
		var count = 0, sum = 0.0;
		for (one in intervals)
			if (one > STALL) {
				count++;
				sum += one;
			}
		return {count: count, ms: round(sum)};
	}

	static function mean(values:Array<Float>):Float {
		var sum = 0.0;
		for (value in values)
			sum += value;
		return sum / values.length;
	}

	static function most(values:Array<Float>):Float {
		var top = 0.0;
		for (value in values)
			if (value > top)
				top = value;
		return top;
	}

	/** Returns a value to three places. **/
	public static function round(value:Float):Float
		return Math.round(value * 1000) / 1000;
}
