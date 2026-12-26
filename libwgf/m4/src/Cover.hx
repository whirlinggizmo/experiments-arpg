import wgf.*;

/** What the scene is doing before the fight, and in it. **/
enum abstract Stage(Int) {
	/** Files are loading. **/
	var LOADING;

	/** Something didn't load, and the fight doesn't start. **/
	var FAILED;

	/** The scene is drawn behind the cover, for its shaders to compile. **/
	var WARMING;

	/** The hall is seen, and waits for the player. **/
	var WAITING;

	var PLAYING;
}

/** The screen over the hall while it loads, which fades once the hall can be seen, and what it asks of the player. **/
class Cover {
	static inline final FADE = 0.6;
	static inline final TITLE = "The Keep";
	static final view = new Vec4();

	// How much of the hall the cover hides, 0 to 1. It is the look alone: nothing waits for the fade.
	var shade = 1.0;
	var seconds = 0.0;

	public function new() {}

	/** Draws it over the scene, as of this frame. **/
	public function draw(stage:Stage, delta:Float) {
		final covered = stage != WAITING && stage != PLAYING;
		if (!covered) {
			shade = Math.max(0, shade - Math.min(delta, 0.1) / FADE);
			seconds += delta;
		}
		if (shade <= 0 && stage == PLAYING)
			return;
		Presentation.getVisible(view);
		final x = view.x + view.z / 2, y = view.y + view.w / 2, font = Font.getDefault(), alpha = Math.round(255 * shade);
		if (alpha > 0)
			Draw.rectangle(view.x, view.y, view.z, view.w, Color.withAlpha(Data.color(Keep.shared.background), alpha));
		if (stage != PLAYING)
			say(font, TITLE, x, y - 150, 64, 0xffd09a, 255);
		switch stage {
			case LOADING, WARMING:
				final wide = 360.0;
				Draw.rectangle(x - wide / 2, y + 150, wide, 6, Color.make(48, 42, 40, 255));
				Draw.rectangle(x - wide / 2, y + 150, wide * Loads.getProgress(), 6, Color.make(255, 154, 69, 255));
			case FAILED:
				say(font, "This couldn't be loaded:", x, y + 90, 22, 0xff8080, 255);
				final failed = Loads.getFailed();
				for (i in 0...Std.int(Math.min(failed.length, 6)))
					say(font, failed[i], x, y + 124 + i * 26, 18, 0xcdd3de, 255);
			case WAITING:
				say(font, "Click to start", x, y + 150, 28, 0xffffff, Math.round(255 * (1 - shade) * (0.75 + 0.25 * Math.cos(seconds * 3))));
			case PLAYING:
		}
	}

	// Text on a shadow of its own, as the hall is under it.
	static function say(font:Font, text:String, x:Float, y:Float, size:Float, rgb:Int, alpha:Int) {
		Draw.textAligned(font, text, x + 2, y + 2, size, Color.make(0, 0, 0, Math.round(alpha * 0.8)), TextHalign.CENTER, TextValign.MIDDLE);
		Draw.textAligned(font, text, x, y, size, Color.make(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255, alpha), TextHalign.CENTER, TextValign.MIDDLE);
	}
}
