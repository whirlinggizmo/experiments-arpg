import wgf.*;

/** What the hero and a monster share: an upright capsule on the level, with a character under it that turns toward a heading. **/
class Walker {
	/** The capsule, which is the navmesh's agent too. **/
	public static final RADIUS = Data.shared.agent.radius;

	public static final HEIGHT = Data.shared.agent.height;

	static inline final GRAVITY = 20.0;
	// A hit's flash: how white it starts, and the seconds it lasts.
	static inline final FLASH = 0.14;
	static inline final FLASHES = 0.14;

	static final place = new Vec3();
	static final velocity = new Vec3();

	public final actor:Arcade3d;
	public var body(default, null):Model;
	public final clips:Mesh;

	/** The capsule's centre, as read by `look`. **/
	public var x(default, null) = 0.0;

	public var y(default, null) = 0.0;
	public var z(default, null) = 0.0;

	/** The heading (radians about y, 0 along +z). **/
	public var facing(default, null) = 0.0;

	/** What stays on it from its blows, for a material that shows it: a whole number, to which the flash is added in the instance value. **/
	public var marks(default, null) = 0.0;

	final turnRate:Float;
	var flash = 0.0;

	/** Creates a walker standing with its feet at a place; it doesn't fall until `start`. **/
	public function new(layer:Layer3d, mesh:Mesh, clips:Mesh, turnRate:Float, x:Float, feet:Float, z:Float) {
		this.turnRate = turnRate;
		actor = Actor.create();
		actor.setParent(layer);
		stand(x, feet, z);
		body = Model.create(mesh);
		this.clips = clips;
		body.setAnimations(clips);
		body.setPosition(0, -HEIGHT / 2, 0);
		body.setParent(actor);
	}

	/** Puts the walker down with its feet at a place. **/
	public function stand(x:Float, feet:Float, z:Float) {
		actor.setPosition(x, feet + HEIGHT / 2 + 0.05, z);
		actor.snap(); // drawn there at once, not on the way from where it was
		look();
	}

	/** Returns whether another walker is within a reach and an arc ahead of a heading, on this walker's floor. **/
	public function reaches(other:Walker, heading:Float, reach:Float, arc_degrees:Float):Bool {
		final dx = other.x - x, dz = other.z - z;
		return dx * dx + dz * dz <= reach * reach && Math.abs(other.y - y) < HEIGHT / 2
			&& Math.abs(Warp.wrap(Math.atan2(dx, dz) - heading)) <= arc_degrees * Math.PI / 360;
	}

	/** Finds a clip by its name in the packs. **/
	public function clip(name:String):Int
		return body.findAnimation(name);

	/** Returns whether the character is loaded, its clips included. **/
	public function isLoaded():Bool
		return body.getChildCount() > 0 && body.getAnimationCount() > 0;

	/** Gives the walker its arcade body, once the level is solid. **/
	public function start() {
		actor.addComponent(Component.ARCADE3D);
		actor.setCapsule(RADIUS, HEIGHT);
		actor.setStepHeight(Data.shared.agent.step_height);
		actor.setGravity(GRAVITY);
		actor.setSolidMask(Room.SOLID);
	}

	/** Lets a hit's flash fade. **/
	function dim(delta:Float) {
		if (flash <= 0)
			return;
		flash = Math.max(0, flash - delta / FLASHES);
		body.setInstanceValue(marks + flash * FLASH);
	}

	/** Sets what stays on it from its blows. **/
	public function mark(value:Float) {
		marks = value;
		body.setInstanceValue(marks + flash * FLASH);
	}

	/** Reads where the walker is. **/
	public function look() {
		actor.getPosition(place);
		x = place.x;
		y = place.y;
		z = place.z;
	}

	/** Sets the velocity across the floor; the fall is kept. **/
	public function move(vx:Float, vz:Float) {
		actor.getVelocity(velocity);
		actor.setVelocity(vx, velocity.y, vz);
	}

	/** Puts another model in the character's place, going on in its clip, and destroys the one before. **/
	function replace(model:Model) {
		model.syncAnimation(body);
		model.setPosition(0, -HEIGHT / 2, 0);
		model.setRotation(0, facing, 0);
		model.setParent(actor);
		model.snap();
		body.destroy(ActorDestroy.DESTROY_CHILDREN);
		body = model;
		body.setInstanceValue(marks + flash * FLASH);
	}

	/** Turns the character toward a heading, at its turn rate. **/
	public function turn(wanted:Float, delta:Float) {
		facing = turned(wanted, delta);
		body.setRotation(0, facing, 0);
	}

	/** Returns the facing after turning toward a heading for a time, at its turn rate. **/
	function turned(wanted:Float, delta:Float):Float {
		final by = Warp.wrap(wanted - facing), most = turnRate * delta;
		return Warp.wrap(facing + (by > most ? most : by < -most ? -most : by));
	}
}
