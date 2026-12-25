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
	hero_light:{offset:Array<Float>, color:String, intensity:Float, range:Float, cone:Array<Float>, casts:Bool},
	lights:Array<Lit>
};

/** M4's shared data, built into the application. **/
class Keep {
	public static final shared:KeepData = haxe.Json.parse(haxe.Resource.getString("m3"));
}
