import helix.gyre.Resources;

/** M3's room (docs/SPEC.md), whole in assets/m3.json. */
class Room extends Level {
	/** Creates the room.

		@param resources  The application's, its pieces loaded. */
	public function new(resources:Resources) {
		var data = Horde.shared.room;
		super(resources, data.scale);
		for (floor in data.floors) {
			var x = floor.from[0];
			while (x <= floor.to[0]) {
				var z = floor.from[2];
				while (z <= floor.to[2]) {
					piece(floor.piece, x, floor.from[1], z, 0);
					z += floor.step;
				}
				x += floor.step;
			}
		}
		for (p in data.pieces)
			piece(p.piece, p.at[0], p.at[1], p.at[2], p.yaw_degrees * Math.PI / 180);
		for (b in data.blocks)
			block(b.size[0], b.size[1], b.size[2], Data.color(b.color), b.center[0], b.center[1], b.center[2], 0);
		for (r in data.ramps)
			ramp(r.width, r.degrees, r.top[0], r.top[1], r.top[2], r.thickness, Data.color(r.color));
		for (u in data.unseen)
			solid(u.size[0], u.size[1], u.size[2], u.center[0], u.center[1], u.center[2], 0);
		for (way in data.ways)
			addWay(way.top, way.foot);
		finish();
	}
}
