import wgf.*;

/**
	M3's room, as assets/m3.json has it. Its pieces are placed in the kit's units, under an actor scaled by the file's scale.
**/
class Room {
	/** The collision layer of what is solid: the level's mesh and the near wall's box. **/
	public static inline final SOLID = 1;

	public final nav:Navmesh;

	final level:Actor;
	final pieces:Array<Mesh> = [];

	public function new(layer:Layer3d) {
		final data = Horde.shared.room, scale = data.scale;
		level = Actor.create();
		level.setName("level");
		level.setScale(scale, scale, scale);
		level.setParent(layer);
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
			block(b.size[0], b.size[1], b.size[2], b.color, b.center[0], b.center[1], b.center[2], 0);
		for (ramp in data.ramps) {
			// The top is the middle of the surface's upper edge; the box is centered half its length down and half its thickness under.
			final angle = ramp.degrees * Math.PI / 180, height = ramp.top[1], half = ramp.thickness / 2;
			block(ramp.width, ramp.thickness, height / Math.sin(angle), ramp.color, ramp.top[0], height / 2 - half * Math.cos(angle),
				ramp.top[2] + height / Math.tan(angle) / 2 - half * Math.sin(angle), angle);
		}
		final solid:Collider = level;
		level.addComponent(Component.COLLIDER);
		solid.setMesh();
		solid.setCollisionLayer(SOLID);
		// What isn't drawn, as the near wall, so the camera sees in: a box alone, in meters.
		for (b in data.unseen) {
			final box:Collider = Actor.create();
			box.setParent(layer);
			box.setPosition(b.center[0] * scale, b.center[1] * scale, b.center[2] * scale);
			box.addComponent(Component.COLLIDER);
			box.setBox(b.size[0] * scale, b.size[1] * scale, b.size[2] * scale);
			box.setCollisionLayer(SOLID);
		}

		nav = Navmesh.create();
		final agent = Data.shared.agent;
		nav.setAgent(agent.radius, agent.height, agent.step_height, agent.max_slope_degrees);
		nav.addActor(level);
	}

	/** Returns whether every piece is loaded and the navmesh is built. **/
	public function isReady():Bool {
		for (mesh in pieces)
			if (Resource.getStatus(mesh) == ResourceStatus.PENDING)
				return false;
		return Resource.getStatus(nav) == ResourceStatus.READY;
	}

	function piece(name:String, x:Float, y:Float, z:Float, yaw:Float) {
		final mesh = Mesh.create('dungeon/$name.gltf.glb');
		final model = Model.create(mesh);
		model.setPosition(x, y, z);
		model.setRotation(0, yaw, 0);
		model.setParent(level);
		pieces.push(mesh);
	}

	// A solid box in a color ("#rrggbb", sRGB), tilted about x.
	function block(width:Float, height:Float, depth:Float, color:String, x:Float, y:Float, z:Float, tilt:Float) {
		final mesh = Mesh.createCube(width, height, depth);
		final model = Model.create(mesh);
		Resource.release(mesh);
		final material = Material.create(MaterialShading.PBR);
		material.setColor("base_color", Data.color(color));
		material.setFloat("metallic", 0);
		material.setFloat("roughness", 0.9);
		model.setMaterial(-1, material);
		Resource.release(material);
		model.setPosition(x, y, z);
		model.setRotation(tilt, 0, 0);
		model.setParent(level);
	}
}
