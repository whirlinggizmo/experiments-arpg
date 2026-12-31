import helix.gyre.Resources;
import helix.gyre.UiAnchor;
import helix.gyre.UiImage;
import helix.gyre.UiLabel;
import helix.gyre.UiModel3d;
import helix.gyre.UiNode;
import helix.gyre.UiPanel;
import helix.services.images.ImageData;
import helix.services.window.Window;
import Table.ItemData;

/** What is always on the screen: the globes of the hero's health and mana, the gold, and the skill bar. */
class Hud {
	// The least a text's line is high, in CSS pixels (docs/SPEC.md).
	static inline final LEAST = 13.;
	static inline final RADIUS = 56.;
	static inline final BOX = 64.;

	final health:Globe;
	final mana:Globe;
	final gold:UiLabel;
	final resources:Resources;
	final top:UiNode;
	final skills:Array<{edge:UiPanel, box:UiPanel, icon:UiNode, says:UiLabel}> = [];
	// The weapon the bar shows.
	var weapon:Null<String> = null;
	// Every text, with the size it has where that can be read.
	final texts:Array<{label:UiLabel, size:Float}> = [];

	/** Returns a text's size, larger than it was asked for where the window is so small that it couldn't be read.

		@param size  The size asked for, in design pixels.
		@param window  The application's window.
		@return  The size, in design pixels. */
	public static function textSize(size:Float, window:Window):Float
		return Math.max(size, LEAST * window.pixelRatio / window.scaleY);

	/** Creates it.

		@param ui  The scene's UI.
		@param resources  The application's. */
	public function new(ui:UiNode, resources:Resources) {
		this.resources = resources;
		top = ui;
		health = new Globe(ui, resources, BottomLeft, 0xffe04038, 0xff7a1010);
		mana = new Globe(ui, resources, BottomRight, 0xff4a78f0, 0xff142a80);
		for (globe in [health, mana])
			texts.push({label: globe.label, size: 18});
		gold = write(ui, "", 16, BottomRight, Data.color(Table.shared.gold.color));
		gold.x = -(2 * RADIUS + 34);
		gold.y = -15;
		var names = Table.shared.bar, width = names.length * (BOX + 8) - 8;
		var bar = ui.add(new UiNode());
		bar.anchor = Bottom;
		bar.setRectangle(0, -14, width, BOX);
		for (i in 0...names.length) {
			var skill = Table.shared.skills.get(names[i]), edge = bar.add(new UiPanel());
			edge.color = 0xff6e583e;
			edge.setRectangle(i * (BOX + 8), 0, BOX, BOX);
			var box = edge.add(new UiPanel());
			box.color = 0xff14100f;
			box.setRectangle(1, 1, BOX - 2, BOX - 2);
			var icon = box.add(new UiNode());
			icon.anchor = Center;
			var key = write(box, '${i + 1}', 13, TopLeft, 0xfffff0dc);
			key.x = 5;
			key.y = 4;
			var cost = write(box, skill.cost != null && skill.cost.mana != null ? '${skill.cost.mana}' : "", 13, BottomRight,
				skill.cost != null && skill.cost.item != null ? 0xffffffff : 0xff96b4ff);
			cost.x = cost.y = -4;
			if (skill.cost != null && skill.cost.item != null)
				picture(icon, Table.shared.items.get(skill.cost.item), 36);
			else if (skill.launches != null) {
				var glow = icon.add(new UiImage(resources.loadImageData("assets/keep/Glow.png")));
				glow.anchor = Center;
				glow.setRectangle(0, 0, 40, 40);
				glow.tint = Data.color(Table.shared.launches.get(skill.launches).color);
			}
			skills.push({edge: edge, box: box, icon: icon, says: cost});
		}
	}

	/** Says something at the top of the screen, to stay.

		@param what  The words. */
	public function say(what:String):Void {
		var line = write(top, what, 24, Top, 0xffffd09a);
		line.y = 60;
	}

	/** Shows the hero's figures.

		@param hero  The hero.
		@param pack  What it has.
		@param chosen  Which of the bar's skills the right button uses.
		@param window  The application's window. */
	public function show(hero:LootHero, pack:Pack, chosen:Int, window:Window):Void {
		health.fill(hero.health / Data.shared.hero.health, Math.ceil(hero.health));
		mana.fill(hero.mana / hero.mostMana, Math.floor(hero.mana));
		gold.text = '${pack.gold} gold';
		var held = pack.worn.get("weapon"), now = held == null ? "" : held.id, changed = now != weapon;
		weapon = now;
		for (i in 0...skills.length) {
			var one = skills[i], skill = Table.shared.skills.get(Table.shared.bar[i]), wide = i == chosen ? 3 : 1;
			one.edge.color = i == chosen ? 0xffffd09a : 0xff6e583e;
			one.box.setRectangle(wide, wide, BOX - 2 * wide, BOX - 2 * wide);
			one.icon.opacity = hero.canPay(skill) ? 1 : .3;
			if (skill.cost != null && skill.cost.item != null)
				one.says.text = '${pack.count(skill.cost.item)}';
			else if (skill.launches == null && changed) {
				for (old in one.icon.children.copy())
					old.dispose();
				if (held != null)
					picture(one.icon, Table.item(held), 46);
			}
		}
		for (one in texts)
			one.label.size = textSize(one.size, window);
	}

	// An item's picture in the shape of its cells, as high as asked for.
	function picture(into:UiNode, item:ItemData, high:Float):Void {
		var look = Table.shared.models.get(item.model), model = into.add(new UiModel3d(resources.loadModelData('assets/${look.alone ?? look.file}')));
		model.anchor = Center;
		model.setRectangle(0, 0, high * item.size[0] / item.size[1], high);
	}

	function write(into:UiNode, text:String, size:Float, anchor:UiAnchor, color:Int):UiLabel {
		var label = into.add(new UiLabel(text));
		label.anchor = anchor;
		label.color = color;
		texts.push({label: label, size: size});
		return label;
	}
}

/** A glass ball, as full as a part, its liquid's picture cut at its level. */
private class Globe {
	static inline final PIXELS = 256;
	static inline final RADIUS = 56.;

	/** Gets its number. */
	public final label:UiLabel;

	final liquid:UiImage;

	public function new(ui:UiNode, resources:Resources, corner:UiAnchor, light:Int, dark:Int) {
		var rim = ui.add(new UiImage(resources.createImageData(ball(0xff3a3028, 0xff3a3028))));
		rim.anchor = corner;
		rim.setRectangle(corner == BottomLeft ? 15 : -15, -11, 2 * RADIUS + 10, 2 * RADIUS + 10);
		var empty = rim.add(new UiImage(resources.createImageData(ball(0xff0e0b0c, 0xff0e0b0c))));
		empty.anchor = Center;
		empty.setRectangle(0, 0, 2 * RADIUS, 2 * RADIUS);
		liquid = empty.add(new UiImage(resources.createImageData(ball(light, dark))));
		liquid.anchor = Bottom;
		var shine = empty.add(new UiImage(resources.createImageData(ball(0x3cffffff, 0x00ffffff))));
		shine.setRectangle(RADIUS * .3, RADIUS * .2, RADIUS * .8, RADIUS * .8);
		label = empty.add(new UiLabel(""));
		label.anchor = Center;
	}

	public function fill(part:Float, points:Int):Void {
		var rows = Math.round(Math.max(0, Math.min(1, part)) * PIXELS);
		liquid.visible = rows > 0;
		if (rows > 0) {
			liquid.setRegion(0, PIXELS - rows, PIXELS, rows);
			liquid.setRectangle(0, 0, 2 * RADIUS, 2 * RADIUS * rows / PIXELS);
		}
		label.text = '$points';
	}

	// A disc from a color at its middle to another at its edge, which is smooth.
	static function ball(inner:Int, outer:Int):ImageData {
		var image = ImageData.filled(PIXELS, PIXELS, outer & 0xffffff), middle = PIXELS / 2;
		for (y in 0...PIXELS)
			for (x in 0...PIXELS) {
				var dx = x + .5 - middle, dy = y + .5 - middle, far = Math.sqrt(dx * dx + dy * dy);
				if (far >= middle)
					continue;
				var part = far / middle, color = 0;
				for (shift in [0, 8, 16, 24]) {
					var from = inner >>> shift & 255, to = outer >>> shift & 255, value = from + (to - from) * part;
					color |= Math.round(shift == 24 ? value * Math.min(1, middle - far) : value) << shift;
				}
				image.setPixel(x, y, color);
			}
		return image;
	}
}
