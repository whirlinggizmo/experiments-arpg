import helix.gyre.Application;
import helix.gyre.UiButton;
import helix.gyre.UiLabel;
import helix.gyre.UiNode;
import helix.gyre.UiPanel;

/** The pause menu: the level of the graphics, each setting under Advanced, and the way back to the fight. The hall is seen behind it, which
	shows a change at once where it can. */
class Menu {
	static inline final WIDTH = 700.;
	static inline final EDGE = 20.;
	static inline final ROW = 30.;
	static inline final GAP = 6.;
	static final LEVELS = ["recommended", "low", "medium", "high", "ultra", "custom"];
	static final SHADOWS:Array<Dynamic> = ["none", "blob", "cast"];
	static final SWITCH:Array<Dynamic> = ["off", "on"];
	// The settings with a part here: Gyre's lights aren't limited for each model, and M7's players aren't there yet. `waits` is for one that
	// the hall is built by, which the next start shows.
	static final ROWS:Array<Row> = [
		{name: "scale", says: "Resolution", offers: [.5, .75, 1, 1.25, 1.5, 2]},
		{name: "msaa", says: "Smooth edges", offers: [0, 4]},
		{name: "lights.self", says: "Hero's light", offers: ["none", "plain", "shadows"], waits: true},
		{name: "lights.others", says: "Hall's lights", offers: ["plain", "shadows", "nearest"], waits: true},
		{name: "casting", says: "Shadow lights", offers: [1, 2, 4, 8, 16], waits: true},
		{name: "hall_lights", says: "Lights on a spot", offers: [1, 2, 3, 4, 6, 8]},
		{name: "hall_bake", says: "Baked lights", offers: SWITCH, waits: true},
		{name: "highlights", says: "Highlights", offers: ["none", "few", "torches", "all"], waits: true},
		{name: "shadows.self", says: "Hero's shadow", offers: SHADOWS},
		{name: "shadows.others", says: "Monsters' shadows", offers: SHADOWS},
		{name: "shadowmap", says: "Shadow detail", offers: [512, 1024, 2048, 4096]},
		{name: "shadowfilter", says: "Shadow edges", offers: ["hard", "soft", "softer"]},
		{name: "detail", says: "Models' detail", offers: ["low", "high"], waits: true},
		{name: "decals", says: "Blood and soot", offers: ["none", "simple", "full"]},
		{name: "bloom", says: "Glow", offers: SWITCH}
	];

	/** Gets a value indicating whether it is open. */
	public var isOpen(get, never):Bool;

	/** Gets a value indicating whether Resume was pressed since it opened. */
	public var isDone(default, null) = false;

	final application:Application;
	final quality:Quality;
	final choices:Choices;
	final redraw:Void->Void;
	final edge:UiPanel;
	final inner:UiPanel;
	final levels:Array<{name:String, button:UiButton}> = [];
	final advanced:UiNode;
	final settings:Array<{row:Row, label:UiLabel}> = [];
	final below:UiNode;
	final says:UiLabel;
	final texts:Array<{label:UiLabel, size:Float}> = [];
	// The settings that wait for a start, as they were at this one.
	final started = new haxe.DynamicAccess<Dynamic>();
	var finding = false;

	/** Creates it, closed.

		@param application  The application.
		@param ui  The scene's UI.
		@param quality  The settings the hall is drawn with.
		@param choices  What keeps them.
		@param redraw  Draws the hall by the settings as they are now. */
	public function new(application:Application, ui:UiNode, quality:Quality, choices:Choices, redraw:Void->Void) {
		this.application = application;
		this.quality = quality;
		this.choices = choices;
		this.redraw = redraw;
		for (row in ROWS)
			if (row.waits == true)
				started.set(row.name, quality.settings.get(row.name));
		edge = ui.add(new UiPanel());
		edge.anchor = Center;
		edge.color = 0xff6e583e;
		edge.zIndex = 10;
		edge.visible = false;
		inner = edge.add(new UiPanel());
		inner.color = 0xf016110f;
		var title = write(inner, "Paused", 30, 0xffffd09a);
		title.anchor = Top;
		title.y = 14;
		var wide = (WIDTH - 2 * EDGE - 5 * GAP) / 6;
		for (i in 0...LEVELS.length) {
			var name = LEVELS[i], button = press(inner, capital(name), EDGE + i * (wide + GAP), 62, wide, () -> choose(name));
			levels.push({name: name, button: button.button});
		}
		press(inner, "Advanced", EDGE, 62 + ROW + GAP, WIDTH - 2 * EDGE, () -> {
			advanced.visible = !advanced.visible;
			arrange();
		});
		advanced = inner.add(new UiNode());
		advanced.setRectangle(EDGE, 62 + 2 * (ROW + GAP), WIDTH - 2 * EDGE, 0);
		advanced.visible = false;
		var half = (WIDTH - 2 * EDGE - 2 * GAP) / 2;
		for (i in 0...ROWS.length) {
			var row = ROWS[i], x = i % 2 * (half + 2 * GAP), y = (i >> 1) * (ROW + GAP), name = write(advanced, row.says, 16, 0xffe8dcc8);
			name.x = x;
			name.y = y + 6;
			settings.push({row: row, label: press(advanced, "", x + half * .58, y, half * .42, () -> next(row)).label});
		}
		advanced.height = ((ROWS.length + 1) >> 1) * (ROW + GAP);
		below = inner.add(new UiNode());
		below.setRectangle(EDGE, 0, WIDTH - 2 * EDGE, 2 * ROW + 3 * GAP);
		says = write(below, "", 16, 0xffcdc4b8);
		says.anchor = Top;
		says.y = 4;
		var ways = #if js 1 #else 2 #end, each = (WIDTH - 2 * EDGE - (ways - 1) * GAP) / ways;
		press(below, "Resume", 0, ROW + GAP, each, () -> isDone = true);
		#if !js
		press(below, "Quit", each + GAP, ROW + GAP, each, () -> application.quit());
		#end
		arrange();
	}

	function get_isOpen():Bool
		return edge.visible;

	/** Opens or closes it. */
	public function toggle():Void {
		edge.visible = !edge.visible;
		isDone = false;
	}

	/** Shows the settings as they are, each frame while it is open. */
	public function update():Void {
		for (one in texts)
			one.label.size = Hud.textSize(one.size, application.window);
		for (one in levels)
			cast(one.button.children[0], UiPanel).color = one.name == quality.level ? 0xff966838 : 0xff342a22;
		for (one in settings)
			one.label.text = word(one.row.name, quality.settings.get(one.row.name));
		var waits = false;
		for (name => value in started)
			waits = waits || quality.settings.get(name) != value;
		says.text = finding ? "The next start finds the best level, by playing each briefly." : waits ? "Some of the changes wait for the next start." : "Changes show at once and are kept.";
	}

	function choose(name:String):Void {
		finding = !choices.choose(quality, name);
		if (!finding)
			redraw();
	}

	// Sets a setting to what it can be next.
	function next(row:Row):Void {
		var now = quality.settings.get(row.name), at = row.offers.indexOf(now);
		choices.change(quality, row.name, row.offers[(at + 1) % row.offers.length]);
		finding = false;
		redraw();
	}

	// Sizes it by what is shown of it.
	function arrange():Void {
		below.y = advanced.y + (advanced.visible ? advanced.height : 0) + GAP;
		edge.setRectangle(0, 0, WIDTH, below.y + below.height + EDGE - GAP);
		inner.setRectangle(2, 2, WIDTH - 4, edge.height - 4);
	}

	// A button with a face of the hall's colors and its text at a size that can be read.
	function press(into:UiNode, text:String, x:Float, y:Float, width:Float, done:Void->Void):{button:UiButton, label:UiLabel} {
		var button = into.add(new UiButton(""));
		button.setRectangle(x, y, width, ROW);
		button.onPress = done;
		var face = button.add(new UiPanel());
		face.color = 0xff342a22;
		face.setRectangle(1, 1, width - 2, ROW - 2);
		var label = write(face, text, 16, 0xfff0e2cc);
		label.anchor = Center;
		return {button: button, label: label};
	}

	function write(into:UiNode, text:String, size:Float, color:Int):UiLabel {
		var label = into.add(new UiLabel(text));
		label.color = color;
		label.size = size;
		texts.push({label: label, size: size});
		return label;
	}

	static function word(name:String, value:Dynamic):String
		return switch name {
			case "scale": '${Math.round(value * 100)}%';
			case "msaa": value == 0 ? "Off" : '${value}x';
			case _: value is String ? capital(value) : '$value';
		}

	static function capital(word:String):String
		return word.charAt(0).toUpperCase() + word.substr(1);
}

/** A setting: its name in assets/graphics.json and for the player, what it can be, and whether it waits for a start. */
private typedef Row = {
	name:String,
	says:String,
	offers:Array<Dynamic>,
	?waits:Bool
}
