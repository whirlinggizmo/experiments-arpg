import Table.Carried;
import wgf.*;

private typedef Slot = {name:String, x:Float, y:Float, columns:Int, rows:Int};

/**
	The inventory on the screen: the slots worn and the grid. An item is taken by a press and put down by letting go of the button, or, where it
	wasn't moved, by the next press. Outside the panel it goes to the floor.
**/
class Bag {
	static inline final CELL = 40.0;
	static inline final EDGE = 16.0;
	static inline final TOP = 268.0;
	// How far the mouse goes with the button held for it to be a drag.
	static inline final MOVED = 6.0;
	static final WIDTH = Pack.COLUMNS * CELL + 2 * EDGE;
	static final HEIGHT = TOP + Pack.ROWS * CELL + EDGE;
	static final SLOTS:Array<Slot> = [
		{name: "weapon", x: 40, y: 76, columns: 2, rows: 4},
		{name: "head", x: 216, y: 40, columns: 2, rows: 2},
		{name: "body", x: 216, y: 132, columns: 2, rows: 3},
		{name: "ring", x: 144, y: 192, columns: 1, rows: 1},
		{name: "shield", x: 392, y: 56, columns: 2, rows: 3},
		{name: "feet", x: 392, y: 180, columns: 2, rows: 2}
	];
	static final view = new Vec4();

	public var open = false;

	/** The item in the mouse's hand. **/
	public var hand(default, null):Null<Carried> = null;

	final pack:Pack;
	final drop:Carried->Void;
	final use:Carried->Bool;
	var x = 0.0;
	var y = 0.0;
	var mouseX = 0.0;
	var mouseY = 0.0;
	// Where the press that took the item was.
	var pressX = 0.0;
	var pressY = 0.0;
	var dragging = false;

	/** `drop` puts an item on the floor by the hero, and `use` uses one up, or returns false. **/
	public function new(pack:Pack, drop:Carried->Void, use:Carried->Bool) {
		this.pack = pack;
		this.drop = drop;
		this.use = use;
	}

	/** Returns whether a place on the screen is the inventory's. **/
	public function has(mx:Float, my:Float):Bool
		return open && mx >= x && mx < x + WIDTH && my >= y && my < y + HEIGHT;

	/** Opens or closes it. What is in the hand goes back into the grid, or to the floor where it doesn't fit. **/
	public function toggle() {
		open = !open;
		if (!open && hand != null) {
			if (!pack.add(hand))
				drop(hand);
			hand = null;
		}
	}

	/** Follows the mouse, once a frame. Returns whether the frame's press was the inventory's. **/
	public function follow(mx:Float, my:Float):Bool {
		Presentation.getVisible(view);
		x = view.x + view.z - WIDTH - 20;
		y = view.y + 36;
		mouseX = mx;
		mouseY = my;
		if (!open)
			return false;
		if (Mouse.isPressed(MouseButton.RIGHT) && has(mx, my)) {
			if (hand == null)
				useAt();
			return true;
		}
		if (Mouse.isPressed(MouseButton.LEFT)) {
			if (hand != null) {
				putDown();
				return true;
			}
			if (!has(mx, my))
				return false;
			take();
			dragging = hand != null;
			pressX = mx;
			pressY = my;
			return true;
		}
		if (dragging && !Mouse.isDown(MouseButton.LEFT)) {
			dragging = false;
			if (hand != null && Math.abs(mx - pressX) + Math.abs(my - pressY) > MOVED)
				putDown();
		}
		return false;
	}

	// The cell under a place, by the grid's own corner.
	inline function column(at:Float):Int
		return Math.floor((at - x - EDGE) / CELL);

	inline function row(at:Float):Int
		return Math.floor((at - y - TOP) / CELL);

	function slotAt():Null<Slot> {
		for (slot in SLOTS)
			if (mouseX >= x + slot.x && mouseX < x + slot.x + slot.columns * CELL && mouseY >= y + slot.y && mouseY < y + slot.y + slot.rows * CELL)
				return slot;
		return null;
	}

	function take() {
		final slot = slotAt();
		if (slot != null)
			hand = pack.takeOff(slot.name);
		else {
			final one = pack.at(column(mouseX), row(mouseY));
			if (one != null)
				hand = pack.take(one);
		}
	}

	// Uses what is under the mouse: a potion is drunk, and gear is worn, what it replaces going into the grid.
	function useAt() {
		final one = pack.at(column(mouseX), row(mouseY));
		if (one == null)
			return;
		if (Table.item(one.item).slot == null) {
			if (use(one.item))
				pack.take(one);
			return;
		}
		pack.take(one);
		final worn = pack.wear(one.item);
		if (!worn.done)
			pack.put(one.item, one.column, one.row);
		else if (worn.out != null && !pack.add(worn.out))
			drop(worn.out);
	}

	// The cell the hand's item would have its corner on: its middle is under the mouse.
	function corner():{column:Int, row:Int} {
		final size = Table.item(hand).size;
		return {
			column: Math.round((mouseX - x - EDGE) / CELL - size[0] / 2),
			row: Math.round((mouseY - y - TOP) / CELL - size[1] / 2)
		};
	}

	function putDown() {
		if (!has(mouseX, mouseY)) {
			drop(hand);
			hand = null;
			return;
		}
		final slot = slotAt();
		if (slot != null) {
			if (Table.item(hand).slot != slot.name)
				return;
			final worn = pack.wear(hand);
			if (worn.done)
				hand = worn.out;
			return;
		}
		final to = corner(), put = pack.put(hand, to.column, to.row);
		if (put.done)
			hand = put.out;
	}

	public function draw() {
		if (!open)
			return;
		final font = Font.getDefault();
		Draw.rectangle(x, y, WIDTH, HEIGHT, Color.make(20, 16, 15, 240));
		Draw.rectangleLines(x, y, WIDTH, HEIGHT, 2, Color.make(110, 88, 62, 255));
		Draw.textAligned(font, '${pack.gold} gold', x + WIDTH - EDGE, y + 18, Hud.text(15), Data.color(Table.shared.gold.color), TextHalign.RIGHT,
			TextValign.MIDDLE);
		for (slot in SLOTS) {
			final item = pack.worn[slot.name], fits = hand != null && Table.item(hand).slot == slot.name;
			cell(x + slot.x, y + slot.y, slot.columns, slot.rows, fits ? Color.make(56, 60, 38, 255) : Color.make(32, 27, 25, 255));
			if (item != null)
				picture(item, x + slot.x, y + slot.y, slot.columns, slot.rows);
			else
				Draw.textAligned(font, slot.name, x + slot.x + slot.columns * CELL / 2, y + slot.y + slot.rows * CELL / 2, Hud.text(13),
					Color.make(120, 108, 96, 255), TextHalign.CENTER, TextValign.MIDDLE);
		}
		for (column in 0...Pack.COLUMNS)
			for (row in 0...Pack.ROWS)
				cell(x + EDGE + column * CELL, y + TOP + row * CELL, 1, 1, Color.make(32, 27, 25, 255));
		for (one in pack.placed) {
			final size = Table.item(one.item).size, left = x + EDGE + one.column * CELL, top = y + TOP + one.row * CELL;
			Draw.rectangle(left + 1, top + 1, size[0] * CELL - 2, size[1] * CELL - 2, Color.withAlpha(color(one.item), 34));
			picture(one.item, left, top, size[0], size[1]);
		}
		if (hand == null) {
			final slot = slotAt(), one = pack.at(column(mouseX), row(mouseY)), item = slot != null ? pack.worn[slot.name] : one != null ? one.item : null;
			if (item != null)
				tell(item);
			return;
		}
		final size = Table.item(hand).size, to = corner(), covers = pack.under(hand, to.column, to.row);
		if (has(mouseX, mouseY) && slotAt() == null && covers != null)
			Draw.rectangle(x + EDGE + to.column * CELL, y + TOP + to.row * CELL, size[0] * CELL, size[1] * CELL,
				covers.length < 2 ? Color.make(90, 160, 80, 70) : Color.make(180, 50, 40, 90));
		picture(hand, mouseX - size[0] * CELL / 2, mouseY - size[1] * CELL / 2, size[0], size[1]);
	}

	static function color(item:Carried):Int
		return Data.color(Table.shared.rarities[item.rarity].color);

	static function cell(x:Float, y:Float, columns:Int, rows:Int, color:Int) {
		Draw.rectangle(x, y, columns * CELL, rows * CELL, Color.make(66, 54, 44, 255));
		Draw.rectangle(x + 1, y + 1, columns * CELL - 2, rows * CELL - 2, color);
	}

	// Draws an item's picture in the middle of a space of cells, at its own size.
	static function picture(item:Carried, x:Float, y:Float, columns:Int, rows:Int) {
		final size = Table.item(item).size, wide = Math.min(size[0], columns) * CELL, tall = Math.min(size[1], rows) * CELL;
		Draw.texture(Pictures.of(item.id), x + (columns * CELL - wide) / 2, y + (rows * CELL - tall) / 2, wide, tall, Color.WHITE);
	}

	// Says what an item is, beside the mouse.
	function tell(item:Carried) {
		final kind = Table.item(item), lines = [kind.name], font = Font.getDefault();
		if (kind.damage != null)
			lines.push('Damage ${kind.damage}');
		if (kind.armor != null)
			lines.push('Armor ${kind.armor}');
		if (kind.mana != null)
			lines.push('Mana +${kind.mana}');
		if (kind.restores != null && kind.restores.health != null)
			lines.push('Restores ${kind.restores.health} health');
		if (kind.restores != null && kind.restores.mana != null)
			lines.push('Restores ${kind.restores.mana} mana');
		final size = Hud.text(15), high = size * 1.4;
		var wide = 0.0;
		for (line in lines) {
			font.measure(line, size, Hud.measured);
			wide = Math.max(wide, Hud.measured.x);
		}
		final left = mouseX - wide - 36, top = Math.min(mouseY, view.y + view.w - lines.length * high - 20);
		Draw.rectangle(left, top, wide + 20, lines.length * high + 12, Color.make(10, 8, 8, 245));
		Draw.rectangleLines(left, top, wide + 20, lines.length * high + 12, 1, Color.make(110, 88, 62, 255));
		for (i => line in lines)
			Draw.text(font, line, left + 10, top + 6 + i * high, size, i == 0 ? color(item) : Color.make(205, 196, 184, 255));
	}
}
