import wgf.*;

/** What a monster is doing. **/
enum abstract Doing(Int) {
	var IDLE;
	var CHASING;
	var ATTACKING;
}

/**
	A monster: it runs to the hero along a path on the navmesh, and attacks within reach.

	The path is found again every REPATH ticks, each monster on its own tick, so the searches are spread. Monsters don't go around one
	another yet: that is the steering libwgf doesn't have.
**/
class Monster extends Walker {
	public static inline final SPEED = 3.4;
	static inline final REACH = 1.3;
	static inline final REPATH = 30;
	static inline final FADE = 0.2;
	// Run_Forward's own speed (docs/SPEC.md, M1).
	static inline final RUN_CLIP_SPEED = 4.29;
	static inline final MOST_CORNERS = 32;
	static final PREFIX = "CharacterArmature|";
	static final found:Array<Float> = [for (_ in 0...3 * MOST_CORNERS) 0.0];

	public var doing(default, null) = IDLE;

	/** The attacks begun so far. **/
	public var attacks(default, null) = 0;

	final index:Int;
	final path:Array<Float> = [for (_ in 0...3 * MOST_CORNERS) 0.0];
	var corners = 0;
	var corner = 0;
	var idle = -1;
	var run = -1;
	var attack = -1;

	public function new(layer:Layer3d, mesh:Mesh, clips:Mesh, index:Int, x:Float, feet:Float, z:Float) {
		super(layer, mesh, clips, x, feet, z);
		this.index = index;
	}

	override function start() {
		super.start();
		idle = body.findAnimation(PREFIX + "Idle");
		run = body.findAnimation(PREFIX + "Run_Forward");
		attack = body.findAnimation(PREFIX + (index % 2 == 0 ? "Punch_Right" : "Punch_Left"));
		body.setAnimationLoop(true);
		body.playAnimation(idle, 0);
		// The pack doesn't step in time.
		body.setAnimationTime(index * 0.37 % body.getAnimationDuration(idle));
	}

	/** Chases and attacks, once a tick. **/
	public function tick(nav:Navmesh, hero:Walker, ticks:Int, delta:Float) {
		look();
		final hx = hero.x - x, hz = hero.z - z;
		final near = hx * hx + hz * hz < REACH * REACH && Math.abs(hero.y - y) < 1;
		if (doing == ATTACKING) {
			move(0, 0);
			turn(Math.atan2(hx, hz), delta);
			if (body.getAnimationState() == PlayState.COMPLETE)
				become(near ? ATTACKING : CHASING);
			return;
		}
		if (near) {
			move(0, 0);
			become(ATTACKING);
			return;
		}
		if ((ticks + index) % REPATH == 0) {
			corners = nav.findPath(x, y - Walker.HEIGHT / 2, z, hero.x, hero.y - Walker.HEIGHT / 2, hero.z, found);
			for (i in 0...3 * corners)
				path[i] = found[i];
			corner = 1;
		}
		var dx = 0.0, dz = 0.0, distance = 0.0;
		while (corner < corners) {
			dx = path[3 * corner] - x;
			dz = path[3 * corner + 2] - z;
			distance = Math.sqrt(dx * dx + dz * dz);
			if (distance >= 0.15)
				break;
			corner++;
		}
		if (corner >= corners) {
			move(0, 0);
			become(IDLE);
			return;
		}
		become(CHASING);
		move(dx / distance * SPEED, dz / distance * SPEED);
		turn(Math.atan2(dx, dz), delta);
	}

	function become(next:Doing) {
		if (next == doing && next != ATTACKING)
			return;
		doing = next;
		if (next == ATTACKING)
			attacks++;
		body.setAnimationLoop(next != ATTACKING);
		body.setAnimationSpeed(next == CHASING ? SPEED / RUN_CLIP_SPEED : 1);
		body.playAnimation(switch next {
			case IDLE: idle;
			case CHASING: run;
			case ATTACKING: attack;
		}, FADE);
	}
}
