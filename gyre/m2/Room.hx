import helix.gyre.Resources;

/** M2's room (docs/SPEC.md): M1's floors and outer walls, and the stairs and the walls inside that assets/m2.json places. */
class Room extends Level {
	/** Creates the room.

		@param resources  The application's, its pieces loaded. */
	public function new(resources:Resources) {
		var data = Data.shared.room;
		super(resources, data.scale);
		var x = -18;
		while (x <= 18) {
			var z = -12;
			while (z <= 12) {
				piece("floor_tile_large", x, z < -6 ? 4 : 0, z, 0);
				z += 4;
			}
			// The far wall, on the raised floor.
			piece("wall", x, 4, -14, 0);
			x += 4;
		}
		for (side in [-20, 20]) {
			var z = -12;
			while (z <= 12) {
				piece("wall", side, z < -6 ? 4 : 0, z, Math.PI / 2);
				z += 4;
			}
		}
		for (p in data.pieces) {
			piece(p.piece, p.at[0], p.at[1], p.at[2], p.yaw_degrees * Math.PI / 180);
			// The wooden stair is 6 deep, the others 4.
			if (StringTools.startsWith(p.piece, "stairs"))
				addWay([p.at[0], 4, p.at[2] - 1], [p.at[0], 0, p.at[2] + (p.piece == "stairs_wood_decorated" ? 7 : 5)]);
		}
		// The raised floor's block, under its tiles.
		block(40, 4, 8, 0xff83868e, 0, 2, -10, 0);
		// A ramp of 25 degrees, 4 wide, up to the raised floor's edge.
		ramp(4, 25, data.ramp_x, 4, -6, .4, 0xff9397a0);
		addWay([data.ramp_x, 4, -7], [data.ramp_x, 0, -5 + 4 / Math.tan(25 * Math.PI / 180)]);
		// The near wall isn't drawn, so the camera sees in: a solid alone.
		solid(40, 4, 1, 0, 2, 14.5, 0);
		finish();
	}
}
