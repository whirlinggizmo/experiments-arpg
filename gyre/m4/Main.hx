import helix.gyre.Application;

/** The suite's fourth milestone in Gyre (docs/SPEC.md, M4): it looks like a dungeon. M2's fight with 50 of M3's zombies, in a hall lit by
	torches, candles and spells. What both engines share is assets/m2.json, assets/m4.json and assets/graphics.json.

	The controls are M2's: W, A, S and D move the hero, it faces the cursor, a mouse button or Space attacks, and Shift held it stands.

	Options (`--name=value` natively, `?name=value` in a page): M2's; `bloodied`, 1 to 7, has every zombie so bloody from the start; `quality`, a level of assets/graphics.json; and each setting of a level by its
	name (`Quality`). */
class Main {
	static function main():Void {
		var application = new Application({
			title: "Gyre: ARPG M4",
			designWidth: 1280,
			designHeight: 720,
			maxPixelRatio: 2
		});
		// A file that fails is listed over the cover.
		application.failedLoadsDisplayed = true;
		application.defaultFontHandle = application.resources.loadFontData("assets/JetBrainsMono.ttf", 20);
		application.run(new Levels(text -> new KeepScene(application.config, new Quality(text, application.config), "M4")));
	}
}
