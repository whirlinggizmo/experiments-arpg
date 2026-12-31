import helix.gyre.Application;
import helix.gyre.Scene;

/** The graphics level the player chose, kept for the next start with the last mix, and the one found best for the machine by trying each. */
class Choices {
	static inline final LEVEL = "graphics-level";
	static inline final MIX = "graphics-custom";
	static inline final BEST = "graphics-recommended";
	// The screen the best was found on. On another it is found anew.
	static inline final SCREEN = "graphics-recommended-screen";

	final application:Application;
	var file = "";

	/** Creates it, before the application runs, so that what is saved is read by then.

		@param application  The application. */
	public function new(application:Application) {
		this.application = application;
		application.saves;
	}

	/** Returns the scene to start with: the fight at the level chosen, or the first try.

		@param text  assets/graphics.json.
		@return  The scene. */
	public function start(text:String):Scene {
		file = text;
		var config = application.config, saves = application.saves;
		// A timed run doesn't go by a choice.
		var name = config.getString("quality", config.getInt("measure", 0) == 1 ? "" : saves.getString(LEVEL, ""));
		if (name == "auto")
			name = "recommended";
		if (name == "recommended" && (best() == null || config.getInt("again", 0) == 1))
			return attempt(0);
		return fight(name);
	}

	/** Chooses a level, and keeps it for the next start.

		@param quality  The settings, set to it.
		@param name  The level: one of the file's, `recommended` or `custom`.
		@return  False for the recommended one where it isn't found yet, which the next start does. */
	public function choose(quality:Quality, name:String):Bool {
		application.saves.setString(LEVEL, name);
		if (name == "custom")
			quality.mix(mixed());
		else if (name != "recommended")
			quality.read(name);
		else if (best() != null)
			quality.read(best(), name);
		else
			return false;
		return true;
	}

	/** Changes a setting, which makes the level `custom`, and keeps the mix for the next start.

		@param quality  The settings.
		@param setting  The setting's name.
		@param value  Its value. */
	public function change(quality:Quality, setting:String, value:Dynamic):Void {
		var one:haxe.DynamicAccess<Dynamic> = {};
		one.set(setting, value);
		quality.mix(one);
		application.saves.setString(LEVEL, "custom");
		application.saves.setString(MIX, haxe.Json.stringify(quality.settings));
	}

	function mixed():haxe.DynamicAccess<Dynamic>
		return haxe.Json.parse(application.saves.getString(MIX, "{}"));

	function best():Null<String> {
		var saves = application.saves, found = saves.getString(BEST, "");
		return found != "" && saves.getString(SCREEN, "") == screen() ? found : null;
	}

	function screen():String
		return application.window.viewportWidth + "x" + application.window.viewportHeight;

	function fight(name:String):Scene {
		var named = name == "" || name == "custom" || name == "recommended";
		var quality = new Quality(file, application.config, name == "recommended" ? best() : name == "custom" ? "ultra" : named ? null : name);
		if (name == "custom")
			quality.mix(mixed());
		else if (name == "recommended")
			quality.read(best(), name);
		return new LootScene(application.config, quality, this);
	}

	// The fight at the levels to try, one after another, until one holds the file's frames a second with its part to spare.
	function attempt(index:Int):Scene {
		var plan:{fps:Float, spare:Float} = haxe.Json.parse(file).recommended;
		var names:Array<String> = Reflect.field(plan, "try"), name = names[index];
		return new LootScene(application.config, new Quality(file, application.config, name), this, milliseconds -> {
			if (milliseconds > 1000 / plan.fps * (1 - plan.spare) && index + 1 < names.length) {
				application.changeScene(attempt(index + 1));
				return;
			}
			application.saves.setString(BEST, name);
			application.saves.setString(SCREEN, screen());
			application.changeScene(fight("recommended"));
		});
	}
}
