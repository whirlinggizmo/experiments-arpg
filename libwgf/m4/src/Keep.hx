/** A piece in its place; one that `opens` has a hole in it where it hides the hero. **/
typedef Placed = {piece:String, at:Array<Float>, yaw_degrees:Float, ?opens:Bool};

typedef Box = {center:Array<Float>, size:Array<Float>};

/** One of the hall's lights: its intensity is in candelas, its flicker and its path worked out from the fight's seconds. **/
typedef Lit = {
	kind:String,
	at:Array<Float>,
	color:String,
	intensity:Float,
	range:Float,
	casts:Bool,
	flicker:Null<{depth:Float, rate:Float, phase:Float}>,
	?path:{radius:Float, seconds:Float, phase:Float}
};

/** The pictures laid on the floor: a blow's blood and that of the dead, at most `most` at once, the soot that stays, and the blood on the zombies. **/
typedef Stains = {
	most:Int,
	reach:Float,
	color:String,
	roughness:Float,
	stays_seconds:Float,
	fade_seconds:Float,
	hit:{pictures:Array<String>, size:Array<Float>, ahead:Float},
	death:{pictures:Array<String>, size:Array<Float>, from:Float, grow_seconds:Float},
	bodies:{
		picture:String,
		least:Int,
		most:Int,
		height:Float,
		depth:Float,
		reach:Float,
		spots:Float
	},
	scorches:Array<{
		picture:String,
		at:Array<Float>,
		size:Float,
		yaw_degrees:Float,
		roughness:Float
	}>
};

/** Particles of smoke or dust: sizes and lives from the least to the most or the first to the last, `alpha` where they are thickest, that part of their lives in. **/
typedef Puffs = {
	life:Array<Float>,
	size:Array<Float>,
	speed:Float,
	spread:Float,
	color:String,
	alpha:Float,
	thickest:Float
};

/** What both engines' M4 read beside the monsters, assets/m4.json: the hall and its lights, in meters. **/
typedef KeepData = {
	floor:{piece:String, size:Float, from:Array<Float>, to:Array<Float>},
	walls:Array<Placed>,
	props:Array<Placed>,
	hole:{inner:Float, outer:Float},
	flames:Dynamic,
	solids:Array<Box>,
	unseen:Array<Box>,
	ambient:{color:String, intensity:Float},
	exposure:Float,
	background:String,
	bloom:{strength:Float, threshold:Float, radius:Float},
	grading:{contrast:Float, saturation:Float, filter:String},
	decals:Stains,
	smoke:Puffs & {rate:Float, above:Float, wander:Float},
	dust:Puffs & {
		chance:Float,
		count:Int,
		around:Float,
		drag:Float,
		falls:Array<{seconds:Float, ahead:Float}>,
		rises:{seconds:Float, ahead:Float}
	},
	spray:{
		chance:Float,
		count:Int,
		height:Float,
		around:Float,
		life:Array<Float>,
		size:Float,
		size_varies:Float,
		speed:Array<Float>,
		rise_degrees:Float,
		spread:Float,
		gravity:Float,
		stretch_seconds:Float,
		color:String
	},
	hero_light:{offset:Array<Float>, color:String, intensity:Float, range:Float, cone:Array<Float>, casts:Bool},
	lights:Array<Lit>
};

/** M4's shared data, built into the application. **/
class Keep {
	public static final shared:KeepData = haxe.Json.parse(haxe.Resource.getString("m3"));
}
