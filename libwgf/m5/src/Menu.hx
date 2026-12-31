import wgf.*;

/** The pause menu: the game's level of graphics, each setting under Advanced, and the way back to the fight. It is drawn over the hall, which shows each change at once. **/
class Menu {
	// The settings' names for the player, a row each. Those of the other players come with them, in M7.
	static final ROWS = [
		{name: "scale", says: "Resolution"},
		{name: "msaa", says: "Smooth edges"},
		{name: "lights.self", says: "Hero's light"},
		{name: "lights.others", says: "Hall's lights"},
		{name: "casting", says: "Shadow lights"},
		{name: "max_shadows", says: "Shadows on a thing"},
		{name: "hall_lights", says: "Lights on the hall"},
		{name: "hall_bake", says: "Baked lights"},
		{name: "item_lights", says: "Lights on items"},
		{name: "shadows.self", says: "Hero's shadow"},
		{name: "shadows.others", says: "Monsters' shadows"},
		{name: "shadowmap", says: "Shadow detail"},
		{name: "shadowfilter", says: "Shadow edges"},
		{name: "highlights", says: "Highlights"},
		{name: "detail", says: "Models' detail"},
		{name: "decals", says: "Blood and soot"},
		{name: "bloom", says: "Glow"}
	];

	public var open(default, null) = false;

	// The press that opened it is still down in its first frame, and doesn't close it.
	var opening = false;
	var advanced = false;
	var finding = false;
	final apply:() -> Void;

	/** `apply` draws the game by the settings as they are now. **/
	public function new(apply:() -> Void)
		this.apply = apply;

	/** Opens it, which stops the game, or closes it. **/
	public function toggle() {
		open = !open;
		opening = open;
		Loop.setSuspended(open);
	}

	/** Shows it and does what is asked in it. **/
	public function draw() {
		if (!open || !Ui.begin())
			return;
		style();
		Ui.beginModal("pause");
		Ui.setAlign(UiAlign.CENTER, UiAlign.START);
		Ui.label("Paused", Hud.text(30));
		Ui.label("Graphics", 0);
		final at = Quality.LEVELS.indexOf(Quality.level), to = Ui.choice("level", [for (name in Quality.LEVELS) title(name)].join("\n"), at);
		if (to != at) {
			finding = !Quality.choose(Quality.LEVELS[to]);
			if (!finding)
				apply();
		}
		if (Ui.button("advanced", advanced ? "Hide advanced" : "Advanced"))
			advanced = !advanced;
		if (advanced)
			settings();
		// A line in any case, so that nothing moves from under the mouse.
		Ui.label(finding ? "The next start finds the best level, by playing each briefly." : "Changes show at once and are kept.",
			0);
		Ui.separator();
		Ui.beginBox("ways", UiDirection.ROW);
		Ui.setGap(12);
		final resumes = Ui.button("resume", "Resume");
		#if js
		if (finding && Ui.button("restart", "Start again now"))
			Store.restart(["quality" => null]);
		#end
		if (App.canQuit() && Ui.button("quit", "Quit"))
			App.quit();
		Ui.endBox();
		if (resumes || Ui.isModalCancelled() && !opening)
			toggle();
		else
			opening = false;
		Ui.endModal();
		Ui.end();
	}

	// Each setting's name and what it can be, two to a row.
	function settings() {
		Ui.beginGrid("settings", 4);
		Ui.setAlign(UiAlign.START, UiAlign.CENTER);
		for (row in ROWS) {
			final offers = Quality.offers(row.name), is:Dynamic = Lambda.has(["scale", "msaa", "casting", "max_shadows", "hall_lights", "item_lights", "shadowmap"],
				row.name) ? (Quality.number(row.name) : Dynamic) : Quality.text(row.name);
			final at = offers.indexOf(is);
			Ui.label(row.says, 0);
			final to = Ui.dropdown(row.name, [for (one in offers) word(row.name, one)].join("\n"), at);
			if (to != at) {
				Quality.change(row.name, offers[to]);
				finding = false;
				apply();
			}
		}
		Ui.endGrid();
	}

	static function word(name:String, value:Dynamic):String
		return switch name {
			case "scale": '${Math.round(value * 100)}%';
			case "msaa": value == 0 ? "Off" : '${value}x';
			case "casting" | "max_shadows" | "hall_lights" | "item_lights" | "shadowmap": '$value';
			default: title(value);
		};

	static function title(word:String):String
		return word.charAt(0).toUpperCase() + word.substr(1);

	// The hall's colors, and text that can be read in any window.
	static function style() {
		final size = Hud.text(16), small = size > 20;
		Ui.setStyleValue(UiValue.TEXT_SIZE, size);
		// All of it has to fit in the smallest window.
		Ui.setStyleValue(UiValue.GAP, small ? 5 : 12);
		Ui.setStyleValue(UiValue.PADDING, small ? 10 : 24);
		Ui.setStyleValue(UiValue.BUTTON_PADDING, small ? 7 : 12);
		Ui.setStyleColor(UiColor.TEXT, Color.make(232, 220, 200, 255));
		Ui.setStyleColor(UiColor.PANEL, Color.make(22, 17, 15, 240));
		Ui.setStyleColor(UiColor.BUTTON, Color.make(52, 42, 34, 255));
		Ui.setStyleColor(UiColor.BUTTON_HOVERED, Color.make(82, 66, 50, 255));
		Ui.setStyleColor(UiColor.BUTTON_PRESSED, Color.make(150, 104, 56, 255));
		Ui.setStyleColor(UiColor.BUTTON_TEXT, Color.make(240, 226, 204, 255));
		Ui.setStyleColor(UiColor.FOCUS, Color.make(255, 208, 154, 255));
		Ui.setStyleColor(UiColor.BAR_FILL, Color.make(150, 104, 56, 255));
		Ui.setStyleColor(UiColor.POPUP, Color.make(34, 27, 23, 255));
		Ui.setStyleColor(UiColor.SEPARATOR, Color.make(96, 76, 54, 255));
		// The hall is seen behind it, as a change shows there.
		Ui.setStyleColor(UiColor.DIM, Color.make(0, 0, 0, 60));
	}
}
