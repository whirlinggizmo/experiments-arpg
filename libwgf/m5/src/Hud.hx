import wgf.*;

/** What is always on the screen: the hero's health and mana, and the gold. **/
class Hud {
	// The least a text's height may be, in the screen's own pixels, for it to be read.
	static inline final LEAST = 13.0;
	static inline final RADIUS = 56.0;
	static final view = new Vec4();

	/** Filled by a measure of a text. **/
	public static final measured = new Vec2();

	/** Returns a text's size for one asked for: larger where the window is so small that it couldn't be read. **/
	public static function text(size:Float):Float
		return Math.max(size, LEAST / Presentation.getScale());

	public static function color(rgb:Int, alpha:Int):Int
		return Color.make(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255, alpha);

	public static function draw(hero:Fighter) {
		Presentation.getVisible(view);
		final y = view.y + view.w - RADIUS - 16, left = view.x + RADIUS + 20, right = view.x + view.z - RADIUS - 20;
		globe(left, y, hero.health / Data.shared.hero.health, 0xe04038, 0x7a1010, '${Math.ceil(hero.health)}');
		globe(right, y, hero.mana / hero.mostMana(), 0x4a78f0, 0x142a80, '${Math.floor(hero.mana)}');
		Draw.textAligned(Font.getDefault(), '${hero.pack.gold} gold', right - RADIUS - 14, view.y + view.w - 24, text(16),
			Data.color(Table.shared.gold.color), TextHalign.RIGHT, TextValign.MIDDLE);
	}

	// A glass ball, as full as `part`, which is clipped to its level.
	static function globe(x:Float, y:Float, part:Float, light:Int, dark:Int, says:String) {
		final full = Math.max(0, Math.min(1, part)) * 2 * RADIUS;
		Draw.circle(x, y, RADIUS + 5, Color.make(58, 48, 40, 255));
		Draw.circle(x, y, RADIUS, Color.make(14, 11, 12, 255));
		Render.pushClip(x - RADIUS, y + RADIUS - full, 2 * RADIUS, full);
		Draw.circleGradient(x, y, RADIUS, color(light, 255), color(dark, 255));
		Render.popClip();
		Draw.circleGradient(x - RADIUS * 0.3, y - RADIUS * 0.4, RADIUS * 0.4, Color.make(255, 255, 255, 60), Color.make(255, 255, 255, 0));
		Draw.textAligned(Font.getDefault(), says, x, y, text(18), Color.WHITE, TextHalign.CENTER, TextValign.MIDDLE);
	}
}
