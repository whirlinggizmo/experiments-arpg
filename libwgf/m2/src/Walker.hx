import wgf.*;

/** What the hero and a monster share: an upright capsule on the level, with a character under it that turns toward a heading. **/
class Walker {
	// The capsule, which is the navmesh's agent too: its slope in degrees.
	public static inline final RADIUS = 0.35;
	public static inline final HEIGHT = 1.8;
	public static inline final STEP = 0.4;
	public static inline final SLOPE = 45.0;
	static inline final TURN_RATE = 14.0;
	static inline final GRAVITY = 20.0;

	static final place = new Vec3();
	static final velocity = new Vec3();

	public final actor:Arcade3d;
	public final body:Model;

	/** The capsule's centre, as read by `look`. **/
	public var x(default, null) = 0.0;

	public var y(default, null) = 0.0;
	public var z(default, null) = 0.0;

	/** The heading (radians about y, 0 along +z). **/
	public var facing(default, null) = 0.0;

	/** Creates a walker standing with its feet at a place; it doesn't fall until `start`. **/
	public function new(layer:Layer3d, mesh:Mesh, clips:Mesh, x:Float, feet:Float, z:Float) {
		actor = Actor.create();
		actor.setParent(layer);
		actor.setPosition(x, feet + HEIGHT / 2 + 0.05, z);
		body = Model.create(mesh);
		body.setAnimations(clips);
		body.setPosition(0, -HEIGHT / 2, 0);
		body.setParent(actor);
		look();
	}

	/** Returns whether the character is loaded, its clips included. **/
	public function isLoaded():Bool
		return body.getChildCount() > 0 && body.getAnimationCount() > 0;

	/** Gives the walker its arcade body, once the level is solid. **/
	public function start() {
		actor.addComponent(Component.ARCADE3D);
		actor.setCapsule(RADIUS, HEIGHT);
		actor.setStepHeight(STEP);
		actor.setGravity(GRAVITY);
		actor.setSolidMask(Room.SOLID);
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

	/** Turns the character toward a heading, at TURN_RATE. **/
	public function turn(wanted:Float, delta:Float) {
		final by = Warp.wrap(wanted - facing), most = TURN_RATE * delta;
		facing = Warp.wrap(facing + (by > most ? most : by < -most ? -most : by));
		body.setRotation(0, facing, 0);
	}
}
