import wgf.*;

/** What is always on the screen: the hero's health and mana, and the gold. **/
class Hud {
	// The least a text's height may be, in the screen's own pixels, for it to be read.
	static inline final LEAST = 13.0;
	static inline final RADIUS = 56.0;
	static inline final BOX = 64.0;
	static final view = new Vec4();

	/** How many boxes `cover` fills. **/
	public static inline final BOXES = 3;

	/** Filled by a measure of a text. **/
	public static final measured = new Vec2();

	/** Returns a text's size for one asked for: larger where the window is so small that it couldn't be read. **/
	public static function text(size:Float):Float
		return Math.max(size, LEAST / Presentation.getScale());

	public static function color(rgb:Int, alpha:Int):Int
		return Color.make(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255, alpha);

	public static function draw(hero:Fighter, chosen:Int) {
		Presentation.getVisible(view);
		final y = view.y + view.w - RADIUS - 16, left = view.x + RADIUS + 20, right = view.x + view.z - RADIUS - 20;
		globe(left, y, hero.health / Data.shared.hero.health, 0xe04038, 0x7a1010, '${Math.ceil(hero.health)}');
		globe(right, y, hero.mana / hero.mostMana(), 0x4a78f0, 0x142a80, '${Math.floor(hero.mana)}');
		bar(hero, chosen, view.x + view.z / 2, view.y + view.w);
		Draw.textAligned(Font.getDefault(), '${hero.pack.gold} gold', right - RADIUS - 14, view.y + view.w - 24, text(16),
			Data.color(Table.shared.gold.color), TextHalign.RIGHT, TextValign.MIDDLE);
	}

	/** Fills the boxes that it covers: the globes, the gold beside one of them, and the skill bar. **/
	public static function cover(boxes:Array<Label>) {
		Presentation.getVisible(view);
		final globe = 2 * RADIUS + 10, bar = Table.shared.bar.length * (BOX + 8) - 8, gold = text(16) * 6;
		boxes[0].place(view.x + 15, view.y + view.w - globe - 11, globe, globe + 11);
		boxes[1].place(view.x + view.z - 15 - globe - gold, view.y + view.w - globe - 11, globe + gold, globe + 11);
		boxes[2].place(view.x + view.z / 2 - bar / 2, view.y + view.w - BOX - 14, bar, BOX + 14);
	}

	/** Shows a line over the skill bar. **/
	public static function notice(says:String) {
		Presentation.getVisible(view);
		Draw.textAligned(Font.getDefault(), says, view.x + view.z / 2, view.y + view.w - BOX - 44, text(18), Color.make(255, 150, 120, 255), TextHalign.CENTER,
			TextValign.MIDDLE);
	}

	// The skill bar: each skill's key, its name, and what it costs or how many there are; dark where it can't be paid for.
	static function bar(hero:Fighter, chosen:Int, middle:Float, bottom:Float) {
		final names = Table.shared.bar, font = Font.getDefault(), left = middle - (names.length * (BOX + 8) - 8) / 2, y = bottom - BOX - 14;
		for (i => name in names) {
			final skill = Table.shared.skills[name], x = left + i * (BOX + 8), pays = hero.canPay(skill), cost = skill.cost;
			Draw.rectangle(x, y, BOX, BOX, Color.make(20, 16, 15, 235));
			final item = cost != null && cost.item != null ? cost.item : null, alpha = pays ? 255 : 80;
			if (item != null)
				Draw.texture(Pictures.of(item), x + BOX / 2 - 18, y + 12, 36, 36, Color.make(255, 255, 255, alpha));
			else if (skill.launches != null)
				Draw.circleGradient(x + BOX / 2, y + 30, 15, Color.withAlpha(Data.color(Table.shared.launches[skill.launches].color), alpha),
					Color.withAlpha(Data.color(Table.shared.launches[skill.launches].color), 0));
			else if (hero.pack.worn["weapon"] != null) {
				final own = hero.pack.worn["weapon"], size = Table.item(own).size;
				Draw.texture(Pictures.of(own.id), x + BOX / 2 - 21 * size[0] / size[1], y + 8, 42 * size[0] / size[1], 42, Color.make(255, 255, 255, alpha));
			}
			Draw.rectangleLines(x, y, BOX, BOX, i == chosen ? 3 : 1, i == chosen ? Color.make(255, 208, 154, 255) : Color.make(110, 88, 62, 255));
			Draw.textAligned(font, '${i + 1}', x + 6, y + 5, text(13), Color.make(255, 240, 220, 255), TextHalign.LEFT, TextValign.TOP);
			final says = item != null ? '${hero.pack.count(item)}' : cost != null ? '${cost.mana}' : "";
			Draw.textAligned(font, says, x + BOX - 5, y + BOX - 4, text(13), item != null ? Color.WHITE : Color.make(150, 180, 255, 255), TextHalign.RIGHT,
				TextValign.BOTTOM);
		}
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
