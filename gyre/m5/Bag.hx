import helix.gyre.Pointer;
import helix.gyre.Resources;
import helix.gyre.UiLabel;
import helix.gyre.UiModel3d;
import helix.gyre.UiNode;
import helix.gyre.UiPanel;
import helix.services.window.Window;
import Table.Carried;

private typedef Slot = {name:String, x:Float, y:Float, columns:Int, rows:Int};

/** The inventory on the screen: the slots worn and the grid. A press takes an item, and letting go of the button puts it down, or, where the
	mouse didn't move, the next press does. Outside the panel it goes to the floor. */
class Bag {
	static inline final CELL = 40.;
	static inline final EDGE = 16.;
	static inline final TOP = 268.;
	static inline final WIDTH = Pack.COLUMNS * CELL + 2 * EDGE;
	static inline final HEIGHT = TOP + Pack.ROWS * CELL + EDGE;
	// The part of its cells that is empty on each side of an item's picture.
	static inline final MARGIN = .07;
	// How far the mouse goes with the button held for it to be a drag, in design pixels.
	static inline final MOVED = 6.;
	static inline final LINE = 0xff6e583e;
	static inline final CELL_LINE = 0xff42362c;
	static inline final CELL_COLOR = 0xff201b19;
	static final SLOTS:Array<Slot> = [
		{name: "weapon", x: 40, y: 76, columns: 2, rows: 4},
		{name: "head", x: 216, y: 40, columns: 2, rows: 2},
		{name: "body", x: 216, y: 132, columns: 2, rows: 3},
		{name: "ring", x: 144, y: 192, columns: 1, rows: 1},
		{name: "shield", x: 392, y: 56, columns: 2, rows: 3},
		{name: "feet", x: 392, y: 180, columns: 2, rows: 2}
	];

	/** Gets a value indicating whether it is open. */
	public var isOpen(get, never):Bool;

	/** Gets the item in the mouse's hand, or null. */
	public var hand(default, null):Null<Carried> = null;

	final pack:Pack;
	final resources:Resources;
	final drop:Carried->Void;
	final use:Carried->Bool;
	final panel:UiPanel;
	final gold:UiLabel;
	final slots = new Map<String, {inner:UiPanel, name:UiLabel}>();
	final aim:UiPanel;
	final tip:UiPanel;
	final tipInner:UiPanel;
	final tipLines:Array<UiLabel> = [];
	final texts:Array<{label:UiLabel, size:Float}> = [];
	// Each item's picture, over its color.
	final pictures = new Map<Carried, {tint:UiPanel, model:UiModel3d}>();
	var changesShown = -1;
	var handShown:Null<Carried> = null;
	var told:Null<Carried> = null;
	// The panel's corner and the mouse on the screen, and where the press that took the item was.
	var left = 0.;
	var top = 0.;
	var mouseX = -1e6;
	var mouseY = -1e6;
	var pressX = 0.;
	var pressY = 0.;
	var dragging = false;

	/** Loads the items' pictures' models, for a scene's preload.

		@param resources  The application's. */
	public static function load(resources:Resources):Void
		for (item in Table.shared.items)
			resources.loadModelData(file(item.model));

	/** Creates it, closed.

		@param ui  The scene's UI.
		@param pack  What the hero has.
		@param resources  The application's, the models loaded.
		@param drop  Puts an item on the floor by the hero.
		@param use  Uses an item up, or returns false. */
	public function new(ui:UiNode, pack:Pack, resources:Resources, drop:Carried->Void, use:Carried->Bool) {
		this.pack = pack;
		this.resources = resources;
		this.drop = drop;
		this.use = use;
		panel = ui.add(new UiPanel());
		panel.anchor = TopRight;
		panel.setRectangle(-20, 36, WIDTH, HEIGHT);
		panel.color = LINE;
		panel.visible = false;
		panel.zIndex = 1;
		var inner = fill(panel, 2, 2, WIDTH - 4, HEIGHT - 4, 0xff14100f);
		gold = write(inner, 15, Data.color(Table.shared.gold.color));
		gold.anchor = TopRight;
		gold.x = -EDGE + 2;
		gold.y = 8;
		for (slot in SLOTS) {
			var cell = cell(slot.x, slot.y, slot.columns, slot.rows), name = write(cell, 13, 0xff786c60);
			name.text = slot.name;
			name.anchor = Center;
			slots.set(slot.name, {inner: cell, name: name});
		}
		for (column in 0...Pack.COLUMNS)
			for (row in 0...Pack.ROWS)
				cell(EDGE + column * CELL, TOP + row * CELL, 1, 1);
		aim = fill(panel, 0, 0, 0, 0, 0);
		aim.zIndex = 2;
		aim.visible = false;
		tip = ui.add(new UiPanel());
		tip.color = LINE;
		tip.zIndex = 4;
		tip.visible = false;
		tipInner = fill(tip, 1, 1, 0, 0, 0xf50a0808);
		for (_ in 0...4)
			tipLines.push(write(tipInner, 15, 0xffcdc4b8));
	}

	function get_isOpen():Bool
		return panel.visible;

	/** Returns whether a place on the screen is the inventory's.

		@param x  The place's x, in design pixels.
		@param y  The place's y. */
	public function contains(x:Float, y:Float):Bool
		return isOpen && x >= left && x < left + WIDTH && y >= top && y < top + HEIGHT;

	/** Returns whether a press at a place on the screen is the inventory's: on it, or with an item in the hand. */
	public function claims(x:Float, y:Float):Bool
		return isOpen && (hand != null || contains(x, y));

	/** Opens or closes it. What is in the hand goes back into the grid, or to the floor where it doesn't fit. */
	public function toggle():Void {
		panel.visible = !isOpen;
		if (isOpen || hand == null)
			return;
		if (!pack.add(hand))
			drop(hand);
		hand = null;
	}

	/** Follows the mouse for a frame, and shows what the hero has.

		@param pointer  The mouse, or null where it is ignored.
		@param secondary  Whether the right button was pressed in this frame.
		@param window  The application's window. */
	public function update(pointer:Null<Pointer>, secondary:Bool, window:Window):Void {
		left = window.visibleX + window.visibleWidth - WIDTH - 20;
		top = window.visibleY + 36;
		mouseX = pointer != null ? pointer.x : -1e6;
		mouseY = pointer != null ? pointer.y : -1e6;
		if (isOpen && pointer != null)
			follow(pointer, secondary);
		show(window);
	}

	function follow(pointer:Pointer, secondary:Bool):Void {
		if (secondary && contains(mouseX, mouseY)) {
			if (hand == null)
				useAt();
			return;
		}
		if (pointer.pressed) {
			if (hand != null)
				putDown();
			else if (contains(mouseX, mouseY)) {
				take();
				dragging = hand != null;
				pressX = mouseX;
				pressY = mouseY;
			}
		} else if (dragging && !pointer.down) {
			dragging = false;
			if (hand != null && Math.abs(mouseX - pressX) + Math.abs(mouseY - pressY) > MOVED)
				putDown();
		}
	}

	function column():Int
		return Math.floor((mouseX - left - EDGE) / CELL);

	function row():Int
		return Math.floor((mouseY - top - TOP) / CELL);

	function findSlot():Null<Slot> {
		for (slot in SLOTS)
			if (mouseX >= left + slot.x && mouseX < left + slot.x + slot.columns * CELL && mouseY >= top + slot.y
				&& mouseY < top + slot.y + slot.rows * CELL)
				return slot;
		return null;
	}

	function take():Void {
		var slot = findSlot(), one = pack.findAt(column(), row());
		if (slot != null)
			hand = pack.takeOff(slot.name);
		else if (one != null)
			hand = pack.take(one);
	}

	// Wears the item under the mouse, what it replaces going into the grid, or uses it up.
	function useAt():Void {
		var one = pack.findAt(column(), row());
		if (one == null)
			return;
		if (Table.item(one.item).slot == null) {
			if (use(one.item))
				pack.take(one);
			return;
		}
		pack.take(one);
		var worn = pack.wear(one.item);
		if (!worn.done)
			pack.put(one.item, one.column, one.row);
		else if (worn.out != null && !pack.add(worn.out))
			drop(worn.out);
	}

	// The cell the hand's item would have its corner on, its middle under the mouse.
	function corner():{column:Int, row:Int} {
		var size = Table.item(hand).size;
		return {
			column: Math.round((mouseX - left - EDGE) / CELL - size[0] / 2),
			row: Math.round((mouseY - top - TOP) / CELL - size[1] / 2)
		};
	}

	function putDown():Void {
		if (!contains(mouseX, mouseY)) {
			drop(hand);
			hand = null;
			return;
		}
		var slot = findSlot();
		if (slot != null) {
			if (Table.item(hand).slot != slot.name)
				return;
			var worn = pack.wear(hand);
			if (worn.done)
				hand = worn.out;
			return;
		}
		var to = corner(), put = pack.put(hand, to.column, to.row);
		if (put.done)
			hand = put.out;
	}

	function show(window:Window):Void {
		if (changesShown != pack.changeCount || handShown != hand) {
			changesShown = pack.changeCount;
			handShown = hand;
			arrange();
		}
		tip.visible = false;
		aim.visible = false;
		if (!isOpen)
			return;
		gold.text = '${pack.gold} gold';
		for (one in texts)
			one.label.size = Hud.textSize(one.size, window);
		for (slot in SLOTS)
			slots.get(slot.name).inner.color = hand != null && Table.item(hand).slot == slot.name ? 0xff383c26 : CELL_COLOR;
		if (hand == null) {
			var slot = findSlot(), one = pack.findAt(column(), row());
			var item = slot != null ? pack.worn.get(slot.name) : one != null ? one.item : null;
			if (item != null)
				tell(item, window);
			return;
		}
		var size = Table.item(hand).size, tint = pictures.get(hand).tint;
		tint.x = mouseX - left - size[0] * CELL / 2;
		tint.y = mouseY - top - size[1] * CELL / 2;
		var to = corner(), under = pack.findUnder(hand, to.column, to.row);
		if (under == null || findSlot() != null || !contains(mouseX, mouseY))
			return;
		aim.visible = true;
		aim.setRectangle(EDGE + to.column * CELL, TOP + to.row * CELL, size[0] * CELL, size[1] * CELL);
		aim.color = under.length < 2 ? 0x465aa050 : 0x5ab43228;
	}

	// Places every item's picture where it is, and takes away those of items that aren't here any more.
	function arrange():Void {
		var here:Array<Carried> = [];
		for (one in pack.stowed) {
			here.push(one.item);
			picture(one.item, EDGE + one.column * CELL, TOP + one.row * CELL, color(one.item) & 0xffffff | 0x22000000, 1);
		}
		for (slot in SLOTS) {
			var item = pack.worn.get(slot.name);
			slots.get(slot.name).name.visible = item == null;
			if (item == null)
				continue;
			here.push(item);
			var size = Table.item(item).size;
			picture(item, slot.x + (slot.columns - size[0]) * CELL / 2, slot.y + (slot.rows - size[1]) * CELL / 2, 0, 1);
		}
		if (hand != null) {
			here.push(hand);
			picture(hand, 0, 0, 0, 3);
		}
		for (item in [for (item in pictures.keys()) item])
			if (!here.contains(item)) {
				pictures.get(item).tint.dispose();
				pictures.remove(item);
			}
	}

	function picture(item:Carried, x:Float, y:Float, tint:Int, z:Int):Void {
		var one = pictures.get(item), size = Table.item(item).size;
		if (one == null) {
			var under = fill(panel, 0, 0, size[0] * CELL, size[1] * CELL, 0);
			var model = under.add(new UiModel3d(resources.loadModelData(file(Table.item(item).model))));
			model.margin = MARGIN;
			model.setRectangle(0, 0, size[0] * CELL, size[1] * CELL);
			one = {tint: under, model: model};
			pictures.set(item, one);
		}
		one.tint.x = x;
		one.tint.y = y;
		one.tint.color = tint;
		one.tint.zIndex = z;
	}

	// Says what an item is, beside the mouse.
	function tell(item:Carried, window:Window):Void {
		var row = Table.item(item), size = Hud.textSize(15, window), high = size * 1.4;
		if (told != item) {
			told = item;
			var lines = [row.name];
			if (row.damage != null)
				lines.push('Damage ${row.damage}');
			if (row.armor != null)
				lines.push('Armor ${row.armor}');
			if (row.mana != null)
				lines.push('Mana +${row.mana}');
			if (row.restores != null && row.restores.health != null)
				lines.push('Restores ${row.restores.health} health');
			if (row.restores != null && row.restores.mana != null)
				lines.push('Restores ${row.restores.mana} mana');
			for (i in 0...tipLines.length) {
				tipLines[i].visible = i < lines.length;
				tipLines[i].text = i < lines.length ? lines[i] : "";
			}
			tipLines[0].color = color(item);
		}
		var wide = 0., count = 0;
		for (line in tipLines)
			if (line.visible) {
				line.computeRectangle();
				wide = Math.max(wide, line.width);
				line.x = 9;
				line.y = 5 + count++ * high;
			}
		tip.visible = true;
		tip.width = wide + 20;
		tip.height = count * high + 12;
		tipInner.width = tip.width - 2;
		tipInner.height = tip.height - 2;
		tip.x = mouseX - wide - 36 - window.visibleX;
		tip.y = Math.min(mouseY, window.visibleY + window.visibleHeight - tip.height - 8) - window.visibleY;
	}

	function cell(x:Float, y:Float, columns:Int, rows:Int):UiPanel {
		var edge = fill(panel, x, y, columns * CELL, rows * CELL, CELL_LINE);
		return fill(edge, 1, 1, columns * CELL - 2, rows * CELL - 2, CELL_COLOR);
	}

	function write(into:UiNode, size:Float, color:Int):UiLabel {
		var label = into.add(new UiLabel(""));
		label.color = color;
		label.size = size;
		texts.push({label: label, size: size});
		return label;
	}

	static function fill(into:UiNode, x:Float, y:Float, width:Float, height:Float, color:Int):UiPanel {
		var panel = into.add(new UiPanel());
		panel.setRectangle(x, y, width, height);
		panel.color = color;
		return panel;
	}

	static function color(item:Carried):Int
		return Data.color(Table.shared.rarities.get(item.rarity).color);

	static function file(name:String):String {
		var look = Table.shared.models.get(name);
		return 'assets/${look.alone != null ? look.alone : look.file}';
	}
}
