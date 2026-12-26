import Table.Ground;
import Table.Launch;
import Table.Skill;
import wgf.*;

/** One that flies, or an arrow in a wall. **/
private typedef Shot = {
	row:Launch,
	damage:Float,
	actor:Actor,
	pitch:Null<Actor>,
	light:Null<Light>,
	fire:Null<Emitter3d>,
	x:Float,
	y:Float,
	z:Float,
	wasX:Float,
	wasY:Float,
	wasZ:Float,
	vx:Float,
	vy:Float,
	vz:Float,
	// Where an arc began, and where it goes.
	from:Array<Float>,
	to:Array<Float>,
	age:Float,
	stuck:Bool
}

/** A burning place. **/
private typedef Burning = {
	row:Ground,
	x:Float,
	z:Float,
	radius:Float,
	age:Float,
	hits:Int,
	light:Light,
	fire:Emitter3d
}

/**
	What the skills launch, and the ground they leave burning, as the item table's `launches` and `grounds` have them. All of it goes in the fixed steps, each
	step's way swept, so that nothing is flown through; a frame draws it between two steps.
**/
class Shots {
	// Where a launch begins: how high, and how far ahead of the hero.
	static inline final HEIGHT = 1.35;
	static inline final AHEAD = 0.45;
	// How thick a flying one is to a monster, and the seconds a fire takes to go out.
	static inline final THICK = 0.12;
	static inline final DIES = 0.7;
	static final actors:Array<Actor> = [0];
	static final hits:Array<Float> = [for (_ in 0...7) 0.0];

	final layer:Layer3d;
	final monsters:Array<Monster>;
	final things:Things;
	final hurt:(index:Int, damage:Float, fromX:Float, fromZ:Float) -> Void;
	final glow = Loads.texture("keep/Glow.png");
	final shots:Array<Shot> = [];
	final fires:Array<Burning> = [];
	final bolt = Mesh.createSphere(0.11, 10, 14);

	/** How many fly, or burn. **/
	public var count(get, never):Int;

	/** `hurt` harms a monster, by its index, from a side. **/
	public function new(layer:Layer3d, monsters:Array<Monster>, things:Things, hurt:(index:Int, damage:Float, fromX:Float, fromZ:Float) -> Void) {
		this.layer = layer;
		this.monsters = monsters;
		this.things = things;
		this.hurt = hurt;
	}

	function get_count():Int
		return shots.length + fires.length;

	/** Launches a skill's from the hero, toward a place. **/
	public function launch(skill:Skill, hero:Fighter, x:Float, z:Float) {
		final row = Table.shared.launches[skill.launches], foot = hero.y - Walker.HEIGHT / 2;
		final dx = x - hero.x, dz = z - hero.z, far = Math.max(1e-6, Math.sqrt(dx * dx + dz * dz)), ax = dx / far, az = dz / far;
		// It never begins behind a wall the hero stands at.
		final ahead = wall(hero.x, foot + HEIGHT, hero.z, ax, 0, az, AHEAD) ? 0 : AHEAD;
		final from = [hero.x + ax * ahead, foot + HEIGHT, hero.z + az * ahead], speed = row.speed ?? 0.0;
		final actor = Actor.create();
		actor.setParent(layer);
		actor.setPosition(from[0], from[1], from[2]);
		var pitch:Null<Actor> = null, light:Null<Light> = null, fire:Null<Emitter3d> = null;
		if (row.model != null) {
			// The model points up; its parent turns that to the way it goes.
			final model = Model.create(Table.alone(row.model));
			pitch = model;
			model.setParent(actor);
		} else {
			final model = Model.create(bolt), material = Material.create(MaterialShading.PBR), color = Data.color(row.color), shines = row.glow ?? 1.0;
			material.setColor("base_color", Color.make(0, 0, 0, 255));
			material.setVec3("emissive", linear(row.color, 1) * shines, linear(row.color, 3) * shines, linear(row.color, 5) * shines);
			model.setMaterial(-1, material);
			Resource.release(material);
			model.setShadowCasting(false);
			model.setParent(actor);
			fire = emitter(color, 0.22, 0.02, 0.15, 0.3);
			fire.setParent(actor);
			fire.setRate(70);
		}
		if (row.light != null) {
			light = shine(row.light);
			light.setParent(actor);
		}
		shots.push({
			row: row, damage: row.lands != null ? row.lands.damage : hero.damage() * (skill.damage_times ?? 1.0), actor: actor, pitch: pitch, light: light,
			fire: fire, x: from[0], y: from[1], z: from[2], wasX: from[0], wasY: from[1], wasZ: from[2], vx: ax * speed, vy: 0, vz: az * speed, from: from,
			to: [x, foot, z], age: 0, stuck: false
		});
	}

	/** Draws one of each launch and each ground around a place until `clear`, so that what draws them is made before the fight. **/
	public function warm(skills:Iterator<Skill>, hero:Fighter) {
		for (skill in skills)
			if (skill.launches != null)
				launch(skill, hero, hero.x + 1, hero.z + 1);
		for (row in Table.shared.grounds)
			ignite(row, hero.x, hero.z, 1);
	}

	/** Takes away all that flies or burns. **/
	public function clear() {
		for (shot in shots)
			shot.actor.destroy(ActorDestroy.DESTROY_CHILDREN);
		for (fire in fires) {
			fire.light.destroy(ActorDestroy.DESTROY_CHILDREN);
			fire.fire.destroy(ActorDestroy.DESTROY_CHILDREN);
		}
		shots.resize(0);
		fires.resize(0);
	}

	/** Goes on for a tick. **/
	public function tick(delta:Float) {
		for (shot in shots.copy())
			if (!fly(shot, delta)) {
				shots.remove(shot);
				if (shot.fire != null) {
					// Its last sparks stay where they are.
					shot.fire.setParent(layer);
					shot.fire.setPosition(shot.x, shot.y, shot.z);
					shot.fire.setEmitting(false);
					shot.fire.setEnding(true);
				}
				shot.actor.destroy(ActorDestroy.DESTROY_CHILDREN);
			}
		for (fire in fires.copy()) {
			fire.age += delta;
			while (fire.hits < Math.floor(Math.min(fire.age, fire.row.seconds) / fire.row.every + 1e-6)) {
				fire.hits++;
				around(fire.x, 0.3, fire.z, fire.radius, fire.row.damage);
			}
			if (fire.age >= fire.row.seconds)
				fire.fire.setEmitting(false);
			if (fire.age >= fire.row.seconds + DIES) {
				fires.remove(fire);
				fire.light.destroy(ActorDestroy.DESTROY_CHILDREN);
				fire.fire.destroy(ActorDestroy.DESTROY_CHILDREN);
			}
		}
	}

	/** Draws them as of this frame, between the last two ticks. **/
	public function show(part:Float) {
		for (shot in shots) {
			shot.actor.setPosition(shot.wasX + (shot.x - shot.wasX) * part, shot.wasY + (shot.y - shot.wasY) * part, shot.wasZ + (shot.z - shot.wasZ) * part);
			if (shot.stuck || shot.pitch == null)
				continue;
			if (shot.row.path == "arc") {
				shot.actor.setRotation(0, Math.atan2(shot.to[0] - shot.from[0], shot.to[2] - shot.from[2]), 0);
				shot.pitch.setRotation(shot.age * 11, 0, 0);
			} else
				point(shot);
		}
		for (fire in fires) {
			final left = Math.max(0, Math.min(1, (fire.row.seconds + DIES - fire.age) / DIES));
			fire.light.setIntensity(fire.row.light.candelas * left * (0.85 + 0.15 * Math.sin(fire.age * 23) * Math.sin(fire.age * 37)));
		}
	}

	static function point(shot:Shot) {
		shot.actor.setRotation(0, Math.atan2(shot.vx, shot.vz), 0);
		shot.pitch.setRotation(Math.PI / 2 - Math.atan2(shot.vy, Math.sqrt(shot.vx * shot.vx + shot.vz * shot.vz)), 0, 0);
	}

	// Moves a shot for a tick. Returns whether it is still there.
	function fly(shot:Shot, delta:Float):Bool {
		final row = shot.row;
		shot.age += delta;
		shot.wasX = shot.x;
		shot.wasY = shot.y;
		shot.wasZ = shot.z;
		if (shot.stuck)
			return shot.age < row.sticks;
		final arcs = row.path == "arc";
		var nx, ny, nz;
		if (arcs) {
			final part = Math.min(1, shot.age / row.seconds);
			nx = shot.from[0] + (shot.to[0] - shot.from[0]) * part;
			ny = shot.from[1] + (shot.to[1] - shot.from[1]) * part + 4 * row.height * part * (1 - part);
			nz = shot.from[2] + (shot.to[2] - shot.from[2]) * part;
		} else {
			shot.vy -= row.gravity * delta;
			nx = shot.x + shot.vx * delta;
			ny = shot.y + shot.vy * delta;
			nz = shot.z + shot.vz * delta;
		}
		final dx = nx - shot.x, dy = ny - shot.y, dz = nz - shot.z, long = Math.max(1e-9, Math.sqrt(dx * dx + dy * dy + dz * dz));
		var part = 1.0;
		final walled = wall(shot.x, shot.y, shot.z, dx / long, dy / long, dz / long, long);
		if (walled)
			part = Math.max(0, hits[6] / long);
		var met = -1, struck:Null<Things.Thing> = null;
		if (!arcs)
			for (thing in things.all)
				if (thing.after("hit") != null) {
					// However low it is, as a shot flies level.
					final at = crosses(shot, dx, dy, dz, thing.x, 1, thing.z, thing.radius, 2);
					if (at >= 0 && at <= part) {
						part = at;
						struck = thing;
					}
				}
		if (!arcs)
			for (i => monster in monsters)
				if (monster.isAlive()) {
					final at = crosses(shot, dx, dy, dz, monster.x, monster.y, monster.z, Walker.RADIUS + THICK, Walker.HEIGHT / 2);
					if (at >= 0 && at <= part) {
						part = at;
						met = i;
					}
				}
		shot.x += dx * part;
		shot.y += dy * part;
		shot.z += dz * part;
		if (met < 0 && struck != null) {
			if (row.lands != null && row.lands.radius != null)
				land(shot);
			else
				things.act(struck, "hit");
			return false;
		}
		if (met >= 0) {
			if (row.lands != null && row.lands.radius != null)
				land(shot);
			else
				hurt(met, shot.damage, shot.from[0], shot.from[2]);
			return false;
		}
		if (walled || arcs && shot.age >= row.seconds) {
			if (row.sticks != null) {
				shot.stuck = true;
				shot.age = 0;
				return true;
			}
			// Off the wall it met, so that what is on this side of it is reached.
			shot.x -= dx / long * 0.05;
			shot.z -= dz / long * 0.05;
			if (row.lands != null && row.lands.radius != null)
				land(shot);
			return false;
		}
		return arcs || shot.age < row.life;
	}

	// Returns how far along a step it meets an upright cylinder about a middle, 0 to 1, or -1.
	static function crosses(shot:Shot, dx:Float, dy:Float, dz:Float, x:Float, y:Float, z:Float, radius:Float, half:Float):Float {
		final ox = shot.x - x, oz = shot.z - z;
		final a = dx * dx + dz * dz, b = ox * dx + oz * dz, c = ox * ox + oz * oz - radius * radius;
		final under = b * b - a * c;
		if (a < 1e-12 || under < 0)
			return c <= 0 && Math.abs(shot.y - y) < half ? 0 : -1;
		final at = c <= 0 ? 0 : (-b - Math.sqrt(under)) / a;
		return at >= 0 && at <= 1 && Math.abs(shot.y + dy * at - y) < half ? at : -1;
	}

	// Bursts where it is: harms those around, and leaves its ground there.
	function land(shot:Shot) {
		final lands = shot.row.lands;
		around(shot.x, Math.max(0.3, shot.y), shot.z, lands.radius, lands.damage);
		if (lands.leaves == null)
			return;
		ignite(Table.shared.grounds[lands.leaves], shot.x, shot.z, lands.radius);
	}

	// Has a place burn.
	function ignite(row:Ground, x:Float, z:Float, radius:Float) {
		final light = shine(row.light), fire = emitter(Data.color(row.color), 0.5, 0.08, 0.35, 0.8);
		light.setParent(layer);
		light.setPosition(x, 1.1, z);
		fire.setParent(layer);
		fire.setPosition(x, 0.08, z);
		fire.setMax(400);
		fire.setVelocity(0, 1.6, 0, 0.35, 0.5);
		fire.setSpawnBox(radius * 0.62, 0.02, radius * 0.62);
		fire.burst(70);
		fire.setRate(170);
		fires.push({row: row, x: x, z: z, radius: radius, age: 0, hits: 0, light: light, fire: fire});
	}

	// Harms every monster within a radius that no wall is in front of.
	function around(x:Float, y:Float, z:Float, radius:Float, damage:Float) {
		for (thing in things.all) {
			final dx = thing.x - x, dz = thing.z - z, far = Math.sqrt(dx * dx + dz * dz);
			if (far <= radius + thing.radius && (far < 1e-3 || !wall(x, y, z, dx / far, 0, dz / far, far)))
				things.act(thing, "hit");
		}
		for (i => monster in monsters) {
			final dx = monster.x - x, dz = monster.z - z, far = Math.sqrt(dx * dx + dz * dz);
			if (monster.isAlive() && far <= radius + Walker.RADIUS && (far < 1e-3 || !wall(x, y, z, dx / far, 0, dz / far, far)))
				hurt(i, damage, x, z);
		}
	}

	// Whether the hall is in the way, `hits` having where.
	function wall(x:Float, y:Float, z:Float, dx:Float, dy:Float, dz:Float, far:Float):Bool
		return (layer : Collider).castRay(x, y, z, dx, dy, dz, far, Room.SOLID, actors, hits) > 0;

	static function shine(row:Table.Shine):Light {
		final light = Light.create(LightType.POINT);
		light.setColor(Data.color(row.color));
		light.setIntensity(row.candelas);
		light.setRange(row.range);
		light.setSpecular(0);
		return light;
	}

	function emitter(color:Int, from:Float, to:Float, least:Float, most:Float):Emitter3d {
		final e = Emitter3d.create();
		e.setTexture(glow);
		e.setLife(least, most);
		e.setSize(from, to, 0.3);
		e.setColor(Color.withAlpha(color, 210), Color.withAlpha(color, 0));
		e.setAlphaMode(AlphaMode.ADD, 0);
		return e;
	}

	// A channel of a "#rrggbb" color, by where its digits begin, in linear light.
	static function linear(color:String, at:Int):Float
		return Math.pow(Std.parseInt("0x" + color.substr(at, 2)) / 255, 2.2);
}
