import Table.Carried;

/** An item in the grid, by the cell of its top left corner. **/
typedef Stowed = {item:Carried, column:Int, row:Int};

/**
	What the hero has: a grid of items, each over the cells of its size, one item to each slot worn, and gold.
	It doesn't call the engine, so M6's save and M7's server have it too.
**/
class Pack {
	public static inline final COLUMNS = 12;
	public static inline final ROWS = 5;
	public static final SLOTS = ["weapon", "shield", "head", "body", "feet", "ring"];

	public final placed:Array<Stowed> = [];
	public final worn:Map<String, Carried> = [];
	public var gold = 0;

	/** Counts the changes of what is worn, for what draws it. **/
	public var changes(default, null) = 0;

	public function new() {
		for (slot => id in Table.shared.hero.wears)
			worn[slot] = {id: id, rarity: "common"};
	}

	/** Returns what covers a cell, or null. **/
	public function at(column:Int, row:Int):Null<Stowed> {
		for (one in placed) {
			final size = Table.item(one.item).size;
			if (column >= one.column && column < one.column + size[0] && row >= one.row && row < one.row + size[1])
				return one;
		}
		return null;
	}

	/** Returns what an item would cover with its corner on a cell, or null where it reaches past the grid. **/
	public function under(item:Carried, column:Int, row:Int):Null<Array<Stowed>> {
		final size = Table.item(item).size;
		if (column < 0 || row < 0 || column + size[0] > COLUMNS || row + size[1] > ROWS)
			return null;
		return placed.filter(one -> {
			final other = Table.item(one.item).size;
			return column < one.column + other[0] && one.column < column + size[0] && row < one.row + other[1] && one.row < row + size[1];
		});
	}

	/** Puts an item in the first place it fits, column by column. Returns false where it doesn't fit. **/
	public function add(item:Carried):Bool {
		for (column in 0...COLUMNS)
			for (row in 0...ROWS) {
				final covers = under(item, column, row);
				if (covers != null && covers.length == 0) {
					placed.push({item: item, column: column, row: row});
					return true;
				}
			}
		return false;
	}

	/** Puts an item on a cell, over at most one other, which comes out. Returns whether it is there now, and what came out. **/
	public function put(item:Carried, column:Int, row:Int):{done:Bool, out:Null<Carried>} {
		final covers = under(item, column, row);
		if (covers == null || covers.length > 1)
			return {done: false, out: null};
		final out = covers[0];
		if (out != null)
			placed.remove(out);
		placed.push({item: item, column: column, row: row});
		return {done: true, out: out == null ? null : out.item};
	}

	/** Returns how many of an item are in the grid. **/
	public function count(id:String):Int
		return Lambda.count(placed, one -> one.item.id == id);

	/** Uses one of an item up. Returns false where there isn't any. **/
	public function spend(id:String):Bool {
		final one = Lambda.find(placed, one -> one.item.id == id);
		return one != null && placed.remove(one);
	}

	public function take(one:Stowed):Carried {
		placed.remove(one);
		return one.item;
	}

	/**
		Wears an item in its slot. What was there comes out. A weapon for both hands sends the shield into the grid, and a shield doesn't go on
		beside one. Returns whether it is worn now, and what came out.
	**/
	public function wear(item:Carried):{done:Bool, out:Null<Carried>} {
		final slot = Table.item(item).slot;
		if (slot == null || slot == "shield" && isTwoHanded(worn["weapon"]))
			return {done: false, out: null};
		final shield = worn["shield"];
		if (slot == "weapon" && shield != null && isTwoHanded(item)) {
			if (!add(shield))
				return {done: false, out: null};
			worn.remove("shield");
		}
		final out = worn[slot];
		worn[slot] = item;
		changes++;
		return {done: true, out: out};
	}

	public function takeOff(slot:String):Null<Carried> {
		final item = worn[slot];
		if (item != null) {
			worn.remove(slot);
			changes++;
		}
		return item;
	}

	/** Returns the sum of a figure of what is worn: its armor or its mana. **/
	public function sum(figure:String):Float {
		var all = 0.0;
		for (item in worn)
			all += Reflect.field(Table.item(item), figure) ?? 0.0;
		return all;
	}

	/** Returns the kind of the weapon in hand: melee, bow, or null for none. **/
	public function kind():Null<String>
		return worn["weapon"] == null ? null : Table.item(worn["weapon"]).kind;

	static function isTwoHanded(item:Null<Carried>):Bool
		return item != null && Table.shared.weapon_kinds[Table.item(item).kind].both_hands == true;
}
