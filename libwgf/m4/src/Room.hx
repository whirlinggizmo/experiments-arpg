import wgf.*;

/**
	M4's hall, as assets/m4.json has it. What is drawn isn't what is solid: the walls' faces are shells, and the props have thousands of
	triangles, so the monsters and the hero meet the file's boxes, which aren't drawn. A wall inside the hall has a hole in it where it would hide the hero.
**/
class Room {
	/** The collision layer of what is solid: the boxes, the floor under them, and the near walls. **/
	public static inline final SOLID = 1;

	public final nav:Navmesh;

	final pieces:Array<Mesh> = [];
	final layer:Layer3d;
	// The pieces that open where they hide the hero, each with whether it is a torch's holder, and the hole's materials.
	final opening:Array<{model:Model, holder:Bool}> = [];
	final holes:Array<Material> = [];
	// The camera and the hero's middle, as of the last frame shown.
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
			if (p.opens == true)
				opening.push({model: model, holder: false});
			else
				model.setShadowCasting(false);
		}
		for (p in data.props) {
			final model = piece(p);
			// What burns doesn't shadow its own light.
			if (Reflect.hasField(data.flames, p.piece))
				model.setShadowCasting(false);
			if (p.opens == true)
				opening.push({model: model, holder: true});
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
	}

	/** Returns whether every piece is loaded and the navmesh is built. **/
	public function isReady():Bool {
		for (mesh in pieces)
			if (Resource.getStatus(mesh) == ResourceStatus.PENDING)
				return false;
		return Resource.getStatus(nav) == ResourceStatus.READY;
	}

	/** Gives the pieces that open the hole's material (shaders/wall.glsl), once their files are loaded. **/
	public function start() {
		final shader = Shader.create("shaders/wall.wgfshader"), made:Map<String, Material> = [];
		for (piece in opening)
			dress(piece.model, shader, piece.holder ? 1 : 0, made);
		Resource.release(shader);
	}

	// Draws every part of a file's tree with the hole's shader, with that part's own textures.
	function dress(actor:Actor, shader:Shader, metal:Float, made:Map<String, Material>) {
		for (i in 0...actor.getChildCount()) {
			final child = actor.getChild(i);
			dress(child, shader, metal, made);
			if (child.getKind() != ActorKind.MODEL || (child : Model).getMesh().isNone())
				continue;
			final model:Model = child, mesh = model.getMesh();
			for (slot in 0...mesh.getMaterialCount()) {
				final key = '${(mesh : Int)}:$slot';
				if (!made.exists(key)) {
					final own = mesh.getMaterial(slot), material = Material.createCustom(shader);
					for (name => from in ["color_tex" => "base_color_texture", "normal_tex" => "normal_texture", "surface_tex" => "metallic_roughness_texture"]) {
						material.setTexture(name, own.getTexture(from));
						material.setTextureSampling(name, TextureWrap.REPEAT, TextureWrap.REPEAT, TextureFilter.LINEAR);
					}
					material.setFloat("inner", Keep.shared.hole.inner);
					material.setFloat("outer", Keep.shared.hole.outer);
					material.setFloat("metal", metal);
					made[key] = material;
					holes.push(material);
				}
				model.setMaterial(slot, made[key]);
			}
		}
	}

	/** Opens the walls between the camera and the hero, whose middle is at (`x`, `y`, `z`). **/
	public function show(camera:Vec3, x:Float, y:Float, z:Float) {
		eye.set(camera.x, camera.y, camera.z);
		hero.set(x, y, z);
		for (material in holes)
			material.setVec3("hero", x, y, z);
	}

	/** Returns whether a place is where the hole is whole: in front of the hero, within the hole's inner radius of the line to the camera. **/
	public function isOpen(x:Float, y:Float, z:Float):Bool {
		final wx = hero.x - eye.x, wy = hero.y - eye.y, wz = hero.z - eye.z, far = Math.sqrt(wx * wx + wy * wy + wz * wz);
		if (far < 1e-6)
			return false;
		final px = x - eye.x, py = y - eye.y, pz = z - eye.z, along = (px * wx + py * wy + pz * wz) / far;
		final ox = px - wx * along / far, oy = py - wy * along / far, oz = pz - wz * along / far;
		return along < far && Math.sqrt(ox * ox + oy * oy + oz * oz) < Keep.shared.hole.inner;
	}

	function piece(placed:Keep.Placed):Model {
		final mesh = Mesh.create('keep/${placed.piece}.gltf');
		final model = Model.create(mesh);
		model.setPosition(placed.at[0], placed.at[1], placed.at[2]);
		model.setRotation(0, placed.yaw_degrees * Math.PI / 180, 0);
		model.setParent(layer);
		pieces.push(mesh);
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
