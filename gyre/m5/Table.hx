import haxe.DynamicAccess;

/** What both engines' M5 read (assets/items.json, docs/SPEC.md), in meters and seconds. */
class Table {
	/** The file, built into the application. */
	public static final shared:TableData = haxe.Json.parse(haxe.Resource.getString("items"));

	/** Returns a carried item's row.

		@param carried  The item.
		@return  The row. */
	public static function item(carried:Carried):ItemData
		return shared.items.get(carried.id);

	/** Returns a row's names in the order of their characters' codes.

		@param row  The row.
		@return  The names. */
	public static function names(row:DynamicAccess<Dynamic>):Array<String> {
		var all = row.keys();
		all.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return all;
	}
}

/** An item somebody has, or that lies on the floor. */
typedef Carried = {id:String, rarity:String};

typedef TableData = {
	play:PlayData,
	models:DynamicAccess<LookData>,
	rarities:DynamicAccess<{color:String, weight:Float}>,
	gold:{color:String, model:String, many:{from:Int, model:String}},
	items:DynamicAccess<ItemData>,
	hero:{clips:String, wears:DynamicAccess<String>, bare:DynamicAccess<String>},
	weapon_kinds:DynamicAccess<{attack:String, idle:String, ?both_hands:Bool}>,
	mana:{most:Float, per_second:Float},
	bar:Array<String>,
	skills:DynamicAccess<SkillData>,
	launches:DynamicAccess<LaunchData>,
	grounds:DynamicAccess<GroundData>,
	things:DynamicAccess<{name:String, start:String, states:DynamicAccess<StateData>}>,
	places:Array<{thing:String, at:Array<Float>, yaw_degrees:Float}>,
	drops:DynamicAccess<DropData>
}

typedef PlayData = {
	reach:Float,
	drops_apart:Float,
	drops_clear:Float,
	fall_seconds:Float,
	fall_height:Float,
	launch_up:Float,
	launch_ahead:Float,
	launch_thick:Float,
	trail_past:Float
}

/** A model: its file, the node it is held under or the part of the hero it is, and what lies on the floor in its place. */
typedef LookData = {
	file:String,
	?hold:String,
	?wear:String,
	?alone:String,
	?low:String,
	?hinge:String,
	?lid:String
}

typedef ItemData = {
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
}

typedef SkillData = {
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
}

typedef ShineData = {color:String, candelas:Float, range:Float};

/** What a skill launches, and what it does where it lands. */
typedef LaunchData = {
	path:String,
	?model:String,
	?color:String,
	?glow:Float,
	?light:ShineData,
	?speed:Float,
	?gravity:Float,
	?life:Float,
	?sticks:Float,
	?seconds:Float,
	?height:Float,
	?lands:{damage:Float, ?radius:Float, ?leaves:String}
}

/** What a landing leaves on the floor. */
typedef GroundData = {
	color:String,
	light:ShineData,
	seconds:Float,
	every:Float,
	damage:Float
}

/** One of a thing's states: how it looks, the state that what is done to it leads to, and what falls as it is entered. */
typedef StateData = {
	model:String,
	?on:DynamicAccess<String>,
	?solid:Array<Float>,
	?lid_degrees:Float,
	?seconds:Float,
	?drops:String
}

/** What falls: the chance that anything does, how many picks, the least and the most gold of one, and each pick's weight. */
typedef DropData = {
	chance:Float,
	rolls:Int,
	gold:Array<Int>,
	table:DynamicAccess<Float>
}
