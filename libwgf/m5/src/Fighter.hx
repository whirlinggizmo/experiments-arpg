import Table.Carried;
import wgf.*;

/**
	M2's hero, dressed by what is in its pack: the head, the body and the feet merged into one skinned mesh, and the weapon and the shield under
	their nodes. A change shows once its mesh is merged, going on in the clip as before.
**/
class Fighter extends Hero {
	// How far past a weapon's end its trail goes, which is about as far as a stroke hits.
	static inline final PAST = 0.7;
	// The armor that halves a hit.
	static inline final HALVES = 50.0;
	static final PARTS = ["head", "body", "feet"];
	static final high = new Vec3();

	public final pack:Pack;

	/** What skills are paid with; it comes back by itself. **/
	public var mana(default, null) = Table.shared.mana.most;

	// Given each model that is on the hero, to set how it is drawn.
	final dress:Model->Void;
	final held:Array<Model> = [];
	final spaces:Map<String, BlendSpace> = [];
	var seen = 0;
	var parts:String;
	var next:Null<Model> = null;

	public function new(layer:Layer3d, pack:Pack, dressedBy:Model->Void, x:Float, feet:Float, z:Float) {
		final mesh = merge(pack);
		super(layer, mesh, Table.clips(), x, feet, z);
		Loads.add("the hero", mesh);
		this.pack = pack;
		dress = dressedBy;
		parts = names(pack).join(" ");
		dress(body);
	}

	/** Returns the hit's damage: the weapon's, or 0 with empty hands. **/
	public function damage():Float
		return pack.worn["weapon"] == null ? 0 : Table.item(pack.worn["weapon"]).damage;

	public function mostMana():Float
		return Table.shared.mana.most + pack.sum("mana");

	/** Uses an item up. Returns false where it doesn't restore anything that is missing. **/
	public function drink(item:Carried):Bool {
		final gives = Table.item(item).restores;
		if (gives == null)
			return false;
		final heals = gives.health != null && health < Data.shared.hero.health, fills = gives.mana != null && mana < mostMana();
		if (heals)
			health = Math.min(Data.shared.hero.health, health + gives.health);
		if (fills)
			mana = Math.min(mostMana(), mana + gives.mana);
		return heals || fills;
	}

	override function start() {
		paint(body);
		super.start();
		spaces["melee"] = space;
		hold();
	}

	override public function tick(mx:Float, mz:Float, ax:Float, az:Float, pressed:Bool, held:Bool, holding:Bool, delta:Float) {
		redress();
		mana = Math.min(mostMana(), mana + Table.shared.mana.per_second * delta);
		final swings = pack.kind() == "melee";
		super.tick(mx, mz, ax, az, swings && pressed, swings && held, holding, delta);
	}

	override public function harm(damage:Float)
		super.harm(damage * HALVES / (HALVES + pack.sum("armor")));

	// Follows what is worn.
	function redress() {
		if (seen != pack.changes) {
			seen = pack.changes;
			final now = names(pack).join(" ");
			if (now != parts) {
				parts = now;
				if (next != null)
					next.destroy(ActorDestroy.DESTROY_CHILDREN);
				final mesh = merge(pack);
				next = Model.create(mesh);
				Resource.release(mesh);
				next.setAnimations(clips);
			} else
				hold();
		}
		if (next == null || next.getChildCount() == 0 || next.getAnimationCount() == 0)
			return;
		final time = body.getAnimationTime();
		dress(next);
		paint(next);
		// What is held goes with the body it is under.
		replace(next);
		next = null;
		held.resize(0);
		body.setAnimationLoop(true);
		body.playBlendSpace(space, 0);
		body.setAnimationTime(time);
		body.setLayerTimeScale(0, 0);
		rig();
		hold();
		drawn = -1;
	}

	// Puts the weapon and the shield in the hands, and stands as the weapon asks.
	function hold() {
		for (model in held)
			model.destroy(ActorDestroy.DESTROY_CHILDREN);
		held.resize(0);
		for (slot in ["weapon", "shield"]) {
			final item = pack.worn[slot];
			if (item == null)
				continue;
			final look = Table.look(item), model = Model.create(Table.mesh(Table.item(item).model));
			model.setParent(body.findNode(look.hold));
			dress(model);
			held.push(model);
			if (slot == "weapon" && trailed) {
				model.getBoundsMax(high);
				trail.setParent(body.findNode(look.hold));
				trail.setEdge(0, 0.15, 0, 0, high.y + PAST, 0);
			}
		}
		final kind = pack.kind() ?? "melee";
		if (!spaces.exists(kind)) {
			final clips = Hero.data.clips, made = BlendSpace.create();
			made.add(Table.shared.weapon_kinds[kind].idle, 0, 0);
			made.add(clips.forward, 0, 1);
			made.add(clips.backward, 0, -1);
			spaces[kind] = made;
		}
		if (space != spaces[kind]) {
			space = spaces[kind];
			final time = body.getAnimationTime();
			body.playBlendSpace(space, Hero.FADE);
			body.setAnimationTime(time);
		}
	}

	// The hero is seen from outside alone.
	static function paint(model:Model) {
		final mesh = model.getMesh();
		for (slot in 0...mesh.getMaterialCount())
			mesh.getMaterial(slot).setDoubleSided(false);
	}

	static function names(pack:Pack):Array<String>
		return [for (part in PARTS) pack.worn[part] != null ? Table.item(pack.worn[part]).model : Table.shared.hero.bare[part]];

	static function merge(pack:Pack):Mesh {
		final all = [for (name in names(pack)) Table.mesh(name)];
		return Mesh.createMerged(all, all[0]);
	}
}
