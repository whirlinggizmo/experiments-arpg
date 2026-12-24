import wgf.*;

/**
	M2's room: M1's floors and outer walls (docs/SPEC.md), and the stairs and the walls inside that assets/m2.json places. Its pieces
	are placed in the kit's units, under an actor scaled by the file's scale.
**/
class Room {
	/** The collision layer of what is solid: the level's mesh and the near wall's box. **/
	public static inline final SOLID = 1;

	public final nav:Navmesh;

	/** The ways between the floors, each its top's place and its foot's. **/
	public final stairs:Array<{top:Array<Float>, foot:Array<Float>}> = [];

	final level:Actor;
	final pieces:Array<Mesh> = [];

	public function new(layer:Layer3d) {
		final data = Data.shared.room, scale = data.scale;
		level = Actor.create();
		level.setName("level");
		level.setScale(scale, scale, scale);
		level.setParent(layer);
		var x = -18;
		while (x <= 18) {
			var z = -12;
			while (z <= 12) {
				piece("floor_tile_large", x, z < -6 ? 4 : 0, z, 0);
				z += 4;
			}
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
		for (p in data.pieces)
{
			piece(p.piece, p.at[0], p.at[1], p.at[2], p.yaw_degrees * Math.PI / 180);
			if (StringTools.startsWith(p.piece, "stairs"))
				stairs.push({top: [p.at[0] * scale, 4 * scale, (p.at[2] - 1) * scale], foot: [p.at[0] * scale, 0, (p.at[2] + 5) * scale]});
		}
		// The raised floor's block, under its tiles.
		block(40, 4, 8, 0x83868e, 0, 2, -10, 0);
		// A ramp of 25 degrees, 4 wide, up to the raised floor's edge.
		final angle = 25 * Math.PI / 180, thickness = 0.4;
		final length = 4 / Math.sin(angle), run = 4 / Math.tan(angle);
		block(4, thickness, length, 0x9397a0, data.ramp_x, 2 - thickness / 2 * Math.cos(angle),
			-6 + run / 2 - thickness / 2 * Math.sin(angle), angle);

		stairs.push({top: [data.ramp_x * scale, 4 * scale, -7 * scale], foot: [data.ramp_x * scale, 0, (-5 + run) * scale]});

		final solid:Collider = level;
		level.addComponent(Component.COLLIDER);
		solid.setMesh();
		solid.setCollisionLayer(SOLID);
		// The near wall isn't drawn, so the camera sees in: a box alone, in meters.
		final near:Collider = Actor.create();
		near.setParent(layer);
		near.setPosition(0, 2 * scale, 14.5 * scale);
		near.addComponent(Component.COLLIDER);
		near.setBox(40 * scale, 4 * scale, scale);
		near.setCollisionLayer(SOLID);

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

	// A solid box in a color (0xRRGGBB, sRGB), tilted about x.
	function block(width:Float, height:Float, depth:Float, color:Int, x:Float, y:Float, z:Float, tilt:Float) {
		final mesh = Mesh.createCube(width, height, depth);
		final model = Model.create(mesh);
		Resource.release(mesh);
		final material = Material.create(MaterialShading.PBR);
		material.setColor("base_color", Color.make(color >> 16 & 255, color >> 8 & 255, color & 255, 255));
		material.setFloat("metallic", 0);
		material.setFloat("roughness", 0.9);
		model.setMaterial(-1, material);
		Resource.release(material);
		model.setPosition(x, y, z);
		model.setRotation(tilt, 0, 0);
		model.setParent(level);
	}
}
