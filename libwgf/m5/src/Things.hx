import Table.State;
import wgf.*;

/** One that stays in the hall and has states, as a chest has. **/
class Thing {
	public final id:String;
	public final x:Float;
	public final z:Float;
	public final yaw:Float;
	public final label:Label;

	/** Its state's name, which is all there is to save of it. **/
	public var state(default, null):String;

	public var model(default, null):Null<Model> = null;

	/** How far it reaches from its middle, and how high it is. **/
	public var radius(default, null) = 0.0;

	public var height(default, null) = 0.0;

	static final low = new Vec3();
	static final high = new Vec3();

	final layer:Layer3d;
	var box:Null<Collider> = null;
	// Its lid's angle in radians, in the state before and now, and the seconds since it changed.
	var lidFrom = 0.0;
	var lid = 0.0;
	var turned = 0.0;

	public function new(layer:Layer3d, id:String, x:Float, z:Float, yaw:Float) {
		final row = Table.shared.things[id];
		this.layer = layer;
		this.id = id;
		this.x = x;
		this.z = z;
		this.yaw = yaw;
		label = new Label(row.name, Color.WHITE);
		state = row.start;
	}

	/** The state's row. **/
	public var row(get, never):State;

	inline function get_row():State
		return Table.shared.things[id].states[state];

	/** Returns the state something done to it leads to, or null. **/
	public function after(what:String):Null<String>
		return row.on == null ? null : row.on[what];

	/** Puts it in a state. **/
	public function enter(name:String) {
		final was = model != null ? row.model : null;
		state = name;
		if (row.model != was) {
			if (model != null)
				model.destroy(ActorDestroy.DESTROY_CHILDREN);
			model = Model.create(Table.mesh(row.model));
			model.setPosition(x, 0, z);
			model.setRotation(0, yaw, 0);
			model.setMaxShadows(Std.int(Quality.number("max_shadows")));
			model.setParent(layer);
			model.getBoundsMin(low);
			model.getBoundsMax(high);
			radius = Math.max(high.x - low.x, high.z - low.z) / 2;
			height = high.y;
		}
		lidFrom = lid;
		lid = (row.lid_degrees ?? 0.0) * Math.PI / 180;
		turned = 0;
		if (box != null)
			box.destroy(ActorDestroy.DESTROY_CHILDREN);
		box = null;
		if (row.solid != null) {
			final size = row.solid;
			box = Actor.create();
			box.setParent(layer);
			box.setPosition(x, size[1] / 2, z);
			box.setRotation(0, yaw, 0);
			box.addComponent(Component.COLLIDER);
			box.setBox(size[0], size[1], size[2]);
			box.setCollisionLayer(Things.SOLID);
		}
	}

	/** Goes on with its lid, which turns about its hinge. **/
	public function show(delta:Float) {
		final look = Table.shared.models[row.model];
		if (look.lid == null || lidFrom == lid)
			return;
		turned += delta;
		final part = Math.min(1, turned / (row.seconds ?? 1e-6)), eased = part * part * (3 - 2 * part), angle = lidFrom + (lid - lidFrom) * eased;
		final cover = model.findNode(look.lid), c = Math.cos(angle), s = -Math.sin(angle);
		model.findNode(look.hinge).getPosition(low);
		cover.setRotation(-angle, 0, 0);
		cover.setPosition(0, low.y - (low.y * c - low.z * s), low.z - (low.y * s + low.z * c));
		if (part == 1)
			lidFrom = lid;
	}
}

/** The things in the hall, where the item table's `places` has them. **/
class Things {
	/** The collision layer of what is solid of them, which stops bodies alone. **/
	public static inline final SOLID = 2;

	public final all:Array<Thing> = [];

	/** The changes of state so far. **/
	public var changes(default, null) = 0;

	final layer:Layer3d;
	final floor:Floor;

	/** Takes the places of the hall's props that stand there, so it comes before the hall. **/
	public function new(layer:Layer3d, floor:Floor) {
		this.layer = layer;
		this.floor = floor;
		for (place in Table.shared.places) {
			final x = place.at[0], z = place.at[2];
			if (!Table.shared.things.exists(place.thing)) {
				Log.message(LogLevel.ERROR, 'items.json: a place names the thing ${place.thing}, which isn\'t there');
				continue;
			}
			all.push(new Thing(layer, place.thing, x, z, place.yaw_degrees * Math.PI / 180));
			for (prop in Keep.shared.props.copy())
				if (Math.abs(prop.at[0] - x) < 0.01 && Math.abs(prop.at[2] - z) < 0.01)
					Keep.shared.props.remove(prop);
		}
	}

	/** Puts each in its first state, once the files are loaded. **/
	public function start() {
		for (thing in all) {
			for (state in Table.shared.things[thing.id].states)
				Room.dull(Table.mesh(state.model));
			thing.enter(thing.state);
		}
	}

	/** Draws them as Quality has it. **/
	public function apply() {
		for (thing in all) {
			thing.model.setMaxShadows(Std.int(Quality.number("max_shadows")));
			for (state in Table.shared.things[thing.id].states)
				Room.dull(Table.mesh(state.model));
		}
	}

	/** Has something done to one: "use" or "hit". Returns whether that did anything. **/
	public function act(thing:Thing, what:String):Bool {
		final next = thing.after(what);
		if (next == null)
			return false;
		thing.enter(next);
		changes++;
		final front = thing.radius + 0.35;
		if (thing.row.drops != null)
			floor.roll(thing.row.drops, thing.x + Math.sin(thing.yaw) * front, thing.z + Math.cos(thing.yaw) * front);
		return true;
	}

	/** Hits what is around a place, within a radius and an arc about a heading. **/
	public function strike(x:Float, z:Float, radius:Float, heading:Float, arc_degrees:Float) {
		for (thing in all) {
			final dx = thing.x - x, dz = thing.z - z;
			if (Math.sqrt(dx * dx + dz * dz) <= radius + thing.radius
				&& Math.abs(Warp.wrap(Math.atan2(dx, dz) - heading)) <= arc_degrees * Math.PI / 360 + 1e-6)
				act(thing, "hit");
		}
	}

	/** Returns the one a click can use that a ray points at, or null. **/
	public function point(from:Vec3, along:Vec3):Null<Thing> {
		var best = 1.0, found:Null<Thing> = null;
		for (thing in all) {
			if (thing.after("use") == null)
				continue;
			final dx = thing.x - from.x, dy = thing.height / 2 - from.y, dz = thing.z - from.z, t = dx * along.x + dy * along.y + dz * along.z;
			final ox = dx - along.x * t, oy = dy - along.y * t, oz = dz - along.z * t, off = Math.sqrt(ox * ox + oy * oy + oz * oz) / thing.radius;
			if (t > 0 && off < best) {
				best = off;
				found = thing;
			}
		}
		return found;
	}

	public function show(delta:Float)
		for (thing in all)
			thing.show(delta);
}
