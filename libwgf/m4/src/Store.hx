/** Where the graphics settings are kept: the file they are read from, and what is saved for this machine. Read at once, as smoothed edges are chosen before the window opens. **/
class Store {
	static inline final NAME = "graphics.json";
	static inline final SAVED = "graphics-saved.json";

	/** Returns the settings file's text, or null when it can't be read. **/
	public static function file():Null<String> {
		#if js
		return js.Syntax.code("(() => { try { const r = new XMLHttpRequest(); r.open('GET', 'assets/' + {0} + '?' + Date.now(), false); r.send();
			return r.status === 200 ? r.responseText : null; } catch { return null; } })()", NAME);
		#else
		return text(folder() + "/assets/" + NAME);
		#end
	}

	/** Returns what is saved on this machine, or null. **/
	public static function saved():Null<String> {
		#if js
		return js.Syntax.code("(() => { try { return localStorage.getItem({0}); } catch { return null; } })()", "arpg.m4." + SAVED);
		#else
		return text(folder() + "/" + SAVED);
		#end
	}

	/** Saves a text on this machine, in place of the one before. **/
	public static function save(content:String) {
		#if js
		js.Syntax.code("(() => { try { localStorage.setItem({0}, {1}); } catch {} })()", "arpg.m4." + SAVED, content);
		#else
		sys.io.File.saveContent(folder() + "/" + SAVED, content);
		#end
	}

	/** Returns what the recommended level depends on: the GPU and the screen's size on the web. **/
	public static function machine():String {
		#if js
		return Measurement.gpu() + " " + js.Syntax.code("[screen.width, screen.height, devicePixelRatio].join(' ')");
		#else
		return Sys.systemName();
		#end
	}

	#if js
	/** Loads the page again with other options, null taking one away. **/
	public static function restart(options:Map<String, Null<String>>) {
		final query:Dynamic = js.Syntax.code("new URLSearchParams(location.search)");
		for (name => value in options)
			if (value == null)
				query.delete(name);
			else
				query.set(name, value);
		js.Syntax.code("location.replace(location.pathname + '?' + {0})", query);
	}
	#else
	/** Runs the application again to try a level, and returns once it has quit. **/
	public static function run(options:Array<String>)
		Sys.command(Sys.programPath(), options);

	static function folder():String
		return haxe.io.Path.directory(Sys.programPath());

	static function text(path:String):Null<String>
		return sys.FileSystem.exists(path) ? sys.io.File.getContent(path) : null;
	#end
}
