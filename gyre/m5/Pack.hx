import Table.Carried;

/** An item in the grid, by the cell of its top left corner. */
typedef Stowed = {item:Carried, column:Int, row:Int};

/** What the hero has (docs/SPEC.md, M5, The inventory): the grid's items, an item in each slot worn, and gold. It doesn't draw anything. */
class Pack {
	/** The grid's cells across. */
	public static inline final COLUMNS = 12;

	/** The grid's cells down. */
	public static inline final ROWS = 5;

	/** Gets the grid's items. */
	public final stowed:Array<Stowed> = [];

	/** Gets what is worn, by its slot. */
	public final worn = new Map<String, Carried>();

	/** Gets or sets the gold. */
	public var gold = 0;

	/** Gets how many times what is in it changed. */
	public var changeCount(default, null) = 0;

	/** Creates it, with what the hero begins with. */
	public function new() {
		for (slot => id in Table.shared.hero.wears)
			worn.set(slot, {id: id, rarity: "common"});
	}

	/** Returns the item over a cell, or null. */
	public function findAt(column:Int, row:Int):Null<Stowed> {
		for (one in stowed)
			if (meets(one, column, row, 1, 1))
				return one;
		return null;
	}

	/** Returns the items that one would cover with its corner on a cell, or null where it reaches past the grid. */
	public function findUnder(item:Carried, column:Int, row:Int):Null<Array<Stowed>> {
		var size = Table.item(item).size;
		if (column < 0 || row < 0 || column + size[0] > COLUMNS || row + size[1] > ROWS)
			return null;
		return stowed.filter(one -> meets(one, column, row, size[0], size[1]));
	}

	/** Stows an item in the first place it fits, going down a column and then to the next.

		@param item  The item.
		@return  False where it doesn't fit. */
	public function add(item:Carried):Bool {
		for (column in 0...COLUMNS)
			for (row in 0...ROWS) {
				var under = findUnder(item, column, row);
				if (under != null && under.length == 0) {
					stowed.push({item: item, column: column, row: row});
					changeCount++;
					return true;
				}
			}
		return false;
	}

	/** Stows an item with its corner on a cell, in place of at most one other.

		@param item  The item.
		@param column  The cell's column.
		@param row  The cell's row.
		@return  Whether it is stowed, and the item it took the place of, or null. */
	public function put(item:Carried, column:Int, row:Int):{done:Bool, out:Null<Carried>} {
		var under = findUnder(item, column, row);
		if (under == null || under.length > 1)
			return {done: false, out: null};
		var out = under.length > 0 ? under[0] : null;
		if (out != null)
			stowed.remove(out);
		stowed.push({item: item, column: column, row: row});
		changeCount++;
		return {done: true, out: out == null ? null : out.item};
	}

	/** Takes an item out of the grid. */
	public function take(one:Stowed):Carried {
		stowed.remove(one);
		changeCount++;
		return one.item;
	}

	/** Wears an item in its slot. A weapon for both hands sends the shield into the grid, and a shield doesn't go on beside one.

		@param item  The item.
		@return  Whether it is worn, and the item it took the place of, or null. */
	public function wear(item:Carried):{done:Bool, out:Null<Carried>} {
		var slot = Table.item(item).slot;
		if (slot == null || slot == "shield" && isTwoHanded(worn.get("weapon")))
			return {done: false, out: null};
		var shield = worn.get("shield");
		if (slot == "weapon" && shield != null && isTwoHanded(item)) {
			if (!add(shield))
				return {done: false, out: null};
			worn.remove("shield");
		}
		var out = worn.get(slot);
		worn.set(slot, item);
		changeCount++;
		return {done: true, out: out};
	}

	/** Takes off what is worn in a slot.

		@param slot  The slot.
		@return  The item, or null. */
	public function takeOff(slot:String):Null<Carried> {
		var item = worn.get(slot);
		if (item != null) {
			worn.remove(slot);
			changeCount++;
		}
		return item;
	}

	/** Returns how many of an item are in the grid. */
	public function count(id:String):Int
		return Lambda.count(stowed, one -> one.item.id == id);

	/** Uses one of an item up, where there is one. */
	public function spend(id:String):Void {
		var one = Lambda.find(stowed, one -> one.item.id == id);
		if (one != null)
			take(one);
	}

	/** Returns the kind of the weapon in hand, `melee` or `bow`, or null without one. */
	public function weaponKind():Null<String> {
		var weapon = worn.get("weapon");
		return weapon == null ? null : Table.item(weapon).kind;
	}

	/** Returns the armor of all that is worn. */
	public function sumArmor():Float {
		var sum = 0.;
		for (item in worn)
			sum += Table.item(item).armor ?? 0.;
		return sum;
	}

	/** Returns the mana that all that is worn adds to the most there can be. */
	public function sumMana():Float {
		var sum = 0.;
		for (item in worn)
			sum += Table.item(item).mana ?? 0.;
		return sum;
	}

	static function meets(one:Stowed, column:Int, row:Int, columns:Int, rows:Int):Bool {
		var size = Table.item(one.item).size;
		return column < one.column + size[0] && one.column < column + columns && row < one.row + size[1] && one.row < row + rows;
	}

	static function isTwoHanded(item:Null<Carried>):Bool
		return item != null && Table.shared.weapon_kinds.get(Table.item(item).kind).both_hands == true;
}
