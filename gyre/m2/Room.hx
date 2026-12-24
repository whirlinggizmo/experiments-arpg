import helix.geometry.MeshData;
import helix.gyre.BoxShape;
import helix.gyre.Collider3d;
import helix.gyre.Model3d;
import helix.gyre.NavigationMesh3d;
import helix.gyre.Node3d;
import helix.gyre.Resources;
import helix.math.Vector3;

/** M2's room (docs/SPEC.md): M1's floors and outer walls, and the stairs and the walls inside that assets/m2.json places, in the kit's
	units under its scale. */
class Room extends Node3d {
	/** The pieces' files, for a scene's preload. */
	public static final PIECES = ["floor_tile_large", "wall", "stairs", "stairs_wide", "stairs_wood_decorated"];

	/** Gets where a fighter may walk in it. */
	public final navigation:NavigationMesh3d;

	/** Gets the ways between its floors, the stairs and the ramp: each one's top and its foot, on the ground. */
	public final stairs:Array<{top:Vector3, foot:Vector3}> = [];

	final resources:Resources;

	/** Creates the room.

		@param resources  The application's, its pieces loaded. */
	public function new(resources:Resources) {
		super();
		this.resources = resources;
		var data = Data.shared.room, scale = data.scale;
		transform.scale.set(scale, scale, scale);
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
			if (StringTools.startsWith(p.piece, "stairs"))
				addStair(p.at[0], p.at[2] - 1, p.at[2] + 5);
		}
		// The raised floor's block, under its tiles.
		block(40, 4, 8, 0xff83868e, 0, 2, -10, 0);
		// A ramp of 25 degrees, 4 wide, up to the raised floor's edge.
		var angle = 25 * Math.PI / 180, thickness = .4;
		var length = 4 / Math.sin(angle), run = 4 / Math.tan(angle);
		block(4, thickness, length, 0xff9397a0, data.ramp_x, 2 - thickness / 2 * Math.cos(angle), -6 + run / 2 - thickness / 2 * Math.sin(angle), angle);
		addStair(data.ramp_x, -7, -5 + run);
		// The near wall isn't drawn, so the camera sees in: a solid alone.
		solid(40, 4, 1, 0, 2, 14.5, 0);
		var agent = Data.shared.agent;
		navigation = new NavigationMesh3d(this, {
			radius: agent.radius,
			height: agent.height,
			stepHeight: agent.step_height,
			maxSlope: agent.max_slope_degrees * Math.PI / 180
		});
	}

	// A way down along +z in the kit's units, from the raised floor to the lower one.
	function addStair(x:Float, topZ:Float, footZ:Float):Void {
		var scale = Data.shared.room.scale;
		stairs.push({top: new Vector3(x * scale, 4 * scale, topZ * scale), foot: new Vector3(x * scale, 0, footZ * scale)});
	}

	function piece(name:String, x:Float, y:Float, z:Float, yaw:Float):Void {
		var model = add(new Model3d(resources.loadModelData('assets/dungeon/$name.gltf.glb')));
		model.transform.position.set(x, y, z);
		model.transform.rotation.set(0, Math.sin(yaw / 2), 0, Math.cos(yaw / 2));
		model.createMeshColliders();
	}

	// A solid box drawn in a color, tilted about x.
	function block(width:Float, height:Float, depth:Float, color:Int, x:Float, y:Float, z:Float, tilt:Float):Void {
		var material = resources.createMaterial3d();
		material.resource.color = color;
		// As the kit's stone.
		material.resource.roughness = .9;
		solid(width, height, depth, x, y, z, tilt).add(Model3d.fromMesh(resources.createMeshData(MeshData.fromBox(width, height, depth)), material));
	}

	function solid(width:Float, height:Float, depth:Float, x:Float, y:Float, z:Float, tilt:Float):Collider3d {
		var collider = add(new Collider3d(new BoxShape(width, height, depth)));
		collider.transform.position.set(x, y, z);
		collider.transform.rotation.set(Math.sin(tilt / 2), 0, 0, Math.cos(tilt / 2));
		return collider;
	}
}
