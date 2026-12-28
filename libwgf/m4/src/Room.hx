import wgf.*;

/**
	M4's hall, as assets/m4.json has it. What is drawn isn't what is solid: the walls' faces are shells, and the props have thousands of
	triangles, so the monsters and the hero meet the file's boxes, which aren't drawn. A wall inside the hall has a hole in it where it would hide the hero.
**/
class Room {
	/** The collision layer of what is solid: the boxes, the floor under them, and the near walls. **/
	public static inline final SOLID = 1;

	public final nav:Navmesh;

	// A wall piece's box, in its own axes: its length, height and thickness, its face at 0.
	static final WALL_FROM = [-1.0, 0, -0.4];
	static final WALL_TO = [1.0, 3.11, 0.02];
	static inline final OPENING = 0.15;

	/** The light layer of the walls' tops, which the hero's own light leaves out. What else is drawn is on layer 1. **/
	public static inline final TOPS = 2;

	// The hole's shader, until `start` has given it to the pieces that open.
	final shader = Loads.shader("shaders/wall.wgfshader");
	// The props' files, whose metal is dulled where Quality says so.
	final metals:Array<Mesh> = [];
	final walls:Array<{model:Model, piece:String}> = [];
	final layer:Layer3d;
	// The pieces that open where they hide the hero, each with whether it is a torch's holder, and the hole's materials.
	final opening:Array<{model:Model, holder:Bool, yaw:Float}> = [];
	final holes:Array<Material> = [];
	// Those of the torches' holders, which are metal.
	final holders:Array<Material> = [];
	final pieces:Array<Model> = [];
	var started = false;
	// The camera and the hero's middle, as of the last frame shown.
	// How open the hole is, 0 to 1.
	var shown = 0.0;
	final eye = new Vec3();
	final hero = new Vec3();

	public function new(layer:Layer3d) {
		this.layer = layer;
		final data = Keep.shared, floor = data.floor;
		var x = floor.from[0];
		while (x <= floor.to[0]) {
			var z = floor.from[2];
			while (z <= floor.to[2]) {
				// Nothing is under the floor for it to shadow.
				piece({piece: floor.piece, at: [x, floor.from[1], z], yaw_degrees: 0}).setShadowCasting(false);
				z += floor.size;
			}
			x += floor.size;
		}
		for (p in data.walls) {
			final model = piece(p);
			walls.push({model: model, piece: p.piece});
			if (p.opens == true)
				opening.push({model: model, holder: false, yaw: p.yaw_degrees});
			else
				model.setShadowCasting(false);
		}
		for (p in data.props) {
			final model = piece(p);
			metals.push(model.getMesh());
			// What burns doesn't shadow its own light.
			if (Reflect.hasField(data.flames, p.piece))
				model.setShadowCasting(false);
			if (p.opens == true)
				opening.push({model: model, holder: true, yaw: p.yaw_degrees});
		}

		final level = Actor.create();
		level.setName("level");
		level.setParent(layer);
		final half = floor.size / 2, west = floor.from[0] - half, east = floor.to[0] + half, north = floor.from[2] - half, south = floor.to[2] + half;
		block(level, {center: [(west + east) / 2, -0.5, (north + south) / 2], size: [east - west, 1, south - north]});
		for (b in data.solids)
			block(level, b);
		final solid:Collider = level;
		level.addComponent(Component.COLLIDER);
		solid.setMesh();
		solid.setCollisionLayer(SOLID);
		for (b in data.unseen) {
			final box:Collider = Actor.create();
			box.setParent(layer);
			box.setPosition(b.center[0], b.center[1], b.center[2]);
			box.addComponent(Component.COLLIDER);
			box.setBox(b.size[0], b.size[1], b.size[2]);
			box.setCollisionLayer(SOLID);
		}
		nav = Navmesh.create();
		final agent = Data.shared.agent;
		nav.setAgent(agent.radius, agent.height, agent.step_height, agent.max_slope_degrees);
		nav.addActor(level);
		Loads.add("the navmesh", nav);
	}

	/** Gives the pieces that open the hole's material (shaders/wall.glsl), the walls' tops their light layer, and the props Quality's metalness, once their files are loaded. **/
	public function start() {
		final made:Map<String, Material> = [];
		for (piece in opening)
			dress(piece.model, shader, piece.holder ? Quality.metal : 0, piece.yaw, made);
		Resource.release(shader);
		// The low walls have no top of their own.
		for (wall in walls) {
			final top = wall.model.findNode(wall.piece + "_Top");
			if (!top.isNone())
				(top : Model).setLightLayer(TOPS);
		}
		started = true;
		apply();
	}

	/** Draws the hall as Quality has it. **/
	public function apply() {
		for (model in pieces)
			limit(model);
		if (!started)
			return;
		for (material in holders)
			material.setFloat("metal", Quality.metal);
		for (mesh in metals)
			dull(mesh);
	}

	/** Gives a file's metal the metalness Quality has. **/
	public static function dull(mesh:Mesh)
		for (slot in 0...mesh.getMaterialCount()) {
			final material = mesh.getMaterial(slot);
			if (material.getFloat("metallic") > 0)
				material.setFloat("metallic", Quality.metal);
		}

	// Draws every part of a file's tree with the hole's shader, with that part's own textures.
	function dress(actor:Actor, shader:Shader, metal:Float, yaw:Float, made:Map<String, Material>) {
		for (i in 0...actor.getChildCount()) {
			final child = actor.getChild(i);
			dress(child, shader, metal, yaw, made);
			if (child.getKind() != ActorKind.MODEL || (child : Model).getMesh().isNone())
				continue;
			final model:Model = child, mesh = model.getMesh();
			for (slot in 0...mesh.getMaterialCount()) {
				final key = '${(mesh : Int)}:$slot:$yaw';
				if (!made.exists(key)) {
					final own = mesh.getMaterial(slot), material = Material.createCustom(shader);
					for (name => from in ["color_tex" => "base_color_texture", "normal_tex" => "normal_texture", "surface_tex" => "metallic_roughness_texture"]) {
						material.setTexture(name, own.getTexture(from));
						material.setTextureSampling(name, TextureWrap.REPEAT, TextureWrap.REPEAT, TextureFilter.LINEAR);
					}
					material.setFloat("inner", Keep.shared.hole.inner);
					material.setFloat("outer", Keep.shared.hole.outer);
					material.setFloat("metal", metal);
					material.setFloat("shown", 0);
					material.setVec2("across", acrossX(yaw), acrossZ(yaw));
					made[key] = material;
					holes.push(material);
					if (metal > 0)
						holders.push(material);
				}
				model.setMaterial(slot, made[key]);
			}
		}
	}

	/** Opens the walls that hide the hero, whose middle is at (`x`, `y`, `z`), from the camera, over OPENING seconds, and closes them when none does. **/
	public function show(delta:Float, camera:Vec3, x:Float, y:Float, z:Float) {
		eye.set(camera.x, camera.y, camera.z);
		hero.set(x, y, z);
		shown = isHidden() ? Math.min(1, shown + delta / OPENING) : Math.max(0, shown - delta / OPENING);
		for (material in holes) {
			material.setVec3("hero", x, y, z);
			material.setFloat("shown", shown);
		}
	}

	// Whether a wall is between the camera and at least two of the hero's feet, middle, head and sides.
	function isHidden():Bool {
		final wx = hero.x - eye.x, wz = hero.z - eye.z, long = Math.max(1e-6, Math.sqrt(wx * wx + wz * wz)), half = Walker.HEIGHT / 2 - 0.1;
		final sx = -wz / long * Walker.RADIUS, sz = wx / long * Walker.RADIUS;
		var hidden = 0;
		for (p in [[0, -half, 0], [0.0, 0, 0], [0, half, 0], [sx, 0, sz], [-sx, 0, -sz]])
			for (wall in Keep.shared.walls)
				if (wall.opens == true && isAcross(wall, hero.x + p[0], hero.y + p[1], hero.z + p[2])) {
					hidden++;
					break;
				}
		return hidden >= 2;
	}

	// Whether the straight line from the camera to a place goes through a wall's box, in the wall's own axes.
	function isAcross(wall:Keep.Placed, x:Float, y:Float, z:Float):Bool {
		final yaw = wall.yaw_degrees, ax = acrossZ(yaw), az = -acrossX(yaw), bx = acrossX(yaw), bz = acrossZ(yaw);
		final ex = eye.x - wall.at[0], ey = eye.y - wall.at[1], ez = eye.z - wall.at[2], dx = x - eye.x, dy = y - eye.y, dz = z - eye.z;
		final from = [ex * ax + ez * az, ey, ex * bx + ez * bz], way = [dx * ax + dz * az, dy, dx * bx + dz * bz];
		var enters = 0.0, leaves = 1.0;
		for (i in 0...3) {
			if (Math.abs(way[i]) < 1e-9) {
				if (from[i] < WALL_FROM[i] || from[i] > WALL_TO[i])
					return false;
				continue;
			}
			final a = (WALL_FROM[i] - from[i]) / way[i], b = (WALL_TO[i] - from[i]) / way[i];
			enters = Math.max(enters, Math.min(a, b));
			leaves = Math.min(leaves, Math.max(a, b));
		}
		return enters < leaves;
	}

	// The way a piece turned by `yaw` degrees faces.
	static function acrossX(yaw:Float):Float
		return Math.sin(yaw * Math.PI / 180);

	static function acrossZ(yaw:Float):Float
		return Math.cos(yaw * Math.PI / 180);

	/** Returns whether a place on a wall turned by `yaw` degrees is in the open hole: the wall is on the camera's side of the hero, and the place at least half open. **/
	public function isOpen(x:Float, y:Float, z:Float, yaw:Float):Bool {
		final ax = acrossX(yaw), az = acrossZ(yaw);
		if (shown < 0.5 || ((x - hero.x) * ax + (z - hero.z) * az) * ((eye.x - hero.x) * ax + (eye.z - hero.z) * az) <= 0)
			return false;
		final wx = hero.x - eye.x, wy = hero.y - eye.y, wz = hero.z - eye.z, far = Math.sqrt(wx * wx + wy * wy + wz * wz);
		if (far < 1e-6)
			return false;
		final px = x - eye.x, py = y - eye.y, pz = z - eye.z, along = (px * wx + py * wy + pz * wz) / far;
		final ox = px - wx * along / far, oy = py - wy * along / far, oz = pz - wz * along / far;
		return Math.sqrt(ox * ox + oy * oy + oz * oz) < (Keep.shared.hole.inner + Keep.shared.hole.outer) / 2;
	}

	// Holds a piece to as many lights and shadows as Quality has.
	static function limit(model:Model) {
		model.setMaxLights(Std.int(Quality.number("hall_lights")));
		model.setMaxShadows(Std.int(Quality.number("max_shadows")));
	}

	function piece(placed:Keep.Placed):Model {
		final mesh = Loads.mesh('keep/${placed.piece}.gltf');
		final model = Model.create(mesh);
		model.setPosition(placed.at[0], placed.at[1], placed.at[2]);
		model.setRotation(0, placed.yaw_degrees * Math.PI / 180, 0);
		limit(model);
		pieces.push(model);
		model.setParent(layer);
		return model;
	}

	// A solid box that isn't drawn, under the level.
	static function block(level:Actor, b:Keep.Box) {
		final mesh = Mesh.createCube(b.size[0], b.size[1], b.size[2]);
		final model = Model.create(mesh);
		Resource.release(mesh);
		model.setPosition(b.center[0], b.center[1], b.center[2]);
		model.setVisible(false);
		model.setParent(level);
	}
}
