import helix.gyre.Application;

/** The suite's fifth milestone in Gyre (docs/SPEC.md, M5): loot and UI. M4's hall and fight, with items on the floor and their labels, the globes and
	the skill bar. What both engines share is M4's files and assets/items.json.

	The controls are M4's. 1, 2 and 3 use the skill bar's skills toward the mouse, and the right button the one used last. I or Tab opens the inventory, L hides the labels and shows them again, and a click on an item or its label sends the hero to it.

	Escape closes the inventory, or opens the pause menu, which has the graphics settings. What is chosen there is kept for the next start.

	Options (`--name=value` natively, `?name=value` in a page): M4's; `loot` lays that many items out around the hero; `carry` has the hero
	carry the items it names, by commas; `labels=0` starts with the
	labels hidden; `bag=1` starts with the inventory open, and makes a timed run the second one; `quality=recommended` is the best level
	for the machine, found by trying each the first time, and `again=1` finds it anew. */
class Main {
	static function main():Void {
		var application = new Application({
			title: "Gyre: ARPG M5",
			designWidth: 1280,
			designHeight: 720,
			maxPixelRatio: 2
		});
		// A file that fails is listed over the cover.
		application.failedLoadsDisplayed = true;
		application.defaultFontHandle = application.resources.loadFontData("assets/JetBrainsMono.ttf", 20);
		var choices = new Choices(application);
		application.run(new Levels(text -> choices.start(text)));
	}
}
