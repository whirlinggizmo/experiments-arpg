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

/** How a chasing monster gets about, by how fast it really goes. **/
enum abstract Gait(Int) {
	var STANDS;
	var WALKS;
	var RUNS;
}

/**
	A monster: it runs to the hero as one of the navmesh's crowd, which goes around the others and takes another stair when one is full, attacks within reach with a lunge, is hurt
	and dies, and rises from the ground at its place. Each tick decides all of it from the seconds it has been at it, not from the clip drawn. Its numbers are assets/m2.json's.

	The crowd steers it only while it chases. Otherwise its velocity is its own, and the others still go around it; the dead aren't in it.
**/
class Monster extends Walker {
	static inline final FADE = 0.2;
	static inline final STRUCK = 0.05;
	// A gait begins at the first speed and ends at the second (m/s), so one near the edge doesn't flicker; and it is held a while.
	static inline final WALKS_FROM = 0.2;
	static inline final STANDS_BELOW = 0.1;
	static inline final RUNS_FROM = 1.9;
	static inline final WALKS_BELOW = 1.5;
	static inline final HELD = 0.25;
	// The seconds its speed and heading are smoothed over: the crowd pushes it about from tick to tick.
	static inline final SMOOTHING = 0.15;
	// The angle under which a chasing one turns more slowly (radians).
	static inline final TURNS = 0.6;
	static final data = Data.shared.monster;

	public var doing(default, null) = IDLE;

	/** The attacks begun, the blows that hit, and the deaths, so far. **/
	public var attacks(default, null) = 0;

	public var landed(default, null) = 0;
	public var deaths(default, null) = 0;

	final pack:Array<Monster>;
	final index:Int;
	final home:Array<Float>;
	final agent:NavAgent;
	var joined = false;
	var idle = -1;
	var walk = -1;
	var run = -1;
	var attack = -1;
	var hurt = -1;
	var death = -1;
	var rise = -1;
	final runSpeed:Float;
	var gait = STANDS;
	var held = 0.0;
	// Its smoothed velocity, from where it really went.
	var goesX = 0.0;
	var goesZ = 0.0;
	var health = data.health;
	/** The seconds in what it is doing. **/
	public var clock(default, null) = 0.0;

	// The attack's heading.
	var heading = 0.0;

	public function new(layer:Layer3d, mesh:Mesh, clips:Mesh, body:String, pack:Array<Monster>, index:Int, home:Array<Float>) {
		super(layer, mesh, clips, data.turn_rate, home[0], home[1], home[2]);
		runSpeed = body == "male" ? data.clips.run_speed.male : data.clips.run_speed.female;
		agent = actor;
		this.pack = pack;
		this.index = index;
		this.home = home;
	}

	override function start() {
		super.start();
		idle = clip(data.clips.idle);
		walk = clip(data.clips.walk);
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

	/** Returns the part of its health it has lost, 0 to 1. **/
	public inline function lost():Float
		return Math.min(1, 1 - health / data.health);

	/** Runs in place, once a tick, as one of a crowd that is only drawn. **/
	public function march() {
		move(0, 0);
		if (gait != RUNS) {
			go(RUNS);
			body.setAnimationTimeScale(data.run_speed / runSpeed);
		}
	}

	/** Does a tick's worth: chases, attacks, or waits. **/
	public function tick(room:Room, hero:Hero, delta:Float) {
		final wasX = x, wasZ = z;
		look();
		final share = Math.min(1, delta / SMOOTHING);
		goesX += ((x - wasX) / delta - goesX) * share;
		goesZ += ((z - wasZ) / delta - goesZ) * share;
		if (!joined && doing != DEAD)
			join(room, hero);
		final before = clock;
		clock += delta;
		dim(delta);
		switch doing {
			case DEAD:
				move(0, 0);
				if (clock >= data.death.respawn_seconds) {
					health = data.health;
					stand(home[0], home[1], home[2]);
					goesX = goesZ = 0;
					mark(0);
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
					chase(hero, delta);
		}
	}

	/** Hurts the monster, and returns whether that killed it. **/
	public function harm(damage:Float):Bool {
		health -= damage;
		flash = 1;
		if (health > 0) {
			become(HURT);
			return false;
		}
		deaths++;
		agent.remove();
		joined = false;
		become(DEAD);
		return true;
	}

	function join(room:Room, hero:Hero) {
		joined = true;
		agent.add(room.nav);
		agent.setSteered(false);
		aim(hero);
	}

	// Goes after the hero.
	function aim(hero:Hero) {
		agent.setSpeed(data.run_speed);
		// The crowd's places around the hero are at the reach: just inside where an attack starts.
		agent.setReach(data.attack.start_distance - 0.1);
		agent.setTargetActor(hero.actor);
	}

	// The crowd sets its velocity. Its legs follow how fast it really goes, so its feet don't slide.
	function chase(hero:Hero, delta:Float) {
		become(CHASING);
		final speed = Math.sqrt(goesX * goesX + goesZ * goesZ);
		agent.setSteered(true);
		held += delta;
		if (held >= HELD) {
			final next = speed < (gait == STANDS ? WALKS_FROM : STANDS_BELOW) ? STANDS : speed < (gait == RUNS ? WALKS_BELOW : RUNS_FROM) ? WALKS : RUNS;
			if (next != gait)
				go(next);
		}
		if (gait != STANDS)
			body.setAnimationTimeScale(speed / (gait == RUNS ? runSpeed : data.clips.walk_speed));
		// Held up, it stands and watches the hero; on its way, it faces the way it goes.
		final toward = gait != STANDS ? Math.atan2(goesX, goesZ) : Math.atan2(hero.x - x, hero.z - z);
		turn(toward, delta * Math.min(1, Math.abs(Warp.wrap(toward - facing)) / TURNS));
	}

	// Plays a gait's clip, from a time of its own, so the pack isn't in step.
	function go(next:Gait) {
		gait = next;
		held = 0;
		final clip = switch next {
			case STANDS: idle;
			case WALKS: walk;
			case RUNS: run;
		}
		body.playAnimation(clip, FADE);
		body.setAnimationLoop(true);
		body.setAnimationTimeScale(1);
		body.setAnimationTime(index * 0.37 % body.getAnimationDuration(clip));
	}

	// Moves by itself: the crowd leaves its velocity alone.
	override function move(vx:Float, vz:Float) {
		if (joined)
			agent.setSteered(false);
		super.move(vx, vz);
	}

	// Moves by the lunge's distance over this tick, along the attack's heading; the arcade body stops it at a wall, and it stops
	// itself short of the hero.
	function lunge(hero:Hero, delta:Float) {
		final dx = hero.x - x, dz = hero.z - z;
		final by = Math.min(lunged(clock) - lunged(clock - delta), Math.max(0, Math.sqrt(dx * dx + dz * dz) - data.attack.lunge_stops));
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
		final fade = doing == DEAD ? 0 : next == HURT ? STRUCK : FADE; // struck, it reacts at once; back at its place, it stands at once
		doing = next;
		clock = 0;
		if (next == ATTACKING)
			attacks++;
		if (next == CHASING) {
			go(STANDS);
			held = HELD; // its gait is chosen at once
			return;
		}
		final loops = next == IDLE || next == RESTING;
		body.playAnimation(switch next {
			case IDLE, RESTING, CHASING: idle;
			case ATTACKING: attack;
			case HURT: hurt;
			case DEAD: death;
			case RISING: rise;
		}, fade);
		body.setAnimationLoop(loops);
		body.setAnimationTimeScale(next == RISING ? data.rise.time_scale : 1);
		if (!loops)
			body.setAnimationTime(0);
	}
}
