import wgf.*;

/**
	M2's room: M1's (docs/SPEC.md), a lower floor and a raised one joined by every stair of the kit and a ramp, with walls inside on
	the lower floor for a path to go around. Its pieces are placed in the kit's units, under an actor scaled by SCALE.
**/
class Room {
	public static inline final SCALE = 0.75;

	/** The collision layer of what is solid: the level's mesh and the near wall's box. **/
	public static inline final SOLID = 1;

	static final STAIRS = [
		{name: "stairs", x: -16.5},
		{name: "stairs_narrow", x: -11.0},
		{name: "stairs_walled", x: -5.5},
		{name: "stairs_wide", x: 1.5},
		{name: "stairs_wood", x: 7.65},
		{name: "stairs_wood_decorated", x: 11.95}
	];
	// The walls inside, turned along z.
	static final INSIDE = [{x: -9.0, z: 5.0}, {x: -9.0, z: 9.0}, {x: 9.0, z: 5.0}, {x: 9.0, z: 9.0}];

	public final nav:Navmesh;

	final level:Actor;
	final pieces:Array<Mesh> = [];

	public function new(layer:Layer3d) {
		level = Actor.create();
		level.setName("level");
		level.setScale(SCALE, SCALE, SCALE);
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
		for (wall in INSIDE)
			piece("wall", wall.x, 0, wall.z, Math.PI / 2);
		// The raised floor's block, under its tiles.
		block(40, 4, 8, 0x83868e, 0, 2, -10, 0);
		for (stair in STAIRS)
			piece(stair.name, stair.x, 0, -6, 0);
		// A ramp of 25 degrees, 4 wide, up to the raised floor's edge.
		final angle = 25 * Math.PI / 180, thickness = 0.4;
		final length = 4 / Math.sin(angle), run = 4 / Math.tan(angle);
		block(4, thickness, length, 0x9397a0, 17, 2 - thickness / 2 * Math.cos(angle),
			-6 + run / 2 - thickness / 2 * Math.sin(angle), angle);

		final solid:Collider = level;
		level.addComponent(Component.COLLIDER);
		solid.setMesh();
		solid.setCollisionLayer(SOLID);
		// The near wall isn't drawn, so the camera sees in: a box alone, in meters.
		final near:Collider = Actor.create();
		near.setParent(layer);
		near.setPosition(0, 2 * SCALE, 14.5 * SCALE);
		near.addComponent(Component.COLLIDER);
		near.setBox(40 * SCALE, 4 * SCALE, SCALE);
		near.setCollisionLayer(SOLID);

		nav = Navmesh.create();
		nav.setAgent(Walker.RADIUS, Walker.HEIGHT, Walker.STEP, Walker.SLOPE);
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
