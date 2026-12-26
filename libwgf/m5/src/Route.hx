import wgf.*;

/** The hero's way to a place it was sent to, around the walls: the corners of a path on the navmesh, one after another. **/
class Route {
	// A corner is passed this near it. Without coming nearer for GIVES_UP seconds, the way is given up.
	static inline final PASSED = 0.2;
	static inline final GIVES_UP = 1.5;

	final corners:Array<Float> = [for (_ in 0...3 * 64) 0.0];
	final reach:Float;
	final toX:Float;
	final toZ:Float;
	final count:Int;
	var next = 1;
	var best = Math.POSITIVE_INFINITY;
	var waited = 0.0;

	/** The direction to go in as of the last step. **/
	public var x(default, null) = 0.0;

	public var z(default, null) = 0.0;

	/** Whether the place is in reach, and whether it can't be got to. **/
	public var arrived(default, null) = false;

	public var stuck(default, null) = false;

	public function new(nav:Navmesh, hero:Walker, toX:Float, toZ:Float, reach:Float) {
		this.toX = toX;
		this.toZ = toZ;
		this.reach = reach;
		final foot = hero.y - Walker.HEIGHT / 2;
		count = nav.findPath(hero.x, foot, hero.z, toX, 0, toZ, corners);
	}

	/** Finds the direction for a tick. **/
	public function step(hero:Walker, delta:Float) {
		final far = away(hero, toX, toZ);
		if (far <= reach) {
			arrived = true;
			return;
		}
		while (next < count && away(hero, corners[next * 3], corners[next * 3 + 2]) < PASSED)
			next++;
		if (next >= count) {
			stuck = true;
			return;
		}
		final cx = corners[next * 3], cz = corners[next * 3 + 2], left = away(hero, cx, cz) + 1000.0 * (count - next);
		waited = left < best - 0.05 ? 0 : waited + delta;
		if (left < best - 0.05)
			best = left;
		if (waited > GIVES_UP)
			stuck = true;
		final long = Math.max(1e-6, away(hero, cx, cz));
		x = (cx - hero.x) / long;
		z = (cz - hero.z) / long;
	}

	static function away(hero:Walker, x:Float, z:Float):Float
		return Math.sqrt((hero.x - x) * (hero.x - x) + (hero.z - z) * (hero.z - z));
}
