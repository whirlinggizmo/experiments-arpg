/** What both engines' M2 read, assets/m2.json: meters, seconds, and radians, unless a name says otherwise. **/
typedef Shared = {
	room:{scale:Float, ramp_x:Float, pieces:Array<{piece:String, at:Array<Float>, yaw_degrees:Float}>},
	agent:{radius:Float, height:Float, step_height:Float, max_slope_degrees:Float},
	hero:{start:Array<Float>, run_speed:Float, health:Float, swing:{clip:String, time_scale:Float, strokes:Array<{hit_seconds:Float, end_seconds:Float}>, reach:Float, arc_degrees:Float, damage:Float}},
	monster:{
		run_speed:Float, turn_rate:Float, health:Float, path_ticks:Int,
		attack:{clips:Array<String>, start_distance:Float, hit_seconds:Float, reach:Float, arc_degrees:Float, damage:Float,
			rest_seconds:Float, lunge:Array<Array<Float>>},
		hit:{clip:String},
		death:{clip:String, respawn_seconds:Float}
	},
	burst:{seed:Int, count:Int, height:Float, color_start:String, color_end:String, speed:Array<Float>, gravity:Float,
		life:Array<Float>, size_start:Float, size_end:Float},
	script:{run_seconds:Float, stand_seconds:Float, turn_rate:Float, slash_every_seconds:Float},
	outfits:Array<{pack:String, name:String}>,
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
