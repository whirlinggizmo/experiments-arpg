/** A character's file, models/universal/<body>/<name>.glb. **/
typedef Outfit = {body:String, name:String};

/** One stroke of the hero's swing, its times in its clip's own. **/
typedef Stroke = {
	clip:String,
	hit_seconds:Float,
	end_seconds:Float,
	// The clip that returns to rest when no stroke follows; the stroke's own runs on.
	back:String,
	// The foot it turns on, that foot's place as it starts, and both feet's (left, right) as it ends, each (ahead, left).
	turns_on:String,
	at:Array<Float>,
	ends:Array<Array<Float>>
};

/** The hero's swing. `steps` is how far each clip steps ahead, so far, `step_rate` times a second. **/
typedef SwingData = {
	time_scale:Float,
	reach:Float,
	arc_degrees:Float,
	damage:Float,
	stance:Array<Array<Float>>,
	strokes:Array<Stroke>,
	step_rate:Float,
	steps:haxe.DynamicAccess<Array<Float>>
};

/** What both engines' M2 read, assets/m2.json: meters, seconds, and radians, unless a name says otherwise. **/
typedef Shared = {
	room:{scale:Float, ramp_x:Float, pieces:Array<{piece:String, at:Array<Float>, yaw_degrees:Float}>},
	agent:{radius:Float, height:Float, step_height:Float, max_slope_degrees:Float},
	hero:{
		start:Array<Float>, run_speed:Float, turn_rate:Float, health:Float, outfit:Outfit,
		clips:{idle:String, forward:String, forward_speed:Float, backward:String, backward_speed:Float},
		swing:SwingData
	},
	monster:{
		run_speed:Float, turn_rate:Float, health:Float, path_ticks:Int,
		clips:{idle:String, walk:String, walk_speed:Float, run:String, run_speed:{female:Float, male:Float}},
		attack:{clip:String, start_distance:Float, hit_seconds:Float, end_seconds:Float, reach:Float, arc_degrees:Float, damage:Float,
			rest_seconds:Float, lunge:Array<Array<Float>>, lunge_stops:Float},
		hit:{clip:String, seconds:Float},
		death:{clips:Array<String>, respawn_seconds:Float},
		rise:{clip:String, time_scale:Float, seconds:Float}
	},
	burst:{seed:Int, count:Int, height:Float, color_start:String, color_end:String, speed:Array<Float>, gravity:Float,
		life:Array<Float>, size_start:Float, size_end:Float},
	script:{run_seconds:Float, stand_seconds:Float, turn_rate:Float, slash_every_seconds:Float},
	outfits:Array<Outfit>,
	monsters:Array<{feet:Array<Float>, outfit:Int, tint:String}>
};

/** The shared data, built into the application. **/
class Data {
	public static final shared:Shared = haxe.Json.parse(haxe.Resource.getString("m2"));

	/** Returns a "#rrggbb" color, opaque. **/
	public static function color(text:String):Int {
		final rgb = Std.parseInt("0x" + text.substr(1));
		return wgf.Color.make(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255, 255);
	}
}
