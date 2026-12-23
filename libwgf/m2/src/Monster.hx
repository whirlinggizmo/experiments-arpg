import wgf.*;

/** What a monster is doing. **/
enum abstract Doing(Int) {
	var IDLE;
	var CHASING;
	var ATTACKING;
	var RESTING;
	var HURT;
	var DEAD;
	var RISING;
}

/**
	A monster: it runs to the hero along a path on the navmesh, attacks within reach with a lunge, is hurt and dies, and rises from the
	ground at its place. Each tick decides all of it from the seconds it has been at it, not from the clip drawn. Its numbers are assets/m2.json's.

	Monsters don't go around one another yet: that is the steering libwgf doesn't have.
**/
class Monster extends Walker {
	static inline final FADE = 0.2;
	static inline final MOST_CORNERS = 32;
	static final data = Data.shared.monster;
	static final found:Array<Float> = [for (_ in 0...3 * MOST_CORNERS) 0.0];

	public var doing(default, null) = IDLE;

	/** The attacks begun, the blows that hit, and the deaths, so far. **/
	public var attacks(default, null) = 0;

	public var landed(default, null) = 0;
	public var deaths(default, null) = 0;

	final index:Int;
	final home:Array<Float>;
	final path:Array<Float> = [for (_ in 0...3 * MOST_CORNERS) 0.0];
	var corners = 0;
	var corner = 0;
	// Whether it has just appeared: its first path is found at once, the next ones on its own ticks.
	var fresh = true;
	var idle = -1;
	var run = -1;
	var attack = -1;
	var hurt = -1;
	var death = -1;
	var rise = -1;
	final runs:Float;
	var health = data.health;
	// The seconds in what it is doing, and the attack's heading.
	var clock = 0.0;
	var heading = 0.0;

	public function new(layer:Layer3d, mesh:Mesh, clips:Mesh, body:String, index:Int, home:Array<Float>) {
		super(layer, mesh, clips, data.turn_rate, home[0], home[1], home[2]);
		runs = data.run_speed / (body == "male" ? data.clips.run_speed.male : data.clips.run_speed.female);
		this.index = index;
		this.home = home;
	}

	override function start() {
		super.start();
		idle = clip(data.clips.idle);
		run = clip(data.clips.run);
		attack = clip(data.attack.clip);
		hurt = clip(data.hit.clip);
		death = clip(data.death.clips[index % data.death.clips.length]);
		rise = clip(data.rise.clip);
		body.setAnimationLoop(true);
		body.playAnimation(idle, 0);
		// The pack doesn't breathe in time.
		body.setAnimationTime(index * 0.37 % body.getAnimationDuration(idle));
	}

	/** Returns whether it can be hurt: neither dead nor still rising. **/
	public inline function isAlive():Bool
		return doing != DEAD && doing != RISING;

	/** Runs in place, once a tick, as one of a crowd that is only drawn. **/
	public function march() {
		move(0, 0);
		become(CHASING);
	}

	/** Does a tick's worth: chases, attacks, or waits. **/
	public function tick(nav:Navmesh, hero:Hero, ticks:Int, delta:Float) {
		look();
		final before = clock;
		clock += delta;
		switch doing {
			case DEAD:
				move(0, 0);
				if (clock >= data.death.respawn_seconds) {
					health = data.health;
					stand(home[0], home[1], home[2]);
					corners = 0;
					fresh = true;
					become(RISING);
				}
			case RISING:
				move(0, 0);
				if (clock >= data.rise.seconds)
					become(CHASING);
			case HURT:
				move(0, 0);
				if (clock >= data.hit.seconds)
					become(CHASING);
			case ATTACKING:
				lunge(hero, delta);
				if (before < data.attack.hit_seconds && clock >= data.attack.hit_seconds
					&& reaches(hero, heading, data.attack.reach, data.attack.arc_degrees)) {
					landed++;
					hero.harm(data.attack.damage);
				}
				if (clock >= data.attack.end_seconds)
					become(RESTING);
			case RESTING:
				move(0, 0);
				turn(Math.atan2(hero.x - x, hero.z - z), delta);
				if (clock >= data.attack.rest_seconds)
					become(CHASING);
			case IDLE, CHASING:
				if (reaches(hero, facing, data.attack.start_distance, 360)) {
					// Faces the hero first, then commits to the heading.
					move(0, 0);
					heading = Math.atan2(hero.x - x, hero.z - z);
					turn(heading, delta);
					if (Math.abs(Warp.wrap(heading - facing)) < 0.1)
						become(ATTACKING);
				} else
					chase(nav, hero, ticks, delta);
		}
	}

	/** Hurts the monster, and returns whether that killed it. **/
	public function harm(damage:Float):Bool {
		health -= damage;
		if (health > 0) {
			become(HURT);
			return false;
		}
		deaths++;
		become(DEAD);
		return true;
	}

	function chase(nav:Navmesh, hero:Hero, ticks:Int, delta:Float) {
		if (fresh || (ticks + index) % data.path_ticks == 0) {
			fresh = false;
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
		move(dx / distance * data.run_speed, dz / distance * data.run_speed);
		turn(Math.atan2(dx, dz), delta);
	}

	// Moves by the lunge's distance over this tick, along the attack's heading; the arcade body stops it at a wall, and the hero stops
	// it two radii away.
	function lunge(hero:Hero, delta:Float) {
		final dx = hero.x - x, dz = hero.z - z;
		final by = Math.min(lunged(clock) - lunged(clock - delta), Math.max(0, Math.sqrt(dx * dx + dz * dz) - 2 * Walker.RADIUS));
		move(Math.sin(heading) * by / delta, Math.cos(heading) * by / delta);
	}

	// The lunge's distance so far at a time, linear between its pairs.
	static function lunged(time:Float):Float {
		final pairs = data.attack.lunge;
		if (time <= pairs[0][0])
			return pairs[0][1];
		for (i in 1...pairs.length)
			if (time < pairs[i][0]) {
				final a = pairs[i - 1], b = pairs[i];
				return a[1] + (b[1] - a[1]) * (time - a[0]) / (b[0] - a[0]);
			}
		return pairs[pairs.length - 1][1];
	}

	// The states' table: each one's clip, its speed, and whether it loops.
	function become(next:Doing) {
		if (next == doing && next != HURT)
			return;
		final fade = doing == DEAD ? 0 : FADE; // back at its place, it stands at once
		doing = next;
		clock = 0;
		if (next == ATTACKING)
			attacks++;
		final loops = next == IDLE || next == CHASING || next == RESTING;
		body.playAnimation(switch next {
			case IDLE, RESTING: idle;
			case CHASING: run;
			case ATTACKING: attack;
			case HURT: hurt;
			case DEAD: death;
			case RISING: rise;
		}, fade);
		body.setAnimationLoop(loops);
		body.setAnimationTimeScale(next == CHASING ? runs : next == RISING ? data.rise.time_scale : 1);
		if (!loops)
			body.setAnimationTime(0);
	}
}
