import haxe.DynamicAccess;
import wgf.*;

/** A model: its file in the suite's assets/, and the node it is held under or the part of the hero it is. **/
typedef Look = {
	file:String,
	?hold:String,
	?wear:String,
	?alone:String,
	?low:String,
	?hinge:String,
	?lid:String,
	?wants:String
};

/** An item's row. **/
typedef Kind = {
	name:String,
	size:Array<Int>,
	model:String,
	?slot:String,
	?kind:String,
	?damage:Float,
	?armor:Float,
	?mana:Float,
	?rarity:String,
	?skill:String,
	?restores:{?health:Float, ?mana:Float}
};

/** What falls: the chance that anything does, how many picks, the least and the most gold of one, and each pick's weight. **/
typedef Fall = {
	chance:Float,
	rolls:Int,
	gold:Array<Int>,
	table:DynamicAccess<Float>
};

/** One of a thing's states: how it looks, what is entered from it by what is done to it, and what falls as it is entered. **/
typedef State = {
	model:String,
	?on:DynamicAccess<String>,
	?solid:Array<Float>,
	?lid_degrees:Float,
	?seconds:Float,
	?drops:String
};

/** An item somebody has, or that lies on the floor. **/
typedef Carried = {id:String, rarity:String};

/** A way to attack. Its times are its clip's seconds. **/
typedef Skill = {
	name:String,
	aim:String,
	?needs:String,
	?cost:{?mana:Float, ?item:String},
	?clip:String,
	?moment:Float,
	?ends:Float,
	?every:Float,
	?range:Float,
	?strikes:{damage_times:Float},
	?launches:String,
	?damage_times:Float
};

typedef Shine = {color:String, candelas:Float, range:Float};

/** What a skill launches, and what it does where it lands. **/
typedef Launch = {
	path:String,
	?model:String,
	?color:String,
	?glow:Float,
	?light:Shine,
	?speed:Float,
	?gravity:Float,
	?life:Float,
	?sticks:Float,
	?seconds:Float,
	?height:Float,
	?lands:{damage:Float, ?radius:Float, ?leaves:String}
};

/** What a landing leaves on the floor. **/
typedef Ground = {
	color:String,
	light:Shine,
	seconds:Float,
	every:Float,
	damage:Float
};

/**
	The numbers of play: how near an item is picked up from; how far apart drops land and how far from a wall's face; the seconds one falls and how high it
	goes; where a launch begins, over the floor and ahead of the hero, and how thick it is to a monster; and how far past a weapon's end its trail goes.
**/
typedef Play = {
	reach:Float,
	drops_apart:Float,
	drops_clear:Float,
	fall_seconds:Float,
	fall_height:Float,
	launch_up:Float,
	launch_ahead:Float,
	launch_thick:Float,
	trail_past:Float
};

/** What both engines' M5 read, assets/items.json. **/
typedef TableData = {
	play:Play,
	models:DynamicAccess<Look>,
	rarities:DynamicAccess<{color:String, weight:Float}>,
	gold:{color:String, model:String, many:{from:Int, model:String}},
	items:DynamicAccess<Kind>,
	hero:{clips:String, wears:DynamicAccess<String>, bare:DynamicAccess<String>},
	weapon_kinds:DynamicAccess<{attack:String, idle:String, ?both_hands:Bool}>,
	mana:{most:Float, per_second:Float},
	bar:Array<String>,
	skills:DynamicAccess<Skill>,
	launches:DynamicAccess<Launch>,
	grounds:DynamicAccess<Ground>,
	things:DynamicAccess<{name:String, start:String, states:DynamicAccess<State>}>,
	places:Array<{thing:String, at:Array<Float>, yaw_degrees:Float}>,
	drops:DynamicAccess<Fall>
};

/** The item table, built into the application, and its models. **/
class Table {
	public static final shared:TableData = haxe.Json.parse(haxe.Resource.getString("items"));

	static final meshes:Map<String, Mesh> = [];
	static final merged:Map<String, Mesh> = [];

	/** Begins to load every model, so that nothing is waited for in the fight, and logs an error for each name that isn't in the table. **/
	public static function load() {
		for (name in shared.models.keys()) {
			mesh(name);
			alone(name);
			lying(name);
		}
		for (id => item in shared.items)
			known('item $id', item.model);
		for (name in shared.bar)
			if (!shared.skills.exists(name))
				Log.message(LogLevel.ERROR, 'items.json: the bar names the skill $name, which isn\'t there');
		for (name => launch in shared.launches)
			if (launch.model != null)
				known('launch $name', launch.model);
		for (name => thing in shared.things)
			for (state in thing.states)
				known('thing $name', state.model);
		known("gold", shared.gold.model);
		known("gold", shared.gold.many.model);
		for (part => model in shared.hero.bare)
			known('bare $part', model);
	}

	/** Returns a model's mesh, which the table keeps. **/
	public static function mesh(model:String):Mesh
		return file(shared.models[model].file);

	/**
		Returns the mesh of a model that isn't worn, for the floor and the inventory: a garment's without anyone in it. It is one part where
		its materials differ in color alone, so that many on the floor take fewer draws.
	**/
	public static function alone(model:String):Mesh
		return whole(shared.models[model].alone ?? shared.models[model].file);

	/** Returns the mesh a model lies on the floor as: the light one where the settings' detail is low, or while that loads in the fight, the full one. **/
	public static function lying(model:String):Mesh {
		final low = shared.models[model].low;
		if (low == null || Quality.text("detail") != "low")
			return alone(model);
		final light = whole(low), full = alone(model);
		return Resource.getStatus(light) != ResourceStatus.READY && Resource.getStatus(full) == ResourceStatus.READY ? full : light;
	}

	/** Returns whether what lies on the floor has loaded as the settings' detail has it, or failed; loads it. **/
	public static function isLying():Bool {
		var all = true;
		if (Quality.text("detail") == "low")
			for (model in shared.models)
				if (model.low != null && Resource.getStatus(whole(model.low)) == ResourceStatus.PENDING)
					all = false;
		return all;
	}

	static function whole(path:String):Mesh {
		if (!merged.exists(path)) {
			merged[path] = Mesh.createMerged([file(path)], cast 0);
			Loads.add('$path in one', merged[path]);
		}
		return merged[path];
	}

	static function file(path:String):Mesh {
		if (!meshes.exists(path))
			meshes[path] = Loads.mesh(path);
		return meshes[path];
	}

	/** Returns the hero's clips. **/
	public static function clips():Mesh
		return clipped ??= Loads.mesh(shared.hero.clips);

	static var clipped:Null<Mesh> = null;

	public static inline function item(carried:Carried):Kind
		return shared.items[carried.id];

	/** Returns the model of an item. **/
	public static inline function look(carried:Carried):Look
		return shared.models[item(carried).model];

	/** Returns a row's names in one order, the same in every build. **/
	public static function names(row:DynamicAccess<Dynamic>):Array<String> {
		final all = row.keys();
		all.sort(Reflect.compare);
		return all;
	}

	static function known(who:String, model:String)
		if (!shared.models.exists(model))
			Log.message(LogLevel.ERROR, 'items.json: $who names the model $model, which isn\'t there');
}
