import helix.gyre.NavigationMesh3d;
import helix.math.Vector3;
import helix.recast.NavigationPath3d;

/** The hero's way to a place it was sent to, corner after corner of a path around the walls. */
class Route {
	// How near a corner is passed, in meters, and the seconds without coming nearer after which the way is given up.
	static inline final PASSED = .2;
	static inline final GIVES_UP = 1.5;

	/** Gets the direction to go in, across x. */
	public var x(default, null) = 0.;

	/** Gets the direction to go in, across z. */
	public var z(default, null) = 0.;

	/** Gets a value indicating whether the place is in reach. */
	public var arrived(default, null) = false;

	/** Gets a value indicating whether the place can't be reached. */
	public var stuck(default, null) = false;

	final path = new NavigationPath3d();
	final corner = new Vector3();
	final to:Vector3;
	final reach:Float;
	var next = 1;
	var best = Math.POSITIVE_INFINITY;
	var waited = 0.;

	/** Finds the way.

		@param navigation  The hall's navigation mesh.
		@param from  Where the hero is.
		@param x  The place's x.
		@param z  The place's z.
		@param reach  How near is near enough, in meters. */
	public function new(navigation:NavigationMesh3d, from:Vector3, x:Float, z:Float, reach:Float) {
		to = new Vector3(x, 0, z);
		this.reach = reach;
		stuck = !navigation.findPath(from, to, path);
	}

	/** Finds the direction for a tick.

		@param from  Where the hero is.
		@param step  The tick's seconds. */
	public function tick(from:Vector3, step:Float):Void {
		if (away(from, to) <= reach) {
			arrived = true;
			return;
		}
		var count = path.cornerCount;
		while (next < count && away(from, path.getCorner(next, corner)) < PASSED)
			next++;
		if (next >= count) {
			stuck = true;
			return;
		}
		var far = away(from, corner), left = far + 1000 * (count - next);
		waited = left < best - .05 ? 0 : waited + step;
		if (left < best - .05)
			best = left;
		stuck = waited > GIVES_UP;
		far = Math.max(1e-6, far);
		x = (corner.x - from.x) / far;
		z = (corner.z - from.z) / far;
	}

	static function away(a:Vector3, b:Vector3):Float
		return Math.sqrt((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z));
}
