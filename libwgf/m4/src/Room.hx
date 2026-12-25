import wgf.*;

/**
	M4's hall, as assets/m4.json has it. What is drawn isn't what is solid: the walls' faces are shells, and the props have thousands of
	triangles, so the monsters and the hero meet the file's boxes, which aren't drawn.
**/
class Room {
	/** The collision layer of what is solid: the boxes, the floor under them, and the near walls. **/
	public static inline final SOLID = 1;

	public final nav:Navmesh;

	final pieces:Array<Mesh> = [];
	final layer:Layer3d;
	// The walls inside the hall by their number: their pieces, their boxes, and how much of each is drawn, 1 for the whole.
	final fading:Map<Int, {models:Array<Model>, boxes:Array<Keep.Box>, share:Float}> = [];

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
			if (p.fades != null)
				wall(p.fades).models.push(model);
			else
				model.setShadowCasting(false);
		}
		for (b in data.solids)
			if (b.fades != null)
				wall(b.fades).boxes.push(b);
		// What burns doesn't shadow its own light.
		for (p in data.props) {
			final model = piece(p);
			if (Reflect.hasField(data.flames, p.piece))
				model.setShadowCasting(false);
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

	function wall(number:Int) {
		if (!fading.exists(number))
			fading[number] = {models: [], boxes: [], share: 1.0};
		return fading[number];
	}

	/** Fades the walls between the camera and the hero, whose middle is at (`x`, `y`, `z`), and brings the others back. **/
	public function fade(delta:Float, camera:Vec3, x:Float, y:Float, z:Float) {
		final to = Keep.shared.fade;
		for (one in fading) {
			var hides = false;
			for (b in one.boxes)
				for (up in [-0.7, 0, 0.8])
					hides = hides || meets(b, camera, x, y + up, z);
			final share = hides ? Math.max(to.alpha, one.share - delta / to.seconds) : Math.min(1, one.share + delta / to.seconds);
			if (share == one.share)
				continue;
			one.share = share;
			for (model in one.models)
				model.setTint(Color.make(255, 255, 255, Math.round(share * 255)));
		}
	}

	// Whether the straight way from the camera to a place meets a box, widened by the hero's radius.
	static function meets(b:Keep.Box, from:Vec3, x:Float, y:Float, z:Float):Bool {
		final starts = [from.x, from.y, from.z], ends = [x, y, z];
		var near = 0.0, far = 1.0;
		for (i in 0...3) {
			final half = b.size[i] / 2 + (i == 1 ? 0 : Walker.RADIUS), way = ends[i] - starts[i], off = b.center[i] - starts[i];
			if (Math.abs(way) < 1e-6) {
				if (Math.abs(off) > half)
					return false;
				continue;
			}
			final a = (off - half) / way, c = (off + half) / way;
			near = Math.max(near, Math.min(a, c));
			far = Math.min(far, Math.max(a, c));
		}
		// One that the hero's own place is in, widened, hides nothing: the hero stands before it.
		return near < far && near < 0.98;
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
