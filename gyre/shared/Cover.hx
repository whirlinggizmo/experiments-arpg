import helix.gyre.Rectangle2d;
import helix.gyre.Scene;
import helix.gyre.SceneLayer2d;
import helix.gyre.Text2d;

/** The cover over the hall while it loads (docs/SPEC.md, "Before the fight"): the title and a bar of how much has loaded, then what the player
	is asked for. The scene that loads the hall and the hall each have one, so it stays as the scenes change. */
class Cover {
	static inline final TITLE = "The Keep";
	static inline final WIDE = 360.;
	// The seconds the cover fades over. It is the look alone: nothing waits for it.
	static inline final FADE = .6;
	// Wider and higher than any window's view of the design.
	static inline final EVERYWHERE = 10000.;

	final layer = new SceneLayer2d();
	final shade = new Rectangle2d(EVERYWHERE, EVERYWHERE);
	final track = new Rectangle2d(WIDE, 6);
	final filled = new Rectangle2d(0, 6);
	final prompt:Array<Text2d>;
	final said:Array<Text2d>;
	var seconds = 0.;

	/** Creates the cover, closed.

		@param scene  The scene it covers, over its other layers. */
	public function new(scene:Scene) {
		scene.addSceneLayer(layer);
		shade.color = 0xff000000 | Data.color(Keep.shared.background);
		layer.root.add(shade);
		// Its middle is the window's, whatever the window's size.
		layer.camera.follow(shade, 0, 0);
		say(TITLE, -150, 64, 0xffffd09a);
		for (bar in [track, filled]) {
			bar.anchorX = 0;
			bar.transform.position.set(-WIDE / 2, 150);
			layer.root.add(bar);
		}
		track.color = 0xff302a28;
		filled.color = 0xffff9a45;
		prompt = say("Click to start", 150, 28, 0xffffffff);
		said = say("", 100, 20, 0xffff8080);
		for (text in prompt)
			text.visible = false;
	}

	/** Shows how much has loaded.

		@param share  The share, 0 to 1. */
	public function load(share:Float):Void
		filled.width = WIDE * share;

	/** Says what didn't load.

		@param what  The words. */
	public function fail(what:String):Void {
		track.visible = filled.visible = false;
		for (text in said)
			text.text = what;
	}

	/** Uncovers the hall and asks for a click.

		@param delta  The frame's seconds. */
	public function ask(delta:Float):Void {
		track.visible = filled.visible = false;
		seconds += delta;
		shade.opacity = Math.max(0, 1 - seconds / FADE);
		for (text in prompt) {
			text.visible = true;
			text.opacity = (1 - shade.opacity) * (.75 + .25 * Math.cos(seconds * 3));
		}
	}

	/** Removes what is left of it, as the fight starts. */
	public function remove():Void
		layer.root.visible = false;

	// A line of text in the middle, over a shadow of its own, as the hall is under it.
	function say(words:String, y:Float, size:Float, color:Int):Array<Text2d>
		return [
			for (offset in [2, 0]) {
				var text = layer.root.add(new Text2d(words));
				text.size = size;
				text.color = offset > 0 ? 0xcc000000 : color;
				text.alignment = .5;
				text.transform.position.set(offset, y + offset);
				text;
			}
		];
}
