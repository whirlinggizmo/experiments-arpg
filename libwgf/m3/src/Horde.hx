/** A solid box in the kit's units, its color "#rrggbb". **/
typedef Block = {center:Array<Float>, size:Array<Float>, color:String};

/** What both engines' M3 read beside M2's data, assets/m3.json: the room, in the kit's units under its scale, and the monsters, their places in meters. **/
typedef HordeData = {
	room:{
		scale:Float,
		floors:Array<{piece:String, from:Array<Float>, to:Array<Float>, step:Float}>,
		blocks:Array<Block>,
		ramps:Array<{width:Float, degrees:Float, top:Array<Float>, thickness:Float, color:String}>,
		unseen:Array<{center:Array<Float>, size:Array<Float>}>,
		pieces:Array<{piece:String, at:Array<Float>, yaw_degrees:Float}>,
		ways:Array<{top:Array<Float>, foot:Array<Float>}>
	},
	hero_start:Array<Float>,
	// Seconds between two monsters' changes of a part.
	swap_every_seconds:Float,
	monsters:Array<{feet:Array<Float>, body:String, tint:String, parts:Array<String>, swap:String}>
};

/** M3's shared data, built into the application. **/
class Horde {
	public static final shared:HordeData = haxe.Json.parse(haxe.Resource.getString("m3"));
}
