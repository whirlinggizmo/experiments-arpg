/** What both engines' M2 read (assets/m2.json, docs/SPEC.md): meters, seconds and radians, unless a name says otherwise. */
class Data {
	/** The file, built into the application. */
	public static final shared:SharedData = haxe.Json.parse(haxe.Resource.getString("m2"));

	/** Reads a color.

		@param text  The color, `#rrggbb`.
		@return  The color, `0xAARRGGBB`, opaque. */
	public static function color(text:String):Int
		return 0xff000000 | Std.parseInt("0x" + text.substr(1));
}

typedef SharedData = {
	room:{scale:Float, ramp_x:Float, pieces:Array<{piece:String, at:Array<Float>, yaw_degrees:Float}>},
	agent:{
		radius:Float,
		height:Float,
		step_height:Float,
		max_slope_degrees:Float
	},
	hero:HeroData,
	monster:MonsterData,
	burst:{
		count:Int,
		height:Float,
		color_start:String,
		color_end:String,
		speed:Array<Float>,
		gravity:Float,
		life:Array<Float>,
		size_start:Float,
		size_end:Float
	},
	script:{
		run_seconds:Float,
		stand_seconds:Float,
		turn_rate:Float,
		slash_every_seconds:Float
	},
	outfits:Array<OutfitData>,
	monsters:Array<{feet:Array<Float>, outfit:Int, tint:String}>
}

typedef OutfitData = {body:String, name:String}

typedef HeroData = {
	start:Array<Float>,
	run_speed:Float,
	turn_rate:Float,
	health:Float,
	outfit:OutfitData,
	clips:{
		idle:String,
		forward:String,
		forward_speed:Float,
		backward:String,
		backward_speed:Float
	},
	swing:SwingData
}

typedef SwingData = {
	time_scale:Float,
	reach:Float,
	arc_degrees:Float,
	damage:Float,
	stance:Array<Array<Float>>,
	strokes:Array<StrokeData>,
	step_rate:Float,
	steps:haxe.DynamicAccess<Array<Float>>
}

/** One stroke, its times its clip's own. A foot's place is (ahead, left) of the hero. */
typedef StrokeData = {
	clip:String,
	hit_seconds:Float,
	end_seconds:Float,
	back:String,
	turns_on:String,
	at:Array<Float>,
	ends:Array<Array<Float>>
}

typedef MonsterData = {
	run_speed:Float,
	turn_rate:Float,
	health:Float,
	path_ticks:Int,
	clips:{
		idle:String,
		walk:String,
		walk_speed:Float,
		run:String,
		run_speed:haxe.DynamicAccess<Float>
	},
	attack:{
		clip:String,
		start_distance:Float,
		hit_seconds:Float,
		end_seconds:Float,
		reach:Float,
		arc_degrees:Float,
		damage:Float,
		rest_seconds:Float,
		lunge:Array<Array<Float>>,
		lunge_stops:Float
	},
	hit:{clip:String, seconds:Float},
	death:{clips:Array<String>, respawn_seconds:Float},
	rise:{clip:String, time_scale:Float, seconds:Float}
}
