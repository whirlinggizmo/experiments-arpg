import helix.geometry.MeshData;
import helix.gyre.BoxShape;
import helix.gyre.Collider3d;
import helix.gyre.Model3d;
import helix.gyre.NavigationMesh3d;
import helix.gyre.Node3d;
import helix.gyre.Resources;
import helix.math.Vector3;

/** A fight's room, built of the dungeon kit's pieces and of boxes, in the kit's units under a scale. A milestone's room extends it. */
class Level extends Node3d {
	/** The pieces' files, for a scene's preload. */
	public static final PIECES = ["floor_tile_large", "wall", "stairs", "stairs_wide", "stairs_wood_decorated"];

	/** Gets where a fighter may walk in it. */
	public var navigation(default, null):NavigationMesh3d;

	/** Gets the ways between its floors, the stairs and the ramps: each one's top and its foot, on the ground, in meters. */
	public final ways:Array<{top:Vector3, foot:Vector3}> = [];

	final resources:Resources;
	final scale:Float;

	/** Creates an empty room.

		@param resources  The application's, the pieces loaded.
		@param scale  The kit's unit, in meters. */
	public function new(resources:Resources, scale:Float) {
		super();
		this.resources = resources;
		this.scale = scale;
		transform.scale.set(scale, scale, scale);
	}

	// Builds the navigation mesh, once the room is whole.
	function finish():Void {
		var agent = Data.shared.agent;
		navigation = new NavigationMesh3d(this, {
			radius: agent.radius,
			height: agent.height,
			stepHeight: agent.step_height,
			maxSlope: agent.max_slope_degrees * Math.PI / 180
		});
	}

	function addWay(top:Array<Float>, foot:Array<Float>):Void
		ways.push({
			top: new Vector3(top[0] * scale, top[1] * scale, top[2] * scale),
			foot: new Vector3(foot[0] * scale, foot[1] * scale, foot[2] * scale)
		});

	function piece(name:String, x:Float, y:Float, z:Float, yaw:Float):Void {
		var model = add(new Model3d(resources.loadModelData('assets/dungeon/$name.gltf.glb')));
		model.transform.position.set(x, y, z);
		model.transform.rotation.set(0, Math.sin(yaw / 2), 0, Math.cos(yaw / 2));
		model.createMeshColliders();
	}

	// A solid slab drawn in a color, down along +z from the middle of its top edge, on the surface walked on, to the floor below.
	function ramp(width:Float, degrees:Float, x:Float, y:Float, z:Float, thickness:Float, color:Int):Void {
		var angle = degrees * Math.PI / 180;
		block(width, thickness, y / Math.sin(angle), color, x, y / 2 - thickness / 2 * Math.cos(angle),
			z + y / Math.tan(angle) / 2 - thickness / 2 * Math.sin(angle), angle);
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
