/** The pack's places on the ground, by which a zombie counts the others near a place without looking at the whole pack. The zombies are
	sorted into square cells the first time a tick asks, and the cells around the place alone are read. */
class Crowd {
	static inline final BUCKETS = 1024;

	final pack:Array<Monster>;
	final within:Float;
	// Each bucket's first entry and each entry's next, -1 after the last; an entry's monster. Cells far apart may share a bucket, as each
	// monster read is measured.
	final first:Array<Int> = [for (_ in 0...BUCKETS) -1];
	final next:Array<Int> = [];
	final entries:Array<Monster> = [];
	var entryCount = 0;
	var sortedAt = -1;
	var tick = 0;
	var reading = 0;

	/** Creates one.

		@param pack  Every zombie, those added later included.
		@param within  How near another is counted, in meters. */
	public function new(pack:Array<Monster>, within:Float) {
		this.pack = pack;
		this.within = within;
	}

	/** Begins a tick: the bodies have moved since the last. */
	public function begin():Void
		tick++;

	/** Notes that a zombie's place, or the one it goes around by, changed during a tick.

		@param monster  The zombie. */
	public function changed(monster:Monster):Void
		if (sortedAt == tick)
			add(monster);

	/** Counts the others near a place, or on their way around by one near it.

		@param x  The place's x.
		@param z  The place's z.
		@param except  The zombie that asks, which isn't counted.
		@return  How many. */
	public function count(x:Float, z:Float, except:Monster):Int {
		if (sortedAt != tick)
			sort();
		reading++;
		var column = Math.floor(x / within), row = Math.floor(z / within), count = 0;
		for (i in column - 1...column + 2)
			for (j in row - 1...row + 2) {
				var entry = first[bucket(i, j)];
				while (entry >= 0) {
					var other = entries[entry];
					entry = next[entry];
					if (other == except || other.countedAt == reading || !other.enabled)
						continue;
					var p = other.transform.position, to = other.aside;
					if ((p.x - x) * (p.x - x) + (p.z - z) * (p.z - z) < within * within
						|| other.around > 0 && (to.x - x) * (to.x - x) + (to.z - z) * (to.z - z) < within * within) {
						other.countedAt = reading;
						count++;
					}
				}
			}
		return count;
	}

	function sort():Void {
		sortedAt = tick;
		entryCount = 0;
		for (i in 0...BUCKETS)
			first[i] = -1;
		for (monster in pack)
			add(monster);
	}

	function add(monster:Monster):Void {
		var p = monster.transform.position;
		put(monster, p.x, p.z);
		if (monster.around > 0)
			put(monster, monster.aside.x, monster.aside.z);
	}

	function put(monster:Monster, x:Float, z:Float):Void {
		var at = bucket(Math.floor(x / within), Math.floor(z / within)), entry = entryCount++;
		entries[entry] = monster;
		next[entry] = first[at];
		first[at] = entry;
	}

	static inline function bucket(column:Int, row:Int):Int
		return (column * 73 + row * 179) & (BUCKETS - 1);
}
