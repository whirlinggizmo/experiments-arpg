import helix.gyre.ResourceHandle;
import helix.gyre.Scene;
import helix.gyre.TextData;

/** The first scene: the cover, as the graphics levels are read and then as the hall loads what its level draws. */
class Levels extends Scene {
	final createFight:String->Scene;
	var file:ResourceHandle<TextData>;
	var cover:Cover;
	var asked = false;
	// The most loads there were at once, the frames without any since the hall was asked for, and how much is shown as loaded.
	var most = 0;
	var idle = 0;
	var share = 0.;

	/** Creates the scene.

		@param createFight  Creates the milestone's scene, from the text of assets/graphics.json. */
	public function new(createFight:String->Scene) {
		super();
		this.createFight = createFight;
		background = Data.color(Keep.shared.background);
	}

	override public function enter():Void {
		cover = new Cover(this);
		file = application.resources.loadTextData("assets/graphics.json");
	}

	override public function update(delta:Float):Void {
		if (!asked) {
			if (file.ready) {
				asked = true;
				application.changeScene(createFight(file.resource.text));
			} else if (file.failed)
				cover.fail("assets/graphics.json couldn't be loaded.");
			return;
		}
		var pending = application.resources.pendingCount;
		if (pending > most)
			most = pending;
		if (most > 0)
			share = Math.max(share, 1 - pending / most);
		cover.load(share);
		// The hall is entered in the frame its last file is there, so this scene is still here only when one failed.
		if (pending > 0)
			idle = 0;
		else if (++idle > 2)
			cover.fail("The keep couldn't be loaded. What failed is at the top left.");
	}
}
