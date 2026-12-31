import helix.gyre.CastShadowType;
import helix.gyre.GraphicsSettings;
import helix.log.Log;
import helix.services.config.Config;

/** The settings the hall is drawn with: a level of assets/graphics.json, `quality=<level>` or the file's `default`, with an option of a
	setting's name in place of the level's (`scale=0.75`, `shadows.others=blob`), which makes it `custom`. docs/SPEC.md states what each
	is. The file's `recommended` level, found by a run on the machine, isn't built. */
class Quality {
	/** The part of the props' metalness drawn where not every light has its highlight, as metal without one is black. */
	static inline final DULL = .35;

	/** Gets the level's name, or `custom`. */
	public var level(default, null):String;

	/** Gets the names of the file's levels. */
	public final levels:haxe.DynamicAccess<haxe.DynamicAccess<Dynamic>>;

	/** Gets every setting by its name, an entry's after its setting's: `shadows.others`. */
	public final settings = new haxe.DynamicAccess<Dynamic>();

	/** Gets the most lights that light a pixel, `hall_lights`, or null for every light that reaches it: at the ultra level, unless the option is
		given, as the file's 8 there is libwgf's most. */
	public var lightLimit(get, never):Null<Int>;

	/** Gets a value indicating whether the hall's lights that stay in their place are baked: `hall_bake`, where `lights.others` is plain. */
	public var baked(get, never):Bool;

	/** Gets the props' metalness, as a part of their files'. */
	public var metal(get, never):Float;

	/** Reads the level.

		@param text  assets/graphics.json.
		@param config  The application's options.
		@param wanted  Optional. The level, in place of the option's or the file's `default`. */
	public function new(text:String, config:Config, ?wanted:String) {
		var file:haxe.DynamicAccess<Dynamic> = haxe.Json.parse(text);
		var usual:String = file.get("default");
		this.config = config;
		levels = file.get("levels");
		var name = wanted ?? config.getString("quality", usual);
		if (!levels.exists(name)) {
			Log.warn('there isn\'t a level named $name in graphics.json: $usual is used', "quality");
			name = usual;
		}
		read(name);
		var mixed = false;
		for (setting in settings.keys())
			if (config.hasOption(setting)) {
				var given = config.getString(setting, "");
				settings.set(setting, settings.get(setting) is String ? given : Std.parseFloat(given));
				mixed = true;
			}
		if (mixed)
			level = "custom";
	}

	final config:Config;
	// Whether the settings are the ultra level's, with an option's in place of some.
	var isUltra = false;

	function get_lightLimit():Null<Int>
		return isUltra && !config.hasOption("hall_lights") ? null : Std.int(number("hall_lights"));

	/** Sets every setting to a level's of the file.

		@param name  The level.
		@param shown  Optional. The name it is known by, `recommended`, in place of its own. */
	public function read(name:String, ?shown:String):Void {
		for (setting => value in levels.get(name))
			if (Reflect.isObject(value) && !(value is String))
				for (who in Reflect.fields(value))
					settings.set('$setting.$who', Reflect.field(value, who));
			else
				settings.set(setting, value);
		isUltra = name == "ultra";
		level = shown ?? name;
	}

	/** Sets some settings, which makes the level `custom`.

		@param some  Each by its name. One the levels don't have is left out. */
	public function mix(some:haxe.DynamicAccess<Dynamic>):Void {
		for (setting => value in some)
			if (settings.exists(setting))
				settings.set(setting, value);
		isUltra = isUltra && !some.exists("hall_lights");
		level = "custom";
	}

	/** Returns a setting that is a word.

		@param name  Its name.
		@return  The word. */
	public function word(name:String):String
		return settings.get(name);

	/** Returns a setting that is a number.

		@param name  Its name.
		@return  The number. */
	public function number(name:String):Float
		return settings.get(name);

	/** Returns the shadow a character casts.

		@param who  Whose: `self` or `others`.
		@return  The shadow. */
	public function shadowOf(who:String):CastShadowType
		return switch word('shadows.$who') {
			case "none": None;
			case "blob": Blob;
			default: Mesh;
		}

	/** Sets the application's graphics settings.

		@param graphics  The settings. */
	public function apply(graphics:GraphicsSettings):Void {
		graphics.resolutionScale = number("scale");
		graphics.msaaSampleCount = Std.int(Math.max(1, number("msaa")));
		graphics.shadowMapSize = Std.int(number("shadowmap"));
		graphics.shadowFilter = switch word("shadowfilter") {
			case "hard": Hard;
			case "softer": Softer;
			default: Soft;
		}
		graphics.maxLightsPerPixel = lightLimit;
		graphics.decalQuality = switch word("decals") {
			case "none": None;
			case "simple": Simple;
			default: Full;
		}
		graphics.bloomEnabled = word("bloom") == "on";
	}

	/** Returns the settings for the timed run's line, the level's name with them.

		@return  The settings. */
	public function describe():Dynamic {
		var all = settings.copy();
		all.set("quality", level);
		// 0 where every light that reaches a pixel lights it (docs/SPEC.md, "The still test").
		all.set("lights_a_piece", lightLimit == null ? 0 : lightLimit);
		all.set("hall_bake", baked ? "on" : "off");
		return all;
	}

	function get_baked():Bool
		return word("hall_bake") == "on" && word("lights.others") == "plain";

	function get_metal():Float
		return word("highlights") == "all" ? 1 : DULL;
}
