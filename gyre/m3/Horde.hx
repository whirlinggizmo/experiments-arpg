/** What both engines' M3 read beside M2's data (assets/m3.json, docs/SPEC.md): the room in the kit's units under its scale, the hero's
	start and the monsters' places in meters. */
class Horde {
	/** The file, built into the application. */
	public static final shared:HordeData = haxe.Json.parse(haxe.Resource.getString("m3"));
}

typedef HordeData = {
	room:{
		scale:Float,
		floors:Array<{
			piece:String,
			from:Array<Float>,
			to:Array<Float>,
			step:Float
		}>,
		blocks:Array<{center:Array<Float>, size:Array<Float>, color:String}>,
		ramps:Array<{
			width:Float,
			degrees:Float,
			top:Array<Float>,
			thickness:Float,
			color:String
		}>,
		unseen:Array<{center:Array<Float>, size:Array<Float>}>,
		pieces:Array<{piece:String, at:Array<Float>, yaw_degrees:Float}>,
		ways:Array<{top:Array<Float>, foot:Array<Float>}>
	},
	hero_start:Array<Float>,
	swap_every_seconds:Float,
	monsters:Array<ZombieData>
}

typedef ZombieData = {
	feet:Array<Float>,
	body:String,
	tint:String,
	parts:Array<String>,
	swap:String
}
