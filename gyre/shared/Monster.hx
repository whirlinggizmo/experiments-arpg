import helix.gyre.AnimationData;
import helix.gyre.Model3d;
import helix.gyre.NavigationMesh3d;
import helix.gyre.ResourceHandle;
import helix.math.Vector3;
import helix.recast.NavigationPath3d;

/** What a monster is doing. */
enum abstract Doing(Int) {
	var Idle;
	var Chasing;
	var Attacking;
	var Resting;
	var Hurt;
	var Dead;
	var Rising;
}

/** A monster (docs/SPEC.md, M2 and M3): it chases the hero around the walls and the others, attacks within reach with a lunge, is hurt and dies,
	and rises again at its place. Each tick decides it from the seconds it has been at what it does, not from the clip drawn. */
class Monster extends Fighter {
	static final data = Data.shared.monster;
	static inline final BLEND = .2;
	// How nearly it faces the hero as it attacks, in radians.
	static inline final FACED = .1;
	// The speeds from which a chase is drawn walking and running, and how much slower it is drawn so still. A walk starts almost at once,
	// its legs as slow as it is, as one drawn standing slides.
	static inline final WALKS = .15;
	static inline final RUNS = 1.7;
	static inline final SLOWER = .6;
	// How much of its movement its way takes on in a tick, and the angle under which it turns more slowly, in radians.
	static inline final EVENS = .12;
	static inline final TURNS = .6;
	// Held up by the others for so many seconds, and up to as many more, it goes around to an open place near the hero, one of so many
	// directions at each of these distances, for so many seconds at most.
	static inline final PATIENCE = .7;
	// Slower than this, one on its way around is held up too.
	static inline final GOES = .3;
	static inline final DIRECTIONS = 12;
	static final AROUND = [2.6, 4.2, 6., 8.];
	static inline final AROUND_SECONDS = 5.;
	// Or a place at one of these distances from itself, which costs as much as so long a way more, no further than so far from the hero.
	static final ASIDE = [1.6, 3.];
	static inline final ASIDE_COST = 3.;
	static inline final MOST_AWAY = 12.;
	// The speed it goes at to a place around itself.
	static inline final SHUFFLES = 1.1;
	// With the hero on another floor, further up or down than FLOOR, it goes by another stair rather than to a place, unless the way there is longer by so much, for so
	// many seconds at most, and turns to the hero again once the hero moves so far.
	static inline final FLOOR = 1.5;
	static inline final STAIR_COST = -6.;
	static inline final STAIR_SECONDS = 8.;
	static inline final STAIR_LEFT = 6.;
	// How far ahead the way there is to be clear, and how near two of the pack are crowded.
	static inline final AHEAD = 1.;
	public static inline final CROWDED = .9;
	// How near that place it turns to the hero again, and how far the hero moves for it to do so at once.
	static inline final THERE = .6;
	static inline final LEFT = 2.;

	// Shared by every monster, which one tick uses at a time.
	static final place = new Vector3();
	static final corner = new Vector3();
	static final before = new Vector3();
	static final way = new NavigationPath3d();

	/** Gets what it is doing. */
	public var doing(default, null) = Idle;

	/** Gets the attacks begun, the hits on the hero and the deaths so far. */
	public var attackCount(default, null) = 0;

	public var hitCount(default, null) = 0;
	public var deathCount(default, null) = 0;

	/** Its place in the file, from 0. */
	public final index:Int;

	/** Gets how much of its health it has lost, 0 to 1. */
	public var lost(get, never):Float;

	function get_lost():Float
		return 1 - Math.max(health, 0) / data.health;

	/** Gets the seconds it has been at what it does. */
	public var since(get, never):Float;

	inline function get_since():Float
		return clock;

	final navigation:NavigationMesh3d;
	final room:Level;
	final crowd:Crowd;
	final home:Array<Float>;
	final runPace:Float;
	var health = data.health;
	// The seconds it has been at what it does, and an attack's heading.
	var clock = 0.;
	var heading = 0.;
	// How a chase is drawn: 0 standing, 1 walking, 2 running.
	var gait = 0;
	// Where it was in the last tick, and its way since, evened out.
	var lastX = 0.;
	var lastZ = 0.;
	var wayX = 0.;
	var wayZ = 0.;
	// Whether it is to find a path in the next tick it chases, as it starts or is back.
	var fresh = true;
	// The seconds it has been held up, how often it has gone around, the seconds left of doing so, where to, and where the hero was.
	var held = 0.;
	var turns = 0;
	public var around(default, null) = 0.;
	public final aside = new Vector3();

	/** The crowd's last count it was in (Crowd). */
	public var countedAt = 0;

	var least = 0.;
	var asideSpeed = 0.;
	// Whether it goes by a stair, the stair's far end, and whether it is on its way there.
	var byStair = false;
	final beyond = new Vector3();
	var crossing = false;
	final heroWas = new Vector3();

	/** Creates a monster at its place.

		@param model  Its character.
		@param clips  Its body's clips.
		@param level  The room, with its navigation mesh.
		@param crowd  The pack's places, this one's included once it is added.
		@param index  Its place in the file, from 0.
		@param home  Its place's feet, x, y and z.
		@param body  Its body's name, for the pace of its run. */
	public function new(model:Model3d, clips:ResourceHandle<AnimationData>, level:Level, crowd:Crowd, index:Int, home:Array<Float>, body:String) {
		super(model, level.navigation, data.turn_rate);
		room = level;
		navigation = level.navigation;
		this.crowd = crowd;
		this.index = index;
		this.home = home;
		runPace = data.run_speed / data.clips.run_speed[body];
		pushable = true;
		agent.speed = data.run_speed;
		model.animations.addAnimations(clips);
		model.animator.play(data.clips.idle, 0);
		// The pack doesn't breathe in time.
		var base = model.animator.base;
		base.time = (index * .37) % model.animations.findAnimation(data.clips.idle).duration;
		stand(home);
		lastX = home[0];
		lastZ = home[2];
	}

	/** Gets how fast it really goes, evened out over some ticks, in meters a second. */
	public var pace(get, never):Float;

	inline function get_pace():Float
		return Math.sqrt(wayX * wayX + wayZ * wayZ);

	/** Gets whether it can be hurt: neither dead nor rising. */
	public var isAlive(get, never):Bool;

	inline function get_isAlive():Bool
		return doing != Dead && doing != Rising;

	/** Does a tick's worth.

		@param hero  The hero.
		@param ticks  The ticks so far.
		@param step  The tick's seconds. */
	public function tick(hero:Hero, ticks:Int, step:Float):Void {
		var began = clock;
		clock += step;
		var p = transform.position;
		wayX += ((p.x - lastX) / step - wayX) * EVENS;
		wayZ += ((p.z - lastZ) / step - wayZ) * EVENS;
		lastX = p.x;
		lastZ = p.z;
		switch doing {
			case Idle | Chasing:
				if (reaches(hero, facing, data.attack.start_distance, 360)) {
					// It faces the hero first, then keeps to that heading.
					halt();
					heading = headingTo(hero);
					turnTo(heading, step);
					if (Math.abs(Warp.wrap(heading - facing)) < FACED)
						become(Attacking);
				} else
					chase(hero, ticks, step);
			case Attacking:
				lunge(hero, began, step);
				var attack = data.attack;
				if (began < attack.hit_seconds && clock >= attack.hit_seconds && reaches(hero, heading, attack.reach, attack.arc_degrees)) {
					hitCount++;
					hero.harm(attack.damage);
				}
				if (clock >= attack.end_seconds)
					become(Resting);
			case Resting:
				halt();
				turnTo(headingTo(hero), step);
				if (clock >= data.attack.rest_seconds)
					become(Chasing);
			case Hurt:
				halt();
				if (clock >= data.hit.seconds)
					become(Chasing);
			case Dead:
				if (clock >= data.death.respawn_seconds) {
					health = data.health;
					stand(home);
					lastX = home[0];
					lastZ = home[2];
					wayX = wayZ = 0;
					enabled = true;
					crowd.changed(this);
					fresh = true;
					become(Rising);
				}
			case Rising:
				halt();
				if (clock >= data.rise.seconds)
					become(Chasing);
		}
	}

	/** Takes health.

		@param damage  How much.
		@return  True when that killed it. */
	public function harm(damage:Float):Bool {
		health -= damage;
		if (health > 0) {
			become(Hurt);
			return false;
		}
		deathCount++;
		halt();
		// Out of the way, where it lies.
		enabled = false;
		become(Dead);
		return true;
	}

	function halt():Void {
		if (agent.moving)
			agent.stop();
		else
			walk(0, 0);
	}

	function chase(hero:Hero, ticks:Int, step:Float):Void {
		if (around > 0) {
			around -= step;
			if (byStair && !crossing && transform.position.distance(aside) < THERE) {
				// From the near end the shortest way may be back to the stair it left, so it takes this one to its far end.
				crossing = true;
				around = STAIR_SECONDS;
				agent.goTo(beyond);
			} else if (byStair && Math.abs(hero.transform.position.y - transform.position.y) < FLOOR / 2)
				around = 0;
			if (!agent.moving || !byStair && transform.position.distance(aside) < THERE || hero.transform.position.distance(heroWas) > (byStair ? STAIR_LEFT : LEFT))
				around = 0;
			fresh = around <= 0;
			if (fresh)
				agent.speed = data.run_speed;
		}
		if (around <= 0 && (fresh || (ticks + index) % data.path_ticks == 0))
			fresh = !agent.goTo(hero.transform.position);
		if (!agent.moving) {
			become(Idle);
			return;
		}
		become(Chasing);
		var pace = this.pace;
		var next = pace > RUNS * (gait == 2 ? SLOWER : 1) ? 2 : pace > WALKS * (gait >= 1 ? SLOWER : 1) ? 1 : 0;
		var animator = model.animator;
		if (next != gait) {
			gait = next;
			animator.play(next == 2 ? data.clips.run : next == 1 ? data.clips.walk : data.clips.idle, BLEND);
		}
		// Its feet go as fast as it does.
		animator.base.speed = next == 2 ? runPace * pace / data.run_speed : next == 1 ? pace / data.clips.walk_speed : 1;
		// Held up by the others, it stands and watches the hero; on its way, it faces the way it goes.
		var toward = next > 0 ? Math.atan2(wayX, wayZ) : headingTo(hero);
		turnTo(toward, step * Math.min(1, Math.abs(Warp.wrap(toward - facing)) / TURNS));
		held = next == 2 || around > 0 && pace > GOES ? 0 : held + step;
		if (held > PATIENCE * (1 + varied(turns))) {
			held = 0;
			turns++;
			goAround(hero);
		}
	}

	// Goes to the best open place around the hero or around itself, or stays when there isn't any.
	function goAround(hero:Hero):Void {
		var h = hero.transform.position;
		around = 0;
		crossing = byStair = false;
		agent.speed = data.run_speed;
		least = Math.POSITIVE_INFINITY;
		for (i in 0...DIRECTIONS) {
			var angle = 2 * Math.PI * (i + varied(turns)) / DIRECTIONS, x = Math.sin(angle), z = Math.cos(angle);
			// A side of the hero where fewer are is worth a longer way.
			var side = 1.5 * crowding(h.x + x * data.attack.start_distance, h.z + z * data.attack.start_distance);
			for (distance in AROUND)
				consider(h, h.x + x * distance, h.z + z * distance, side + .5 * distance, data.run_speed);
			for (distance in ASIDE)
				consider(h, transform.position.x + x * distance, transform.position.z + z * distance, ASIDE_COST, SHUFFLES);
		}
		// The others take the shortest way: from another stair's near end, the shortest is that stair.
		var up = transform.position.y - h.y;
		if (Math.abs(up) > FLOOR)
			for (stair in room.ways) {
				var near = up > 0 ? stair.top : stair.foot, far = up > 0 ? stair.foot : stair.top;
				var x = far.x - h.x, z = far.z - h.z;
				if (consider(h, near.x, near.z, STAIR_COST + .3 * Math.sqrt(x * x + z * z) + crowding(far.x, far.z), data.run_speed, true))
					beyond.set(far.x, far.y + Data.shared.agent.height / 2, far.z);
			}
		if (least == Math.POSITIVE_INFINITY || !agent.goTo(aside))
			return;
		heroWas.copyFrom(h);
		around = byStair ? STAIR_SECONDS : AROUND_SECONDS;
		agent.speed = asideSpeed;
		crowd.changed(this);
	}

	// Takes a place as the one to go around to when it is open, the way there is clear and it costs the least so far. Returns whether it is.
	function consider(h:Vector3, x:Float, z:Float, cost:Float, speed:Float, stair = false):Bool {
		// A stair's near end is on this one's floor, a place around the hero on the hero's.
		place.set(x, stair ? transform.position.y : h.y, z);
		var p = transform.position;
		// Into the others it would be held up again.
		if (cost >= least || (p.x - x) * (p.x - x) + (p.z - z) * (p.z - z) < 4 * THERE * THERE || !stair && crowding(x, z) > 0)
			return false;
		var there = walked(p, place);
		if (there == Math.POSITIVE_INFINITY)
			return false;
		way.getCorner(0, before);
		way.getCorner(1, corner);
		var ahead = Math.min(1, AHEAD / Math.max(.01, corner.distance(before)));
		if (crowding(before.x + (corner.x - before.x) * ahead, before.z + (corner.z - before.z) * ahead) > 0)
			return false;
		cost += .3 * there + varied(turns + Std.int(cost * 7));
		for (c in 1...way.cornerCount - 1) {
			way.getCorner(c, corner);
			cost += crowding(corner.x, corner.z);
		}
		// A place in a wall, or behind one from the hero, isn't near the hero.
		if (cost >= least || !stair && walked(h, place) > MOST_AWAY)
			return false;
		least = cost;
		aside.copyFrom(place);
		asideSpeed = speed;
		byStair = stair;
		return true;
	}

	// The length of the way between two places, infinite when it doesn't lead there.
	function walked(from:Vector3, to:Vector3):Float {
		if (!navigation.findPath(from, to, way) || way.isPartial)
			return Math.POSITIVE_INFINITY;
		way.getCorner(way.cornerCount - 1, corner);
		var x = corner.x - to.x, z = corner.z - to.z;
		way.getCorner(0, before);
		var fromX = before.x - from.x, fromZ = before.z - from.z;
		if (x * x + z * z > .04 || fromX * fromX + fromZ * fromZ > .25)
			return Math.POSITIVE_INFINITY;
		var length = 0.;
		for (i in 1...way.cornerCount) {
			length += way.getCorner(i, corner).distance(before);
			before.copyFrom(corner);
		}
		return length;
	}

	// How many others stand near a place or are on their way around to it.
	function crowding(x:Float, z:Float):Int
		return crowd.count(x, z, this);


	// A number from 0 to 1 of its own for each count, the same in every run.
	function varied(count:Int):Float
		return ((index * 37 + count * 53) % 101) / 101;

	// Moves by the lunge's distance over the tick, along the attack's heading, and stops at a distance from the hero.
	function lunge(hero:Hero, before:Float, step:Float):Void {
		var a = transform.position, b = hero.transform.position;
		var dx = b.x - a.x, dz = b.z - a.z;
		var room = Math.max(0, Math.sqrt(dx * dx + dz * dz) - data.attack.lunge_stops);
		var by = Math.min(lunged(clock) - lunged(before), room) / step;
		walk(Math.sin(heading) * by, Math.cos(heading) * by);
	}

	// How far the lunge has gone by a time, linear between its pairs.
	static function lunged(time:Float):Float {
		var pairs = data.attack.lunge;
		for (i in 1...pairs.length)
			if (time < pairs[i][0]) {
				var from = pairs[i - 1], to = pairs[i];
				return from[1] + (to[1] - from[1]) * Math.max(0, time - from[0]) / (to[0] - from[0]);
			}
		return pairs[pairs.length - 1][1];
	}

	function become(next:Doing):Void {
		if (next == doing && next != Hurt)
			return;
		if (next != Chasing) {
			around = held = 0;
			agent.speed = data.run_speed;
			fresh = true;
		}
		var blend = doing == Dead ? 0 : BLEND;
		doing = next;
		clock = 0;
		if (next == Attacking)
			attackCount++;
		var animator = model.animator;
		switch next {
			case Idle | Resting:
				animator.play(data.clips.idle, blend);
			case Chasing:
				gait = 0;
				animator.play(data.clips.idle, blend);
			case Attacking:
				halt();
				animator.play(data.attack.clip, blend, false);
			case Hurt:
				animator.play(data.hit.clip, blend, false);
			case Dead:
				animator.play(data.death.clips[index % data.death.clips.length], blend, false);
			case Rising:
				animator.play(data.rise.clip, blend, false);
		}
		animator.base.speed = next == Rising ? data.rise.time_scale : 1;
	}
}
