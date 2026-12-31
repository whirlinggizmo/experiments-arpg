import helix.gyre.Material3d;
import helix.gyre.Model3d;
import helix.gyre.ResourceHandle;
import helix.gyre.Resources;
import helix.math.Vector3;
import Keep.BoxData;
import Keep.PlacedData;

/** M4's hall (docs/SPEC.md), whole in assets/m4.json. What is drawn doesn't collide: the fighters meet the file's boxes. A wall inside
	it opens where it hides the hero. */
class Hall extends Level {
	/** The light layer of the walls' tops, which the hero's light leaves out. */
	public static inline final TOPS = 2;

	// The seconds the hole opens and closes over.
	static inline final OPENING = .15;
	// A wall piece's box in its own axes: its length, its height and its thickness, its face at 0.
	static final WALL_FROM = [-1., 0, -.4];
	static final WALL_TO = [1., 3.11, .02];
	static final data = Keep.shared;

	final quality:Quality;
	// The walls that open, and the materials with a hole.
	final opening = [for (wall in data.walls) if (wall.opens == true) wall];
	final holes:Array<Material3d> = [];
	// Each material with a hole, by the one it is of and the way its piece faces.
	final made:Array<{of:ResourceHandle<Material3d>, yaw:Float, handle:ResourceHandle<Material3d>}> = [];
	// The materials whose metalness was changed, once each.
	final dulled:Array<Material3d> = [];
	var opened = 0.;
	final eye = new Vector3();
	final hero = new Vector3();

	/** Loads the pieces, for a scene's preload.

		@param resources  The application's. */
	public static function load(resources:Resources):Void {
		resources.loadModelData(file(data.floor.piece));
		for (placed in data.walls.concat(data.props))
			resources.loadModelData(file(placed.piece));
	}

	/** Creates the hall.

		@param resources  The application's, the pieces loaded.
		@param quality  The settings it is drawn with. */
	public function new(resources:Resources, quality:Quality) {
		super(resources, 1);
		this.quality = quality;
		var floor = data.floor;
		var x = floor.from[0];
		while (x <= floor.to[0]) {
			var z = floor.from[2];
			while (z <= floor.to[2]) {
				place({piece: floor.piece, at: [x, floor.from[1], z], yaw_degrees: 0}).castShadowType = None;
				z += floor.size;
			}
			x += floor.size;
		}
		for (wall in data.walls)
			addWall(wall);
		for (prop in data.props) {
			var model = place(prop);
			// What burns doesn't shadow its own light.
			if (data.flames.exists(prop.piece))
				model.castShadowType = None;
			for (mesh in model.meshes)
				dull(mesh.materialHandle.resource);
			if (prop.opens == true)
				cut(model, prop.yaw_degrees);
		}
		var half = floor.size / 2,
			width = floor.to[0] - floor.from[0] + floor.size,
			depth = floor.to[2] - floor.from[2] + floor.size;
		box({center: [(floor.from[0] + floor.to[0]) / 2, -.5, (floor.from[2] + floor.to[2]) / 2], size: [width, 1, depth]});
		for (each in data.solids)
			box(each);
		for (each in data.unseen)
			box(each);
		finish();
	}

	/** Opens the walls that hide the hero from the camera, and closes them once none does.

		@param delta  The frame's seconds.
		@param camera  The camera's place.
		@param middle  The hero's middle. */
	public function open(delta:Float, camera:Vector3, middle:Vector3):Void {
		eye.copyFrom(camera);
		hero.copyFrom(middle);
		opened = isHidden() ? Math.min(1, opened + delta / OPENING) : Math.max(0, opened - delta / OPENING);
		for (material in holes) {
			material.setShaderValue("hero", hero.x, hero.y, hero.z);
			material.setShaderValue("opened", opened);
		}
	}

	/** Returns whether a place on a piece is in the open hole.

		@param x  The place's x.
		@param y  Its y.
		@param z  Its z.
		@param yaw  The way the piece faces, in degrees.
		@return  True when the hole is there. */
	public function isOpen(x:Float, y:Float, z:Float, yaw:Float):Bool {
		var fx = facingX(yaw), fz = facingZ(yaw);
		if (opened < .5 || ((x - hero.x) * fx + (z - hero.z) * fz) * ((eye.x - hero.x) * fx + (eye.z - hero.z) * fz) <= 0)
			return false;
		var wx = hero.x - eye.x, wy = hero.y - eye.y, wz = hero.z - eye.z, far = Math.sqrt(wx * wx + wy * wy + wz * wz);
		var px = x - eye.x, py = y - eye.y, pz = z - eye.z, along = (px * wx + py * wy + pz * wz) / far;
		var ox = px - wx * along / far, oy = py - wy * along / far, oz = pz - wz * along / far;
		return Math.sqrt(ox * ox + oy * oy + oz * oz) < (data.hole.inner + data.hole.outer) / 2;
	}

	static function file(piece:String):String
		return 'assets/keep/$piece.gltf';

	function place(placed:PlacedData):Model3d {
		var model = add(new Model3d(resources.loadModelData(file(placed.piece))));
		var half = placed.yaw_degrees * Math.PI / 360;
		model.transform.position.set(placed.at[0], placed.at[1], placed.at[2]);
		model.transform.rotation.set(0, Math.sin(half), 0, Math.cos(half));
		return model;
	}

	// A wall, its top a model of its own, as a model is in light layers whole. The outer walls don't cast.
	function addWall(wall:PlacedData):Void {
		var top = wall.piece + "_Top", body = place(wall);
		var parts = [body];
		if (Lambda.exists(body.meshes, mesh -> mesh.name == top)) {
			var over = place(wall);
			over.lightLayers = TOPS;
			for (mesh in over.meshes)
				mesh.visible = mesh.name == top;
			for (mesh in body.meshes)
				mesh.visible = mesh.name != top;
			parts.push(over);
		}
		for (model in parts)
			if (wall.opens == true)
				cut(model, wall.yaw_degrees);
			else
				model.castShadowType = None;
	}

	// A piece's materials replaced by ones with the hole.
	function cut(model:Model3d, yaw:Float):Void
		for (mesh in model.meshes) {
			var found = Lambda.find(made, one -> one.of == mesh.materialHandle && one.yaw == yaw);
			if (found == null) {
				var handle = resources.cloneMaterial3d(mesh.materialHandle, resources.createShader(Material3d.compileSurface("wall.glsl")));
				var material = handle.resource;
				material.setShaderValue("inner", data.hole.inner);
				material.setShaderValue("outer", data.hole.outer);
				material.setShaderValue("facingX", facingX(yaw));
				material.setShaderValue("facingZ", facingZ(yaw));
				holes.push(material);
				made.push(found = {of: mesh.materialHandle, yaw: yaw, handle: handle});
			}
			mesh.materialHandle = found.handle;
		}

	/** Sets a prop's metalness as the graphics settings have it, once.

		@param material  The prop's material. */
	public function dull(material:Material3d):Void
		if (!dulled.contains(material)) {
			dulled.push(material);
			material.metallic *= quality.metal;
		}

	function box(b:BoxData):Void
		solid(b.size[0], b.size[1], b.size[2], b.center[0], b.center[1], b.center[2], 0);

	// Whether a wall is between the camera and at least two of the hero's middle, feet, head and sides.
	function isHidden():Bool {
		var agent = Data.shared.agent;
		var wx = hero.x - eye.x, wz = hero.z - eye.z, long = Math.max(1e-6, Math.sqrt(wx * wx + wz * wz)), half = agent.height / 2 - .1;
		var sx = -wz / long * agent.radius, sz = wx / long * agent.radius;
		var hidden = 0;
		for (p in [[0., 0, 0], [0., -half, 0], [0., half, 0], [sx, 0, sz], [-sx, 0, -sz]])
			if (Lambda.exists(opening, wall -> crosses(wall, hero.x + p[0], hero.y + p[1], hero.z + p[2])))
				hidden++;
		return hidden >= 2;
	}

	// Whether the straight line from the camera to a place goes through a wall's box, in the wall's own axes.
	function crosses(wall:PlacedData, x:Float, y:Float, z:Float):Bool {
		var fx = facingX(wall.yaw_degrees), fz = facingZ(wall.yaw_degrees);
		var ex = eye.x - wall.at[0], ey = eye.y - wall.at[1], ez = eye.z - wall.at[2], dx = x - eye.x, dy = y - eye.y, dz = z - eye.z;
		var from = [ex * fz - ez * fx, ey, ex * fx + ez * fz], way = [dx * fz - dz * fx, dy, dx * fx + dz * fz];
		var enters = 0., leaves = 1.;
		for (k in 0...3) {
			if (Math.abs(way[k]) < 1e-9) {
				if (from[k] < WALL_FROM[k] || from[k] > WALL_TO[k])
					return false;
				continue;
			}
			var a = (WALL_FROM[k] - from[k]) / way[k], b = (WALL_TO[k] - from[k]) / way[k];
			enters = Math.max(enters, Math.min(a, b));
			leaves = Math.min(leaves, Math.max(a, b));
		}
		return enters < leaves;
	}

	static function facingX(yaw:Float):Float
		return Math.sin(yaw * Math.PI / 180);

	static function facingZ(yaw:Float):Float
		return Math.cos(yaw * Math.PI / 180);
}
