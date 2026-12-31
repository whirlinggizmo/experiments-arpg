import wgf.*;

/** What is saved for a machine: the level chosen, the level found best for it, on what, and the last mix. **/
private typedef Saved = {
	?level:String,
	?recommended:{level:String, machine:String, tried:Dynamic},
	?custom:Dynamic
}

/**
	How much the hall's picture costs. The levels are those of assets/graphics.json, read as the game starts, so an edit shows at the next start
	without a build.

	- `quality=<level>` picks one of the file's; without it, the one last chosen in the game, or the file's `default`. A timed run doesn't go by a choice.
	- `quality=recommended` (or `auto`) is the level found best for this machine, which is saved. The first time, or on another GPU or screen, the
	  file's `try` levels play the timed run's fight in turn until one holds `fps`, with a part of the frame to `spare`; the last one is taken as it is.
	  `again=1` tries them anew.
	- An option by a setting's name (`scale=0.75`, `shadows.others=blob`) replaces that setting. The mix is custom, and saved: `quality=custom` is the last one made.
	- A timed run doesn't save a mix.

	The settings, some with an entry each for `self` (this player), `players` (the other ones, whom M7 brings: no effect before) and `others`:

	| `scale`        | the 3D scene's size, as a part of the screen's: 0.25 to 2, above 1 drawn larger and scaled down |
	| `msaa`         | the samples a pixel for the 3D scene's smoothed edges: 0 or 4 |
	| `lights`       | a hero's own light: none, plain, or shadows (it casts them). For `others`, the hall's: plain, shadows (the three torches m4.json names cast), or nearest (those that light the monsters around the hero most do, up to `casting`) |
	| `casting`      | the lights that cast shadows at once, the hero's among them, where `lights.others` is nearest: 1 to 16 |
	| `max_shadows`  | how many lights can shadow each thing: 0 to 8, the strongest there of those that cast |
	| `hall_lights`  | how many lights light each piece of the hall, its floor, walls and props: 1 to 8, the strongest there |
	| `hall_bake`    | whether the hall's lights that stay in their place are baked, so that all of them cost what one does: off or on. A baked light has no highlight, doesn't flicker on what it lights, and doesn't shadow a character; the spells and the hero's light stay live. No effect where a torch casts (`lights.others` isn't plain) |
	| `item_lights`  | how many lights light each thing that lies on the floor: 1 to 8, the strongest there. No effect before M5 |
	| `highlights`   | the lights whose highlight shows: none, few (the hero's and the spells'), torches (the torches' too) or all |
	| `shadows`      | what a hero, or for `others` a monster, casts where a light casts shadows: none, blob (an ellipse) or cast (its shape) |
	| `shadowmap`    | the side of the casting lights' shared shadow map: 256 to 4096, a power of two |
	| `shadowfilter` | the edge of the shadows of the hero's light: hard, soft or softer. A torch's is by 4 samples at each, spread wider at softer |
	| `detail`       | the monsters' models: low, or high, which are for a close camera |
	| `decals`       | the blood and the soot on the floor: none, simple (a stain, neither wet nor bumpy) or full (lit as the floor is, and wet) |
	| `bloom`        | the glow around what is brighter than white: off or on. How it looks is m4.json's, the same at every level |

	Where a light's highlight doesn't show, metal has no light to show, so the props' metal is drawn at DULL of its metalness.
**/
class Quality {
	/** The part of the props' metalness that is drawn where not every light has its highlight. **/
	public static inline final DULL = 0.35;

	// The frames before a tried level is timed, and those timed: the pack is around the hero by then.
	static inline final WARM_UP = 180;
	static inline final TIMED = 180;

	static final SHADOWS = ["none", "blob", "cast"];
	static final SWITCH = ["off", "on"];
	static final CHOICES:Map<String, Array<String>> = [
		"lights.self" => ["none", "plain", "shadows"],
		"lights.players" => ["none", "plain", "shadows"],
		"lights.others" => ["plain", "shadows", "nearest"],
		"shadowfilter" => ["hard", "soft", "softer"],
		"shadows.self" => SHADOWS,
		"shadows.players" => SHADOWS,
		"shadows.others" => SHADOWS,
		"highlights" => ["none", "few", "torches", "all"],
		"detail" => ["low", "high"],
		"bloom" => SWITCH,
		"hall_bake" => SWITCH,
		"decals" => ["none", "simple", "full"]
	];
	static final RANGES:Map<String, Array<Float>> = ["scale" => [0.25, 2], "msaa" => [0, 4], "casting" => [1, 16], "max_shadows" => [0, 8], "hall_lights" => [1, 8], "item_lights" => [1, 8], "shadowmap" => [256, 4096]];

	// The settings in use, each by its name with its entry's: shadows.others.
	static var now:Map<String, Dynamic>;

	/** The level's name: one of the file's, recommended, or custom. **/
	public static var level(default, null):String;

	/** The level being tried for this machine, or null. **/
	public static var trying(default, null):Null<String> = null;

	/** The props' metalness, as a part of their files'. **/
	public static var metal(get, never):Float;

	/** The levels a player can choose. **/
	public static final LEVELS = ["recommended", "low", "medium", "high", "ultra", "custom"];

	// Those that are as they were when the game started until it starts again: the files loaded.
	static final STARTS = ["detail"];
	static final STEPS:Map<String, Array<Float>> = [
		"scale" => [0.5, 0.75, 1, 1.25, 1.5, 2],
		"msaa" => [0, 4],
		"casting" => [1, 2, 4, 8, 16],
		"max_shadows" => [0, 2, 4, 6, 8],
		"hall_lights" => [1, 2, 3, 4, 6, 8],
		"item_lights" => [1, 2, 3, 4, 6, 8],
		"shadowmap" => [512, 1024, 2048, 4096]
	];
	static var opened:Map<String, Dynamic>;
	static var file:Dynamic;
	static var saved:Saved;
	static var frames = 0;
	static var before = 0.0;
	static var spent = 0.0;

	static function get_metal():Float
		return text("highlights") == "all" ? 1 : DULL;

	/** Returns a setting that is a word, by its name: `shadows.others`. **/
	public static function text(name:String):String
		return now[name];

	/** Returns a setting that is a number, by its name. **/
	public static function number(name:String):Float
		return now[name];

	/** Gives a character's model, a file's root, what the settings have for `who`: self, players or others. **/
	public static function dress(model:Model, who:String) {
		final shadow = text('shadows.$who');
		model.setMaxShadows(Std.int(number("max_shadows")));
		model.setShadowCasting(shadow != "none");
		model.setShadowShape(shadow == "blob" ? ShadowShape.BLOB : ShadowShape.MESH);
	}

	/** Returns what a setting can be, the number it is now among them. **/
	public static function offers(name:String):Array<Dynamic> {
		if (CHOICES.exists(name))
			return cast CHOICES[name];
		final steps = STEPS[name].copy();
		if (!steps.contains(number(name))) {
			steps.push(number(name));
			steps.sort(Reflect.compare);
		}
		return cast steps;
	}

	/** Sets a setting, which makes the mix custom, and saves it. **/
	public static function change(name:String, value:Dynamic) {
		now[name] = value;
		saved.custom = tree(now);
		keep("custom");
	}

	/** Goes to a level and saves the choice. Returns false for the recommended one where it hasn't been found on this machine yet, which a start does. **/
	public static function choose(name:String):Bool {
		if (name == "recommended" && !isFound()) {
			saved.level = name;
			Store.save(haxe.Json.stringify(saved));
			return false;
		}
		if (name == "custom")
			saved.custom ??= tree(now);
		now = checked(name == "custom" ? saved.custom : Reflect.field(file.levels, name == "recommended" ? saved.recommended.level : name));
		keep(name);
		return true;
	}

	/** Returns whether a setting waits for the next start. **/
	public static function isWaiting():Bool
		return Lambda.exists(STARTS, name -> now[name] != opened[name]);

	/** Returns a word setting as it was when the game started, which is what was loaded for. **/
	public static function starts(name:String):String
		return opened[name];

	static function keep(name:String) {
		level = name;
		saved.level = name;
		Store.save(haxe.Json.stringify(saved));
	}

	/** Reads the file, what is saved and the options, before the window opens. Returns false when the page loads again instead, to try the levels. **/
	public static function load():Bool {
		file = parse(Store.file());
		if (file == null || file.levels == null) {
			warn("graphics.json can't be read: the one built in is used");
			file = haxe.Json.parse(haxe.Resource.getString("graphics"));
		}
		saved = parse(Store.saved()) ?? {};
		level = App.hasOption("quality") ? App.getOption("quality") : (App.getOptionInt("measure", 0) == 1 ? null : saved.level) ?? Reflect.field(file, "default");
		if (level == "auto")
			level = "recommended";
		var from:Dynamic = null;
		if (App.hasOption("trying")) {
			trying = App.getOption("trying");
			from = Reflect.field(file.levels, trying);
		} else if (level == "recommended") {
			if (!isFound() || App.getOptionInt("again", 0) == 1) {
				#if js
				Store.restart(["trying" => tries()[0], "again" => null]);
				return false;
				#else
				for (name in tries()) {
					Store.run(['--trying=$name']);
					saved = parse(Store.saved()) ?? {};
					if (saved.recommended != null && saved.recommended.level == name)
						break;
				}
				#end
			}
			if (isFound())
				from = Reflect.field(file.levels, saved.recommended.level);
		} else
			from = level == "custom" ? saved.custom : Reflect.field(file.levels, level);
		if (from == null) {
			warn('there are no settings for quality=$level: the file\'s default is used');
			level = Reflect.field(file, "default");
			from = Reflect.field(file.levels, level);
		}
		now = checked(from);
		if (trying == null)
			mix();
		opened = now.copy();
		return true;
	}

	/** Times a frame of the level being tried. After the last one, saves it if it holds, or goes on to the next. Returns whether the application quits. **/
	public static function timed():Bool {
		final at = haxe.Timer.stamp();
		if (++frames > WARM_UP)
			spent += at - before;
		before = at;
		if (frames < WARM_UP + TIMED)
			return false;
		final ms = spent / TIMED * 1000, names = tries(), index = names.indexOf(trying);
		final goal:Float = 1000 / file.recommended.fps * (1 - file.recommended.spare), next = names[index + 1];
		final tried:Dynamic = index > 0 && saved.recommended != null ? saved.recommended.tried : {};
		Reflect.setField(tried, trying, Math.round(ms * 100) / 100);
		// Until one holds, what is saved names no level.
		final holds = ms <= goal || next == null;
		saved.recommended = {level: holds ? trying : "", machine: Store.machine(), tried: tried};
		Store.save(haxe.Json.stringify(saved));
		Log.message(LogLevel.INFO, 'graphics: $trying is ${Math.round(ms * 100) / 100} ms a frame, for ${Math.round(goal * 100) / 100}');
		#if js
		Store.restart(["trying" => holds ? null : next]);
		frames = -1 << 30;
		return false;
		#else
		return true;
		#end
	}

	/** Returns the settings, as a timed run's line names them. **/
	public static function named():Dynamic {
		final line:Dynamic = {quality: level};
		if (level == "recommended")
			line.recommended = saved.recommended.level;
		final all = tree(now);
		for (name in Reflect.fields(all))
			Reflect.setField(line, name, Reflect.field(all, name));
		// The bake applies only where no torch casts (docs/SPEC.md, "Baked lights").
		if (text("lights.others") != "plain")
			line.hall_bake = "off";
		return line;
	}

	/** Returns the hero's light's shadow filter, as libwgf names it. **/
	public static function filter():LightShadowFilter
		return switch text("shadowfilter") {
			case "hard": LightShadowFilter.HARD;
			case "softer": LightShadowFilter.SOFTER;
			default: LightShadowFilter.SOFT;
		};

	static function tries():Array<String>
		return Reflect.field(file.recommended, "try");

	static function isFound():Bool
		return saved.recommended != null && saved.recommended.machine == Store.machine() && Reflect.hasField(file.levels, saved.recommended.level);

	// Replaces the settings that have an option of their own, and saves the mix.
	static function mix() {
		var mixed = false;
		final next = now.copy();
		for (name in now.keys())
			if (App.hasOption(name)) {
				mixed = true;
				next[name] = RANGES.exists(name) ? (App.getOptionFloat(name, Math.NaN) : Dynamic) : App.getOption(name);
			}
		if (!mixed)
			return;
		now = checked(tree(next));
		level = "custom";
		if (App.getOptionInt("measure", 0) == 1)
			return;
		saved.custom = tree(now);
		Store.save(haxe.Json.stringify(saved));
	}

	// Returns every setting, a missing or a wrong one replaced by the built-in file's ultra level's.
	static function checked(from:Dynamic):Map<String, Dynamic> {
		final built = flat(haxe.Json.parse(haxe.Resource.getString("graphics")).levels.ultra), given = flat(from);
		for (name => value in given)
			if (!built.exists(name))
				warn('there is no setting $name');
			else {
				final range = RANGES[name];
				if (range != null ? (value is Float || value is Int) && value >= range[0] && value <= range[1] : CHOICES[name].contains(value))
					built[name] = value;
				else
					warn('$name can\'t be $value; it is ${built[name]}');
			}
		for (name => value in built)
			if (!given.exists(name))
				warn('$name is missing; it is $value');
		return built;
	}

	// A level's settings by name, an entry of self, players and others as `shadows.self`.
	static function flat(from:Dynamic):Map<String, Dynamic> {
		final all:Map<String, Dynamic> = [];
		for (name in Reflect.fields(from)) {
			final value:Dynamic = Reflect.field(from, name);
			if (Reflect.isObject(value) && !(value is String))
				for (who in Reflect.fields(value))
					all['$name.$who'] = Reflect.field(value, who);
			else
				all[name] = value;
		}
		return all;
	}

	// The settings as the file has them.
	static function tree(all:Map<String, Dynamic>):Dynamic {
		final from:Dynamic = {}, names = [for (name in all.keys()) name];
		names.sort(Reflect.compare);
		for (name in names) {
			final parts = name.split(".");
			if (parts.length == 1)
				Reflect.setField(from, name, all[name]);
			else {
				if (!Reflect.hasField(from, parts[0]))
					Reflect.setField(from, parts[0], {});
				Reflect.setField(Reflect.field(from, parts[0]), parts[1], all[name]);
			}
		}
		return from;
	}

	static function warn(text:String)
		Log.message(LogLevel.WARN, 'graphics: $text');

	static function parse(text:Null<String>):Dynamic {
		if (text == null)
			return null;
		try
			return haxe.Json.parse(text)
		catch (e)
			warn(e.message);
		return null;
	}
}
