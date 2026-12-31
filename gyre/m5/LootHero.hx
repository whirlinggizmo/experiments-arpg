import helix.gyre.AnimationLayer3d;
import helix.gyre.CastShadowType;
import helix.gyre.Model3d;
import helix.gyre.NavigationMesh3d;
import helix.gyre.Node3d;
import helix.gyre.Resources;
import helix.gyre.Trail3d;
import helix.math.Vector3;
import Table.Carried;
import Table.SkillData;

/** M5's hero: dressed in what its pack has worn, striking with its weapon's damage, and using skills, which its mana or its items pay for. */
class LootHero extends Hero {
	// The armor that halves a hit.
	static inline final HALVES = 50.;
	static final PARTS = ["head", "body", "feet"];
	static final mostHealth = Data.shared.hero.health;

	/** Gets the mana. */
	public var mana(default, null) = Table.shared.mana.most;

	/** Gets the most mana there can be, what is worn included. */
	public var mostMana(get, never):Float;

	/** Gets the damage of the weapon in hand, 0 without one. */
	public var weaponDamage(get, never):Float;

	/** Gets or sets what has a skill's launch fly from the hero toward a place. */
	public var onLaunch:(skill:SkillData, x:Float, z:Float) -> Void = (_, _, _) -> {};

	/** Gets a value indicating whether a skill of the bar is on. */
	public var acts(get, never):Bool;

	final pack:Pack;
	final resources:Resources;
	final trailed:Bool;
	final skillLayer:AnimationLayer3d;
	// Each merged outfit, by its parts' models, and where the weapon and the shield are held, by the node's name.
	final outfits = new Map<String, Model3d>();
	final grips = new Map<String, Node3d>();
	final held:Array<Model3d> = [];
	final runnings = new Map<String, helix.gyre.BlendSpace>();
	var changesWorn = -1;
	var worn = "";
	// The skill that is on, the place it is toward, the seconds into it, and those until another may begin.
	var act:Null<SkillData> = null;
	var actX = 0.;
	var actZ = 0.;
	var actClock = 0.;
	var cooldown = 0.;
	// How many times the weapon's damage a skill strikes with in this tick.
	var blow = 0.;
	// The skills begun and ended, and those the clip was last set for.
	var actChanges = 0;
	var actDrawn = 0;

	/** Loads its parts, what it may hold and its clips, for a scene's preload.

		@param resources  The application's. */
	public static function load(resources:Resources):Void {
		var shared = Table.shared;
		resources.loadAnimationData('assets/${shared.hero.clips}');
		for (look in shared.models)
			if (look.hold != null || look.wear != null)
				resources.loadModelData('assets/${look.file}');
	}

	/** Creates the hero at its start.

		@param pack  What it has.
		@param resources  The application's, its files loaded.
		@param navigation  The hall's navigation mesh.
		@param start  Its start's feet, x, y and z.
		@param trailed  Whether its weapon leaves a trail. */
	public function new(pack:Pack, resources:Resources, navigation:NavigationMesh3d, start:Array<Float>, trailed:Bool) {
		this.pack = pack;
		this.resources = resources;
		this.trailed = trailed;
		// The skeleton's nodes the weapon and the shield go under aren't bones, and a merged model hasn't any, so their places are read from a part.
		var body = part(Table.shared.hero.bare.get("body"));
		super(Model3d.fromModels([body], body), resources.loadAnimationData('assets/${Table.shared.hero.clips}'), navigation, start, false);
		for (look in Table.shared.models)
			if (look.hold != null && !grips.exists(look.hold)) {
				var place = body.findFileNode(look.hold), grip = model.createBoneNode(place.parent.name).add(new Node3d());
				grip.transform.copyFrom(place.transform);
				grips.set(look.hold, grip);
			}
		body.dispose();
		skillLayer = model.animator.createAnimationLayer(Hero.WHOLE);
		dress();
	}

	function get_mostMana():Float
		return Table.shared.mana.most + pack.sumMana();

	function get_acts():Bool
		return act != null;

	function get_weaponDamage():Float {
		var weapon = pack.worn.get("weapon");
		return weapon == null ? 0 : Table.item(weapon).damage;
	}

	override function get_damage():Float
		return weaponDamage * (blow > 0 ? blow : act == null && swing.hits ? 1 : 0);

	/** Returns whether a skill could begin with what the hero has: its weapon, its mana, or the item it uses up. */
	public function canPay(skill:SkillData):Bool {
		var cost = skill.cost;
		return (skill.needs == null || skill.needs == pack.weaponKind())
			&& (cost == null || (cost.mana ?? 0.) <= mana && (cost.item == null || pack.count(cost.item) > 0));
	}

	/** Begins a skill toward a place and pays for it, unless another attack is on or it can't be paid for.

		@param skill  The skill.
		@param x  The place's x. Past the skill's range, it is the farthest in reach that way.
		@param z  The place's z. */
	public function use(skill:SkillData, x:Float, z:Float):Void {
		if (act != null || cooldown > 0 || swing.clip != null || !canPay(skill))
			return;
		if (skill.cost != null) {
			mana -= skill.cost.mana ?? 0.;
			if (skill.cost.item != null)
				pack.spend(skill.cost.item);
		}
		var p = transform.position, dx = x - p.x, dz = z - p.z, far = Math.sqrt(dx * dx + dz * dz);
		var share = skill.range != null && far > skill.range ? skill.range / far : 1;
		act = skill;
		actX = p.x + dx * share;
		actZ = p.z + dz * share;
		actClock = 0;
		cooldown = skill.every ?? skill.ends;
		actChanges++;
	}

	/** Uses an item up.

		@param item  The item.
		@return  False where it doesn't restore what is missing. */
	public function drink(item:Carried):Bool {
		var gives = Table.item(item).restores;
		if (gives == null)
			return false;
		var heals = gives.health != null && health < mostHealth, fills = gives.mana != null && mana < mostMana;
		if (heals)
			health = Math.min(mostHealth, health + gives.health);
		if (fills)
			mana = Math.min(mostMana, mana + gives.mana);
		return heals || fills;
	}

	override public function harm(damage:Float):Void
		super.harm(damage * HALVES / (HALVES + pack.sumArmor()));

	override public function tick(x:Float, z:Float, aim:Float, pressed:Bool, held:Bool, standing:Bool, step:Float):Void {
		if (changesWorn != pack.changeCount)
			dress();
		mana = Math.min(mostMana, mana + Table.shared.mana.per_second * step);
		cooldown = Math.max(0, cooldown - step);
		blow = 0;
		if (act == null) {
			var swings = pack.weaponKind() == "melee";
			super.tick(x, z, aim, swings && pressed, swings && held, standing, step);
			return;
		}
		// It stands, and faces where the skill goes.
		var p = transform.position, before = actClock;
		super.tick(0, 0, Math.atan2(actX - p.x, actZ - p.z), false, false, true, step);
		actClock += step;
		if (trail != null && act.strikes != null)
			trail.emitting = Math.abs(actClock - act.moment) < .11;
		if (before < act.moment && actClock >= act.moment) {
			if (act.strikes != null)
				blow = act.strikes.damage_times;
			else
				onLaunch(act, actX, actZ);
		}
		if (actClock >= act.ends) {
			act = null;
			actChanges++;
		}
	}

	override public function show(delta:Float):Void {
		super.show(delta);
		if (actDrawn == actChanges)
			return;
		actDrawn = actChanges;
		if (act != null)
			skillLayer.play(act.clip, .1, false);
		else
			skillLayer.stop(.2);
	}

	// Puts on what the pack has worn: the parts merged into one model, and what is held under its nodes.
	function dress():Void {
		changesWorn = pack.changeCount;
		var shared = Table.shared;
		var names = [
			for (slot in PARTS)
				pack.worn.exists(slot) ? Table.item(pack.worn.get(slot)).model : shared.hero.bare.get(slot)
		];
		var weapon = pack.worn.get("weapon"), shield = pack.worn.get("shield");
		var now = names.concat([weapon == null ? "" : weapon.id, shield == null ? "" : shield.id]).join(" ");
		if (now == worn)
			return;
		worn = now;
		var key = names.join(" "), outfit = outfits.get(key);
		if (outfit == null) {
			var parts = [for (name in names) part(name)];
			outfit = Model3d.fromModels(parts, parts[0]);
			for (one in parts)
				one.dispose();
			outfits.set(key, outfit);
		}
		model.modelHandle = outfit.modelHandle;
		if (trail != null)
			trail.dispose();
		trail = null;
		for (one in held)
			one.dispose();
		held.resize(0);
		for (item in [weapon, shield])
			if (item != null) {
				var look = shared.models.get(Table.item(item).model), one = new Model3d(resources.loadModelData('assets/${look.file}'));
				var top = one.computeBounds().maxY;
				one.castShadowType = model.castShadowType;
				one.decalLayers = model.decalLayers;
				held.push(grips.get(look.hold).add(one));
				if (item == weapon && trailed) {
					trail = grips.get(look.hold).add(new Trail3d(new Vector3(0, .15, 0), new Vector3(0, top + shared.play.trail_past, 0)));
					trail.emitting = false;
					trail.lifetime = .2;
					trail.color = 0x7090c0ff;
					trail.endColor = 0x004070ff;
				}
			}
		stance(pack.weaponKind() ?? "melee");
	}

	/** Sets the shadow it casts, with what it holds.

		@param type  The shadow. */
	public function castAs(type:CastShadowType):Void {
		model.castShadowType = type;
		for (one in held) {
			one.castShadowType = type;
			one.decalLayers = model.decalLayers;
		}
	}

	// Stands as a kind of weapon asks, its run going on where it was.
	function stance(kind:String):Void {
		var space = runnings.get(kind);
		if (space == null)
			runnings.set(kind, space = Hero.runningFrom(Table.shared.weapon_kinds.get(kind).idle));
		if (space == running)
			return;
		running = space;
		var base = model.animator.base, time = base.time;
		base.playBlendSpace(running, .2);
		base.time = time;
	}

	function part(name:String):Model3d
		return new Model3d(resources.loadModelData('assets/${Table.shared.models.get(name).file}'));
}
