import helix.gyre.Application;

/** The suite's timed run (docs/MEASUREMENTS.md): 120 frames to warm up, then 600 timed, each part's
	milliseconds on the main thread from the engine's figures (`Application.performance`), printed as one line of JSON.

	The sizes on the web (`code_gzip`, `assets_gzip`) are the runner's to add, as it serves the files. */
class Measurement {
	static inline final WARM_UP = 120;
	static inline final TIMED = 600;
	// The milliseconds between two frames past which they are a stall.
	static inline final STALL = 250;

	// The views of the still test (docs/SPEC.md), 0 for the usual run, the frames from each that aren't timed and those that are, and the
	// counts' frame's being timed.
	var views = 0;
	var settled = 0;
	var viewed = 0;
	var counts = true;

	final application:Application;
	final machine:String;
	final milestone:String;
	final monsterCount:Int;
	final frame:Array<Float> = [];
	final interval:Array<Float> = [];
	final physics:Array<Float> = [];
	final animation:Array<Float> = [];
	final skinning:Array<Float> = [];
	final draw:Array<Float> = [];
	final game:Array<Float> = [];
	final steps:Array<Float> = [];
	final alive:Array<Float> = [];
	// Each figure `count` was called with, by its name.
	final counted = new Map<String, Array<Float>>();
	// Each figure `countLeast` was called with, by its name.
	final leasts = new Map<String, Array<Float>>();
	// What the milestone adds to the line, by its name.
	final added = new Map<String, Dynamic>();
	var draws = 0.;
	var triangles = 0.;
	var last = 0.;

	/** Creates a run.

		@param application  The application measured.
		@param milestone  The milestone's name in the line: `M1`.
		@param machine  The machine's name in the line: `desk` or `laptop`.
		@param monsterCount  Optional. How many monsters it places, 0 for a milestone without any. */
	public function new(application:Application, milestone:String, machine:String, monsterCount:Int = 0) {
		this.application = application;
		this.machine = machine;
		this.milestone = milestone;
		this.monsterCount = monsterCount;
		#if js
		// A page's runner waits for the line here.
		js.Syntax.code("globalThis.helixResult = null");
		#else
		// The desk's display is 1920 by 1080, the size a run is measured at. A run's line has the size it was drawn at.
		application.window.requestFullscreen(true);
		#end
	}

	/** Times views in turn, in place of the usual run's frames, for the still test.

		@param count  How many views.
		@param settleFrames  The frames from each that aren't timed, its first.
		@param timedFrames  The frames after them, which are. */
	public function lookFrom(count:Int, settleFrames:Int, timedFrames:Int):Void {
		views = count;
		settled = settleFrames;
		viewed = timedFrames;
		counts = false;
	}

	/** Notes a count of this frame's, whose mean over the timed frames is in the line under its name.

		@param name  The name in the line: `in_view`.
		@param value  The count. */
	public function count(name:String, value:Int):Void {
		if (!counts)
			return;
		if (!counted.exists(name))
			counted.set(name, []);
		counted.get(name).push(value);
	}

	/** Notes a count of this frame's, whose least over the timed frames is in the line under its name.

		@param name  The name in the line: `labels_least`.
		@param value  The count. */
	public function countLeast(name:String, value:Int):Void {
		if (!leasts.exists(name))
			leasts.set(name, []);
		leasts.get(name).push(value);
	}

	/** Adds a field to the line, in place of the one added before.

		@param name  The name in the line: `settings`.
		@param value  The value. */
	public function add(name:String, value:Dynamic):Void
		added.set(name, value);

	/** Returns whether the frame being updated is timed.

		@param count  The frames updated so far, this one included.
		@return  True past the warm-up. */
	public static function isTimed(count:Int):Bool
		return count > WARM_UP + 1;

	/** Records a frame's figures, which are the frame before's, and prints the line after the last timed frame.

		@param count  The frames updated so far, this one included.
		@param aliveCount  Optional. The monsters alive now.
		@return  True once the line is printed. */
	public function record(count:Int, aliveCount:Int = 0):Bool {
		var now = haxe.Timer.stamp();
		// The figures read in a frame's update are the frame before's, so the timed frames are those before WARM_UP + TIMED + 1.
		if (views > 0 ? count > 1 && (count - 2) % (settled + viewed) >= settled : count > WARM_UP + 1) {
			var figures = application.performance;
			// Presenting contains the wait for the display natively, which isn't the main thread's work.
			frame.push(figures.frameTime - figures.presentTime);
			interval.push((now - last) * 1000);
			physics.push(figures.physicsTime);
			animation.push(figures.animationTime);
			skinning.push(figures.skinningTime);
			draw.push(figures.drawTime);
			game.push(figures.updateTime);
			steps.push(figures.physicsStepCount);
			alive.push(aliveCount);
			draws += figures.drawCount;
			triangles += figures.triangleCount;
		}
		last = now;
		if (views > 0)
			// This frame's figures come with the next one's record.
			counts = count % (settled + viewed) >= settled;
		var timed = views > 0 ? views * viewed : TIMED;
		if (frame.length < timed)
			return false;
		var line:Dynamic = {
			suite: 1,
			engine: "gyre",
			engine_version: Commit.get(),
			milestone: milestone,
			target: #if js "web" #else "native" #end,
			machine: machine,
			threads: 1,
			resolution: [application.window.viewportWidth, application.window.viewportHeight, application.window.pixelRatio],
			scale_3d: application.graphicsSettings.resolutionScale,
			msaa: application.graphicsSettings.msaaSampleCount,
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
		if (monsterCount > 0) {
			line.counts = {monsters: monsterCount};
			line.alive = round(mean(alive));
		}
		for (name => values in counted)
			Reflect.setField(line, name, round(mean(values.slice(-timed))));
		for (name => values in leasts)
			Reflect.setField(line, name, least(values.slice(-timed)));
		for (name => value in added)
			Reflect.setField(line, name, value);
		if (views > 0) {
			line.still = true;
			line.views = [
				for (i in 0...views) {
					var part = values -> round(mean(values.slice(i * viewed, (i + 1) * viewed)));
					var one:Dynamic = {interval_ms: part(interval), frame_ms: part(frame), stalls: stalls(interval.slice(i * viewed, (i + 1) * viewed))};
					for (name in ["in_view", "lights", "casting", "decals"])
						if (counted.exists(name))
							Reflect.setField(one, name, part(counted.get(name)));
					one;
				}
			];
		}
		var text = haxe.Json.stringify(line);
		#if js
		// The browser's name and whether the page is cross-origin isolated, from the page.
		text = text.substr(0, text.length - 1)
			+ ',"browser":'
			+ haxe.Json.stringify(browser())
			+ ',"isolated":'
			+ (js.Syntax.code("globalThis.crossOriginIsolated === true") ? "true" : "false")
			+ "}";
		js.Syntax.code("console.log({0})", text);
		js.Syntax.code("globalThis.helixResult = JSON.parse({0})", text);
		#else
		Sys.println(text);
		#end
		return true;
	}

	#if js
	static function browser():String {
		var agent:String = js.Syntax.code("navigator.userAgent");
		var found = ~/(Edg|Brave|Chromium|Chrome)\/([0-9]+)/;
		return found.match(agent) ? found.matched(1) + " " + found.matched(2) : agent;
	}
	#end

	static function summary(values:Array<Float>):{mean:Float, p95:Float} {
		var sorted = values.copy();
		sorted.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return {mean: round(mean(values)), p95: round(sorted[Std.int(Math.ceil(sorted.length * .95)) - 1])};
	}

	static function stalls(intervals:Array<Float>):{count:Int, ms:Float} {
		var long = intervals.filter(one -> one > STALL), sum = 0.;
		for (one in long)
			sum += one;
		return {count: long.length, ms: round(sum)};
	}

	static function mean(values:Array<Float>):Float {
		var sum = 0.;
		for (value in values)
			sum += value;
		return sum / values.length;
	}

	static function most(values:Array<Float>):Float {
		var top = 0.;
		for (value in values)
			if (value > top)
				top = value;
		return top;
	}

	static function least(values:Array<Float>):Float {
		var bottom = Math.POSITIVE_INFINITY;
		for (value in values)
			if (value < bottom)
				bottom = value;
		return bottom;
	}

	static function round(value:Float):Float
		return Math.round(value * 1000) / 1000;
}
