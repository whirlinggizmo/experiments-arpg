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
	A monster: it runs to the hero as one of the navmesh's crowd, going around the others, attacks within reach with a lunge, is hurt
	and dies, and rises from the ground at its place. Each tick decides all of it from the seconds it has been at it, not from the clip drawn. Its numbers are assets/m2.json's.

	The crowd steers it only while it chases. Otherwise its velocity is its own, and the others still go around it; the dead aren't in it.
**/
class Monster extends Walker {
	static inline final FADE = 0.2;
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
	// Held up by the others for so many seconds, and up to as many more, it goes around to an open place near the hero (one of so many
	// directions at each of these distances) or near itself, for so many seconds at most. The search is Gyre's M2's.
	static inline final PATIENCE = 0.7;
	static inline final DIRECTIONS = 12;
	static final AROUND = [2.6, 4.2, 6.0, 8.0];
	static final ASIDE = [1.6, 3.0];
	static inline final AROUND_SECONDS = 5.0;
	// A place near itself costs as much as so long a way more, and one walked to slowly; none is farther than so far from the hero.
	static inline final ASIDE_COST = 3.0;
	static inline final SHUFFLES = 1.1;
	static inline final MOST_AWAY = 12.0;
	// How far ahead the way there is to be clear, and how near two of the pack are crowded.
	static inline final AHEAD = 1.0;
	static inline final CROWDED = 0.9;
	// How near the place it turns to the hero again, and how far the hero moves for it to do so at once.
	static inline final THERE = 0.6;
	static inline final LEFT = 2.0;
	// One this near the hero, on its floor, waits in the crowd's rings and doesn't go around.
	static inline final WAITS = 4.5;
	// Another stair is preferred to a place near the hero by so long a way, and is worth so many seconds.
	static inline final STAIR_COST = -6.0;
	static inline final STAIR_SECONDS = 8.0;
	static inline final MOST_CORNERS = 32;
	static final way:Array<Float> = [for (_ in 0...3 * MOST_CORNERS) 0.0];
	static var corners = 0;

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
	// The seconds it has been held up, how often it has gone around, the seconds left of doing so, where to, and where the hero was.
	var waited = 0.0;
	var turns = 0;
	var around = 0.0;
	// Whether its way around was cut short, and it is to be sent after the hero again.
	var astray = false;
	// The far end of the stair it goes to, while on its way to the near one; and whether it is on its way to the far one.
	var end:Null<Array<Float>> = null;
	var crossing = false;
	var asideX = 0.0;
	var asideY = 0.0;
	var asideZ = 0.0;
	var asideSpeed = 0.0;
	var heroX = 0.0;
	var heroZ = 0.0;
	var least = 0.0;
	var health = data.health;
	// The seconds in what it is doing, and the attack's heading.
	var clock = 0.0;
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
		switch doing {
			case DEAD:
				move(0, 0);
				if (clock >= data.death.respawn_seconds) {
					health = data.health;
					stand(home[0], home[1], home[2]);
					goesX = goesZ = 0;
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
					chase(room, hero, delta);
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
		around = waited = 0;
		astray = crossing = false;
		end = null;
		agent.setSpeed(data.run_speed);
		// The crowd's places around the hero are at the reach: just inside where an attack starts.
		agent.setReach(data.attack.start_distance - 0.1);
		agent.setTargetActor(hero.actor);
	}

	// The crowd sets its velocity. Its legs follow how fast it really goes, so its feet don't slide.
	function chase(room:Room, hero:Hero, delta:Float) {
		if (astray)
			aim(hero);
		if (around > 0) {
			around -= delta;
			final there = far(x, z, asideX, asideZ) < THERE;
			if (there && end != null) {
				// From the stair's near end, the shortest way may be back to the one it left: it takes this one to its far end.
				asideX = end[0];
				asideY = end[1];
				asideZ = end[2];
				end = null;
				crossing = true;
				around = STAIR_SECONDS;
				agent.setTarget(asideX, asideY, asideZ);
			} else if (around <= 0 || there || (end != null ? Math.abs(hero.y - y) < Walker.HEIGHT / 2 : !crossing
				&& far(hero.x, hero.z, heroX, heroZ) > LEFT))
				aim(hero);
		}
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
		final waits = Math.abs(hero.y - y) < Walker.HEIGHT / 2 && far(x, z, hero.x, hero.z) < WAITS;
		waited = waits || gait == RUNS || around > 0 && gait != STANDS ? 0 : waited + delta;
		if (waited > PATIENCE * (1 + varied(turns))) {
			waited = 0;
			turns++;
			goAround(room, hero);
		}
	}

	// Goes to the best open place near the hero or near itself, or goes on after the hero when there isn't one.
	function goAround(room:Room, hero:Hero) {
		least = Math.POSITIVE_INFINITY;
		for (i in 0...DIRECTIONS) {
			final angle = 2 * Math.PI * (i + varied(turns)) / DIRECTIONS, dx = Math.sin(angle), dz = Math.cos(angle);
			// A side of the hero with fewer on it is worth a longer way.
			final side = 1.5 * crowding(hero.x + dx * data.attack.start_distance, hero.z + dz * data.attack.start_distance);
			for (distance in AROUND)
				consider(room, hero, hero.x + dx * distance, hero.y, hero.z + dz * distance, side + 0.5 * distance, data.run_speed);
			for (distance in ASIDE)
				consider(room, hero, x + dx * distance, y, z + dz * distance, ASIDE_COST, SHUFFLES);
		}
		var seconds = AROUND_SECONDS;
		end = null;
		crossing = false;
		if (Math.abs(hero.y - y) > Walker.HEIGHT / 2) {
			// The shortest way is by the stair they all take: another one's near end is a place to go by.
			final up = y > hero.y;
			for (stair in room.stairs) {
				final near = up ? stair.top : stair.foot, beyond = up ? stair.foot : stair.top;
				final before = least;
				consider(room, hero, near[0], near[1] + Walker.HEIGHT / 2, near[2],
					STAIR_COST + 0.3 * far(beyond[0], beyond[2], hero.x, hero.z) + crowding(beyond[0], beyond[2]), data.run_speed, true);
				if (least < before) {
					seconds = STAIR_SECONDS;
					end = beyond;
				}
			}
		}
		if (least == Math.POSITIVE_INFINITY) {
			aim(hero);
			return;
		}
		heroX = hero.x;
		heroZ = hero.z;
		around = seconds;
		agent.setSpeed(asideSpeed);
		agent.setReach(THERE / 2);
		agent.setTarget(asideX, asideY, asideZ);
	}

	// Takes a place to go around to when it is open, the way there is clear, and it costs the least so far.
	function consider(room:Room, hero:Hero, toX:Float, toY:Float, toZ:Float, cost:Float, speed:Float, stair = false) {
		// Into the others it would be held up again.
		if (cost >= least || far(x, z, toX, toZ) < 2 * THERE || !stair && crowding(toX, toZ) > 0)
			return;
		final length = walked(room.nav, x, y, z, toX, toY, toZ);
		if (length == Math.POSITIVE_INFINITY)
			return;
		final dx = way[3] - way[0], dz = way[5] - way[2], first = Math.max(0.01, Math.sqrt(dx * dx + dz * dz)), ahead = Math.min(1, AHEAD / first);
		if (crowding(way[0] + dx * ahead, way[2] + dz * ahead) > 0)
			return;
		cost += 0.3 * length + varied(turns + Std.int(cost * 7));
		for (i in 1...corners - 1)
			cost += crowding(way[3 * i], way[3 * i + 2]);
		// A place in a wall, or behind one from the hero, isn't near the hero.
		if (cost >= least || !stair && walked(room.nav, hero.x, hero.y, hero.z, toX, toY, toZ) > MOST_AWAY)
			return;
		least = cost;
		asideX = toX;
		asideY = toY - Walker.HEIGHT / 2;
		asideZ = toZ;
		asideSpeed = speed;
	}

	// The length of the way between two capsules' centres, infinite when it doesn't lead there. The way is left in `way`.
	static function walked(nav:Navmesh, x:Float, y:Float, z:Float, toX:Float, toY:Float, toZ:Float):Float {
		corners = nav.findPath(x, y - Walker.HEIGHT / 2, z, toX, toY - Walker.HEIGHT / 2, toZ, way);
		final last = 3 * (corners - 1);
		if (corners < 2 || far(way[last], way[last + 2], toX, toZ) > 0.2 || far(way[0], way[2], x, z) > 0.5)
			return Math.POSITIVE_INFINITY;
		var length = 0.0;
		for (i in 1...corners) {
			final dx = way[3 * i] - way[3 * i - 3], dy = way[3 * i + 1] - way[3 * i - 2], dz = way[3 * i + 2] - way[3 * i - 1];
			length += Math.sqrt(dx * dx + dy * dy + dz * dz);
		}
		return length;
	}

	// How many others stand near a place, or are on their way around to it.
	function crowding(atX:Float, atZ:Float):Int {
		var count = 0;
		for (other in pack)
			if (other != this && other.joined && (far(other.x, other.z, atX, atZ) < CROWDED
				|| other.around > 0 && far(other.asideX, other.asideZ, atX, atZ) < CROWDED))
				count++;
		return count;
	}

	static inline function far(x:Float, z:Float, toX:Float, toZ:Float):Float
		return Math.sqrt((toX - x) * (toX - x) + (toZ - z) * (toZ - z));

	// A number from 0 to 1 of its own for each count, the same in every run.
	function varied(count:Int):Float
		return ((index * 37 + count * 53) % 101) / 101;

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
		if (next != CHASING && around > 0) {
			around = 0;
			astray = true;
			end = null;
			crossing = false;
		}
		waited = 0;
		final fade = doing == DEAD ? 0 : FADE; // back at its place, it stands at once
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
