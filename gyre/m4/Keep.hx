import Wardrobe.ZombieData;

/** What both engines' M4 read beside M2's data (assets/m4.json, docs/SPEC.md), in meters. */
class Keep {
	/** The file, built into the application. */
	public static final shared:KeepData = haxe.Json.parse(haxe.Resource.getString("m4"));
}

typedef KeepData = {
	floor:{
		piece:String,
		size:Float,
		from:Array<Float>,
		to:Array<Float>
	},
	walls:Array<PlacedData>,
	props:Array<PlacedData>,
	hole:{inner:Float, outer:Float},
	flames:haxe.DynamicAccess<Array<Array<Float>>>,
	solids:Array<BoxData>,
	unseen:Array<BoxData>,
	ambient:{color:String, intensity:Float},
	background:String,
	smoke:{
		> PuffData,
		rate:Float,
		above:Float
	},
	dust:{
		> PuffData,
		count:Int,
		around:Float,
		drag:Float,
		chance:Float,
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
	hero_light:{
		offset:Array<Float>,
		color:String,
		intensity:Float,
		range:Float,
		cone:Array<Float>
	},
	lights:Array<LightData>,
	hero_start:Array<Float>,
	swap_every_seconds:Float,
	monsters:Array<ZombieData>,
	exposure:Float,
	bloom:{strength:Float, threshold:Float, radius:Float},
	grading:{contrast:Float, saturation:Float, filter:String},
	decals:{
		most:Int,
		reach:Float,
		color:String,
		roughness:Float,
		stays_seconds:Float,
		fade_seconds:Float,
		hit:{pictures:Array<String>, size:Array<Float>, ahead:Float},
		death:{
			pictures:Array<String>,
			size:Array<Float>,
			from:Float,
			grow_seconds:Float
		},
		scorches:Array<{
			picture:String,
			at:Array<Float>,
			size:Float,
			yaw_degrees:Float,
			roughness:Float
		}>,
		bodies:{
			picture:String,
			least:Float,
			most:Float,
			height:Float,
			depth:Float,
			reach:Float,
			spots:Float
		}
	}
}

typedef PlacedData = {
	piece:String,
	at:Array<Float>,
	yaw_degrees:Float,
	?opens:Bool
}

typedef PuffData = {
	life:Array<Float>,
	size:Array<Float>,
	speed:Float,
	spread:Float,
	color:String,
	alpha:Float,
	thickest:Float
}

typedef BoxData = {center:Array<Float>, size:Array<Float>}

typedef LightData = {
	kind:String,
	at:Array<Float>,
	color:String,
	intensity:Float,
	range:Float,
	?flicker:{depth:Float, rate:Float, phase:Float},
	?path:{radius:Float, seconds:Float, phase:Float},
	casts:Bool
}
