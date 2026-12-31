import helix.geometry.Ray3d;
import helix.gyre.BoxShape;
import helix.gyre.Collider3d;
import helix.gyre.Material3d;
import helix.gyre.Model3d;
import helix.gyre.Node3d;
import helix.gyre.Resources;
import helix.gyre.SceneLayer3d;
import Labels.Label;
import Table.StateData;

/** The things in the hall that have states, as a chest has, where assets/items.json places them. */
class Things {
	/** The colliders' group of what is solid of them, which stops bodies and doesn't stop shots. */
	public static inline final SOLID = 4;

	/** Gets the things. */
	public final all:Array<Thing> = [];

	final floor:Floor;

	/** Loads their models, for a scene's preload.

		@param resources  The application's. */
	public static function load(resources:Resources):Void
		for (row in Table.shared.things)
			for (state in row.states)
				resources.loadModelData(file(state.model));

	/** Takes the hall's props away where a thing stands, before the hall is built. */
	public static function clearProps():Void {
		var props = Keep.shared.props;
		for (place in Table.shared.places)
			for (prop in props.copy())
				if (Math.abs(prop.at[0] - place.at[0]) < .01 && Math.abs(prop.at[2] - place.at[2]) < .01)
					props.remove(prop);
	}

	/** Places them.

		@param world  The hall's layer.
		@param floor  What lies on the floor, for what falls from them.
		@param labels  The labels.
		@param resources  The application's, the models loaded.
		@param dull  Sets a material's metalness as the hall's. */
	public function new(world:SceneLayer3d, floor:Floor, labels:Labels, resources:Resources, dull:Material3d->Void) {
		this.floor = floor;
		for (place in Table.shared.places)
			all.push(new Thing(world, labels, resources, dull, place.thing, place.at[0], place.at[2], place.yaw_degrees * Math.PI / 180));
	}

	/** Has something done to one.

		@param thing  The thing.
		@param what  What: `use` or `hit`. A state that it doesn't lead from stays. */
	public function act(thing:Thing, what:String):Void {
		var next = thing.after(what);
		if (next == null)
			return;
		thing.enter(next);
		// It falls in front of it.
		var front = thing.radius + .35, drops = thing.row.drops;
		if (drops != null)
			floor.roll(drops, thing.x + Math.sin(thing.yaw) * front, thing.z + Math.cos(thing.yaw) * front);
	}

	/** Hits those within a reach and an arc of a place.

		@param x  The place's x.
		@param z  The place's z.
		@param reach  How far, in meters.
		@param heading  The way, in radians.
		@param arcDegrees  The whole arc, in degrees. */
	public function strike(x:Float, z:Float, reach:Float, heading:Float, arcDegrees:Float):Void
		for (thing in all) {
			var dx = thing.x - x, dz = thing.z - z;
			if (Math.sqrt(dx * dx + dz * dz) <= reach + thing.radius && Math.abs(Warp.wrap(Math.atan2(dx, dz) - heading)) <= arcDegrees * Math.PI / 360)
				act(thing, "hit");
		}

	/** Returns the one that a click can use and a ray points at, or null.

		@param ray  The ray. */
	public function find(ray:Ray3d):Null<Thing> {
		var best = 1., found:Null<Thing> = null, from = ray.origin, along = ray.direction;
		for (thing in all) {
			if (thing.after("use") == null)
				continue;
			var dx = thing.x - from.x, dy = thing.height / 2 - from.y, dz = thing.z - from.z, t = dx * along.x + dy * along.y + dz * along.z;
			var ox = dx - along.x * t, oy = dy - along.y * t, oz = dz - along.z * t;
			var off = Math.sqrt(ox * ox + oy * oy + oz * oz) / thing.radius;
			if (t > 0 && off < best) {
				best = off;
				found = thing;
			}
		}
		return found;
	}

	/** Goes on with what moves of them.

		@param delta  The frame's seconds. */
	public function show(delta:Float):Void
		for (thing in all)
			thing.show(delta);

	/** Returns a model's file, by its name in assets/items.json. */
	public static function file(model:String):String
		return 'assets/${Table.shared.models.get(model).file}';
}

/** One thing: its place, its state's name, and how that looks. */
class Thing {
	public final x:Float;
	public final z:Float;
	public final yaw:Float;

	/** Gets its label, or null while a click can't use it. */
	public var label(default, null):Null<Label> = null;

	/** Gets its state's row. */
	public var row(default, null):StateData;

	/** Gets its model. */
	public var model(default, null):Null<Model3d> = null;

	/** Gets how far it reaches from its middle, in meters. */
	public var radius(default, null) = 0.;

	/** Gets how high it is, in meters. */
	public var height(default, null) = 0.;

	final labels:Labels;
	final resources:Resources;
	final dull:Material3d->Void;
	final id:String;
	final node:Node3d;
	var solid:Null<Collider3d> = null;
	// Its lid's angle in the state before and in this one, in radians, and the seconds since it changed.
	var lidFrom = 0.;
	var lid = 0.;
	var turned = 0.;

	public function new(world:SceneLayer3d, labels:Labels, resources:Resources, dull:Material3d->Void, id:String, x:Float, z:Float, yaw:Float) {
		this.labels = labels;
		this.resources = resources;
		this.dull = dull;
		this.id = id;
		this.x = x;
		this.z = z;
		this.yaw = yaw;
		node = world.root.add(new Node3d());
		node.transform.position.set(x, 0, z);
		node.transform.rotation.set(0, Math.sin(yaw / 2), 0, Math.cos(yaw / 2));
		enter(Table.shared.things.get(id).start);
	}

	/** Returns the state that something done to it leads to, or null. */
	public function after(what:String):Null<String>
		return row.on == null ? null : row.on.get(what);

	/** Puts it in a state.

		@param state  The state's name. */
	public function enter(state:String):Void {
		var before = row, shared = Table.shared.things.get(id);
		row = shared.states.get(state);
		if (before == null || before.model != row.model) {
			if (model != null)
				model.dispose();
			model = new Model3d(resources.loadModelData(Things.file(row.model)));
			for (mesh in model.meshes)
				dull(mesh.materialHandle.resource);
			var box = model.computeBounds();
			radius = Math.max(box.maxX - box.minX, box.maxZ - box.minZ) / 2;
			height = box.maxY;
			node.add(model);
		}
		lidFrom = lid;
		lid = (row.lid_degrees ?? 0.) * Math.PI / 180;
		turned = 0;
		if (solid != null)
			solid.dispose();
		solid = null;
		if (row.solid != null) {
			solid = node.add(new Collider3d(new BoxShape(row.solid[0], row.solid[1], row.solid[2])));
			solid.transform.position.y = row.solid[1] / 2;
			solid.group = Things.SOLID;
		}
		var usable = after("use") != null;
		if (usable && label == null)
			label = labels.add(shared.name, 0xffffffff, x, height + .15, z, false);
		else if (!usable && label != null) {
			labels.remove(label);
			label = null;
		}
	}

	/** Goes on with its lid, which turns about its hinge.

		@param delta  The frame's seconds. */
	public function show(delta:Float):Void {
		if (lidFrom == lid)
			return;
		var look = Table.shared.models.get(row.model);
		turned += delta;
		var part = Math.min(1, turned / (row.seconds ?? 1e-6)), angle = lidFrom + (lid - lidFrom) * part * part * (3 - 2 * part);
		var cover = model.findFileNode(look.lid).transform, hinge = model.findFileNode(look.hinge).transform.position;
		var c = Math.cos(angle), s = -Math.sin(angle);
		cover.rotation.set(Math.sin(-angle / 2), 0, 0, Math.cos(angle / 2));
		cover.position.set(0, hinge.y - (hinge.y * c - hinge.z * s), hinge.z - (hinge.y * s + hinge.z * c));
		if (part == 1)
			lidFrom = lid;
	}
}
