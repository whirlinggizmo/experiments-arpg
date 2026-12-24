import helix.gyre.Body3d;
import helix.gyre.CapsuleShape3d;
import helix.gyre.Model3d;
import helix.gyre.NavigationAgent3d;
import helix.gyre.NavigationMesh3d;

/** What the hero and a monster share: a capsule on the level, a character under it that turns toward a heading, and an agent, so each is
	in the others' way. */
class Fighter extends Body3d {
	static inline final GRAVITY = 20.;

	/** Gets the character, its feet at the capsule's foot. */
	public final model:Model3d;

	/** Gets the agent, which moves a monster and doesn't move the hero. */
	public final agent:NavigationAgent3d;

	/** Gets the heading, in radians about y, 0 along +z. */
	public var facing(default, null) = 0.;

	final turnRate:Float;

	/** Creates a fighter.

		@param model  Its character.
		@param navigation  The level's navigation mesh.
		@param turnRate  The most it turns in a second, in radians. */
	public function new(model:Model3d, navigation:NavigationMesh3d, turnRate:Float) {
		var size = Data.shared.agent;
		super(new CapsuleShape3d(size.radius, size.height));
		this.model = model;
		this.turnRate = turnRate;
		add(model);
		model.transform.position.y = -size.height / 2;
		gravity = GRAVITY;
		stepHeight = size.step_height;
		agent = new NavigationAgent3d(navigation, this);
	}

	/** Places it with its feet at a place, drawn there at once.

		@param feet  The place's x, y and z. */
	public function stand(feet:Array<Float>):Void {
		transform.position.set(feet[0], feet[1] + Data.shared.agent.height / 2 + .05, feet[2]);
		velocity.set(0, 0, 0);
		resetInterpolation();
	}

	/** Returns whether another is within a reach and an arc ahead, on its floor.

		@param other  The other.
		@param heading  The way it reaches.
		@param reach  How far, between their middles, across the ground.
		@param arcDegrees  The whole arc, in degrees.
		@return  Whether it is. */
	public function reaches(other:Fighter, heading:Float, reach:Float, arcDegrees:Float):Bool {
		var a = transform.position, b = other.transform.position;
		var dx = b.x - a.x, dz = b.z - a.z;
		return dx * dx + dz * dz <= reach * reach && Math.abs(b.y - a.y) < Data.shared.agent.height / 2
			&& Math.abs(Warp.wrap(Math.atan2(dx, dz) - heading)) <= arcDegrees * Math.PI / 360;
	}

	/** Returns the heading toward another. */
	public function headingTo(other:Fighter):Float
		return Math.atan2(other.transform.position.x - transform.position.x, other.transform.position.z - transform.position.z);

	// Sets the velocity across the ground.
	function walk(x:Float, z:Float):Void {
		velocity.x = x;
		velocity.z = z;
	}

	// Turns the character toward a heading for a step, at its turn rate, drawn between the steps.
	function turnTo(heading:Float, step:Float):Void {
		var left = Warp.wrap(heading - facing), most = turnRate * step;
		facing = Warp.wrap(facing + (left > most ? most : left < -most ? -most : left));
		model.transform.rotation.set(0, Math.sin(facing / 2), 0, Math.cos(facing / 2));
	}
}
