import helix.geometry.MeshData;
import helix.geometry.Ray3d;
import helix.gyre.ColliderHit3d;
import helix.gyre.Material3d;
import helix.gyre.Model3d;
import helix.gyre.Node3d;
import helix.gyre.ParticleEmitter3d;
import helix.gyre.PointLight3d;
import helix.gyre.ResourceHandle;
import helix.gyre.Resources;
import helix.gyre.SceneLayer3d;
import helix.math.Quaternion;
import helix.math.Random;
import helix.math.Vector3;
import Table.GroundData;
import Table.LaunchData;
import Table.ShineData;
import Table.SkillData;
import Things.Thing;

/** What the skills launch, and the ground they leave burning, as assets/items.json has them. All of it goes in the fixed steps, each step's
	way swept, so that nothing is passed through. */
class Shots {
	static inline final GLOW = "assets/keep/Glow.png";
	static inline final BOLT_RADIUS = .11;
	// The seconds a fire takes to go out.
	static inline final DIES = .7;
	// The particles a burning place begins with, and those it has a second.
	static inline final FLARE = 70;
	static inline final FED = 170.;
	// How fast a thrown flask turns over, in radians a second.
	static inline final TUMBLES = 11.;
	static inline final SOLID = 1;

	final world:SceneLayer3d;
	final resources:Resources;
	final monsters:Array<Monster>;
	final things:Things;
	final random:Random;
	final harm:(monster:Monster, damage:Float) -> Void;
	final shots:Array<Shot> = [];
	final fires:Array<Burning> = [];
	// The bolts' mesh, and their materials by their launches.
	final ball:Model3d;
	final materials = new Map<LaunchData, ResourceHandle<Material3d>>();
	final ray = new Ray3d();
	final hit = new ColliderHit3d();
	final place = new Vector3();

	/** Loads what they are drawn with, for a scene's preload.

		@param resources  The application's. */
	public static function load(resources:Resources):Void {
		resources.loadImageData(GLOW);
		for (row in Table.shared.launches)
			if (row.model != null)
				resources.loadModelData(Things.file(row.model));
	}

	/** Creates them, with none flying.

		@param world  The hall's layer.
		@param resources  The application's, the files loaded.
		@param monsters  The monsters they may hit.
		@param things  The things they may hit.
		@param random  Where a burning place's flames are.
		@param harm  Harms a monster. */
	public function new(world:SceneLayer3d, resources:Resources, monsters:Array<Monster>, things:Things, random:Random, harm:(Monster, Float) -> Void) {
		this.world = world;
		this.resources = resources;
		this.monsters = monsters;
		this.things = things;
		this.random = random;
		this.harm = harm;
		// One of each is in the scene, hidden, so its shaders are compiled with the hall's.
		var hidden = world.root.add(new Node3d());
		hidden.visible = false;
		ball = hidden.add(Model3d.fromMesh(resources.createMeshData(MeshData.fromSphere(BOLT_RADIUS, 14, 10))));
		for (row in Table.shared.launches) {
			if (row.model != null)
				hidden.add(new Model3d(resources.loadModelData(Things.file(row.model))));
			else
				hidden.add(createBolt(row));
			hidden.add(createSparks(0xffffffff, 1, .2, 0, .1, .2));
		}
	}

	/** Launches a skill's from the hero toward a place.

		@param skill  The skill.
		@param hero  The hero.
		@param x  The place's x.
		@param z  The place's z. */
	public function launch(skill:SkillData, hero:LootHero, x:Float, z:Float):Void {
		var play = Table.shared.play, row = Table.shared.launches.get(skill.launches), p = hero.transform.position;
		var foot = p.y - Data.shared.agent.height / 2, dx = x - p.x, dz = z - p.z, far = Math.max(1e-6, Math.sqrt(dx * dx + dz * dz));
		dx /= far;
		dz /= far;
		var y = foot + play.launch_up, speed = row.speed ?? 0.;
		// It doesn't begin behind a wall the hero stands at.
		var ahead = reachWall(p.x, y, p.z, dx, 0, dz, play.launch_ahead) < play.launch_ahead ? 0 : play.launch_ahead;
		var node = world.root.add(new Node3d());
		node.transform.position.set(p.x + dx * ahead, y, p.z + dz * ahead);
		if (row.model != null)
			node.add(new Model3d(resources.loadModelData(Things.file(row.model))));
		else {
			node.add(createBolt(row));
			var sparks = node.add(createSparks(Data.color(row.color), 40, .22, .02, .15, .3));
			sparks.particlesPerSecond = 70;
			sparks.minSpeed = sparks.maxSpeed = .1;
		}
		if (row.light != null)
			node.add(createLight(row.light));
		var damage = row.lands != null ? row.lands.damage : hero.weaponDamage * (skill.damage_times ?? 1.);
		var shot = new Shot(row, damage, node, dx * speed, dz * speed, x, foot, z);
		aim(shot);
		node.resetInterpolation();
		shots.push(shot);
	}

	/** Goes on for a tick.

		@param step  The tick's seconds. */
	public function tick(step:Float):Void {
		for (shot in shots.copy())
			if (!fly(shot, step)) {
				shots.remove(shot);
				shot.node.dispose();
			}
		for (fire in fires.copy()) {
			fire.age += step;
			var row = fire.row;
			while (fire.hits < Math.floor(Math.min(fire.age, row.seconds) / row.every + 1e-6)) {
				fire.hits++;
				burst(fire.x, .3, fire.z, fire.radius, row.damage);
			}
			if (fire.age < row.seconds) {
				fire.due += FED * step;
				while (fire.due >= 1) {
					fire.due--;
					flame(fire);
				}
			}
			var left = Math.max(0, Math.min(1, (row.seconds + DIES - fire.age) / DIES));
			fire.light.intensity = row.light.candelas * Lamps.CANDELA * left * (.85 + .15 * Math.sin(fire.age * 23) * Math.sin(fire.age * 37));
			if (fire.age >= row.seconds + DIES) {
				fires.remove(fire);
				fire.light.dispose();
				fire.flames.dispose();
			}
		}
	}

	// Moves a shot for a tick. Returns whether it is still there.
	function fly(shot:Shot, step:Float):Bool {
		var row = shot.row, lands = row.lands, p = shot.node.transform.position, arcs = row.path == "arc";
		shot.age += step;
		if (shot.stuck)
			return shot.age < row.sticks;
		var dx = shot.speedX * step, dz = shot.speedZ * step, dy = 0.;
		if (arcs) {
			var part = Math.min(1, shot.age / row.seconds);
			dx = shot.fromX + (shot.toX - shot.fromX) * part - p.x;
			dy = shot.fromY + (shot.toY - shot.fromY) * part + 4 * row.height * part * (1 - part) - p.y;
			dz = shot.fromZ + (shot.toZ - shot.fromZ) * part - p.z;
		} else {
			shot.speedY -= row.gravity * step;
			dy = shot.speedY * step;
		}
		var long = Math.max(1e-9, Math.sqrt(dx * dx + dy * dy + dz * dz)), wall = reachWall(p.x, p.y, p.z, dx / long, dy / long, dz / long, long);
		var part = Math.min(1, wall / long), monsterMet:Null<Monster> = null, thingMet:Null<Thing> = null;
		if (!arcs) {
			var size = Data.shared.agent;
			for (thing in things.all)
				if (thing.after("hit") != null) {
					// However low it is, as a shot flies level.
					var at = crosses(p, dx, dy, dz, thing.x, 1, thing.z, thing.radius, 2);
					if (at <= part) {
						part = at;
						thingMet = thing;
					}
				}
			for (monster in monsters)
				if (monster.isAlive) {
					var m = monster.transform.position;
					var at = crosses(p, dx, dy, dz, m.x, m.y, m.z, size.radius + Table.shared.play.launch_thick, size.height / 2);
					if (at <= part) {
						part = at;
						monsterMet = monster;
					}
				}
		}
		p.set(p.x + dx * part, p.y + dy * part, p.z + dz * part);
		aim(shot);
		var bursts = lands != null && lands.radius != null;
		if (monsterMet != null || thingMet != null) {
			if (bursts)
				land(shot);
			else if (monsterMet != null)
				harm(monsterMet, shot.damage);
			else
				things.act(thingMet, "hit");
			return false;
		}
		if (wall < long || arcs && shot.age >= row.seconds) {
			if (row.sticks != null) {
				shot.stuck = true;
				shot.age = 0;
				return true;
			}
			// Off the wall it met, so that what is on this side of it is reached.
			p.x -= dx / long * .05;
			p.z -= dz / long * .05;
			if (bursts)
				land(shot);
			return false;
		}
		return arcs || shot.age < row.life;
	}

	// Turns a shot the way it goes, what is up in its file ahead. A thrown one turns over.
	static function aim(shot:Shot):Void {
		var turn = shot.node.transform.rotation;
		if (shot.row.path == "arc")
			Quaternion.fromAxisAngle(shot.toZ - shot.fromZ, 0, shot.fromX - shot.toX, shot.age * TUMBLES, turn);
		else {
			var x = shot.speedX, y = shot.speedY, z = shot.speedZ;
			Quaternion.fromAxisAngle(z, 0, -x, Math.atan2(Math.sqrt(x * x + z * z), y), turn);
		}
	}

	// Bursts where it is, and leaves its ground there.
	function land(shot:Shot):Void {
		var lands = shot.row.lands, p = shot.node.transform.position;
		burst(p.x, Math.max(.3, p.y), p.z, lands.radius, lands.damage);
		if (lands.leaves == null)
			return;
		var row = Table.shared.grounds.get(lands.leaves), light = world.root.add(createLight(row.light));
		light.transform.position.set(p.x, 1.1, p.z);
		light.resetInterpolation();
		var flames = world.root.add(createSparks(Data.color(row.color), 400, .5, .08, .35, .8));
		flames.minSpeed = .8;
		flames.maxSpeed = 2.4;
		flames.spread = .25;
		var fire = new Burning(row, p.x, p.z, lands.radius, light, flames);
		fires.push(fire);
		for (_ in 0...FLARE)
			flame(fire);
	}

	function flame(fire:Burning):Void {
		var far = fire.radius * .85 * Math.sqrt(random.nextFloat()), angle = random.nextRange(0, 2 * Math.PI);
		fire.flames.burst(1, fire.x + far * Math.cos(angle), .08, fire.z + far * Math.sin(angle));
	}

	// Harms every monster within a radius that no wall is in front of, and hits the things there.
	function burst(x:Float, y:Float, z:Float, radius:Float, damage:Float):Void {
		for (thing in things.all)
			if (reaches(x, y, z, thing.x, thing.z, radius + thing.radius))
				things.act(thing, "hit");
		for (monster in monsters) {
			var m = monster.transform.position;
			if (monster.isAlive && reaches(x, y, z, m.x, m.z, radius + Data.shared.agent.radius))
				harm(monster, damage);
		}
	}

	function reaches(x:Float, y:Float, z:Float, toX:Float, toZ:Float, radius:Float):Bool {
		var dx = toX - x, dz = toZ - z, far = Math.sqrt(dx * dx + dz * dz);
		return far <= radius && (far < 1e-3 || reachWall(x, y, z, dx / far, 0, dz / far, far) >= far);
	}

	// How far the hall is along a way, or the distance where it isn't within it.
	function reachWall(x:Float, y:Float, z:Float, dx:Float, dy:Float, dz:Float, distance:Float):Float {
		ray.origin.set(x, y, z);
		ray.direction.set(dx, dy, dz);
		return world.castRay(ray, distance, SOLID, hit) == null ? distance : Math.min(hit.distance, distance);
	}

	// How far along a step a shot meets an upright cylinder about a middle, 0 to 1, or infinity.
	static function crosses(p:Vector3, dx:Float, dy:Float, dz:Float, x:Float, y:Float, z:Float, radius:Float, half:Float):Float {
		var ox = p.x - x, oz = p.z - z, a = dx * dx + dz * dz, b = ox * dx + oz * dz, c = ox * ox + oz * oz - radius * radius;
		var under = b * b - a * c, at = c <= 0 ? 0 : a < 1e-12 || under < 0 ? Math.POSITIVE_INFINITY : (-b - Math.sqrt(under)) / a;
		return at >= 0 && at <= 1 && Math.abs(p.y + dy * at - y) < half ? at : Math.POSITIVE_INFINITY;
	}

	// A bolt: a ball that shines, brighter than white, so bloom shows on it.
	function createBolt(row:LaunchData):Model3d {
		var handle = materials.get(row);
		if (handle == null) {
			handle = resources.createMaterial3d();
			handle.resource.color = 0xff000000;
			handle.resource.emissive = Data.color(row.color);
			handle.resource.emissiveIntensity = row.glow ?? 1.;
			materials.set(row, handle);
		}
		var bolt = Model3d.fromMesh(ball.meshes[0].meshHandle, handle);
		bolt.castShadowType = None;
		return bolt;
	}

	static function createLight(row:ShineData):PointLight3d {
		var light = new PointLight3d();
		light.color = Data.color(row.color);
		light.intensity = row.candelas * Lamps.CANDELA;
		light.range = row.range;
		light.specularIntensity = 0;
		return light;
	}

	function createSparks(color:Int, capacity:Int, from:Float, to:Float, least:Float, most:Float):ParticleEmitter3d {
		var sparks = new ParticleEmitter3d(capacity);
		sparks.particlesPerSecond = 0;
		sparks.imageHandle = resources.loadImageData(GLOW);
		sparks.minLifetime = least;
		sparks.maxLifetime = most;
		sparks.size = from;
		sparks.endScale = to / from;
		sparks.sizeVariation = .3;
		sparks.color = color & 0xffffff | 0xd2000000;
		sparks.endColor = color & 0xffffff;
		sparks.blend = Add;
		return sparks;
	}
}

/** One that flies, or an arrow in a wall. */
private class Shot {
	public final row:LaunchData;
	public final damage:Float;
	public final node:Node3d;
	public final fromX:Float;
	public final fromY:Float;
	public final fromZ:Float;
	public final toX:Float;
	public final toY:Float;
	public final toZ:Float;
	public final speedX:Float;
	public final speedZ:Float;
	public var speedY = 0.;
	public var age = 0.;
	public var stuck = false;

	public function new(row:LaunchData, damage:Float, node:Node3d, speedX:Float, speedZ:Float, toX:Float, toY:Float,
			toZ:Float) {
		this.row = row;
		this.damage = damage;
		this.node = node;
		this.speedX = speedX;
		this.speedZ = speedZ;
		this.toX = toX;
		this.toY = toY;
		this.toZ = toZ;
		var p = node.transform.position;
		fromX = p.x;
		fromY = p.y;
		fromZ = p.z;
	}
}

/** A burning place. */
private class Burning {
	public final row:GroundData;
	public final x:Float;
	public final z:Float;
	public final radius:Float;
	public final light:PointLight3d;
	public final flames:ParticleEmitter3d;
	public var age = 0.;
	public var hits = 0;
	public var due = 0.;

	public function new(row:GroundData, x:Float, z:Float, radius:Float, light:PointLight3d, flames:ParticleEmitter3d) {
		this.row = row;
		this.x = x;
		this.z = z;
		this.radius = radius;
		this.light = light;
		this.flames = flames;
	}
}
