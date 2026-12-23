/** One stroke of a swing: its clip, the moments it hits and gives way to the next, and the return to rest played when none follows. **/
typedef Stroke = {
	clip:String,
	hit:Float,
	end:Float,
	?back:String,
	// Where a stroke steps: the foot it turns on (0 the left, 1 the right) and that foot's place from the hero as it starts, and both feet's
	// as it ends, each (ahead, left) in meters.
	?turns:{foot:Int, at:Array<Float>},
	?ends:Array<Array<Float>>
};

/** What tells one hero's character from another's: its skeleton's names, its clips, and their speeds. **/
typedef Kit = {
	idle:String,
	forward:String,
	forward_speed:Float,
	backward:String,
	backward_speed:Float,
	thigh:String,
	toes:Array<String>,
	spine:Array<{name:String, share:Float}>,
	head:Array<{name:String, share:Float}>,
	// The bone a swing plays from while running, and while standing (null: the same).
	upper:String,
	whole:Null<String>,
	time_scale:Float,
	// How far each swing's clip steps ahead while standing, meters so far at 30 frames a second, or null where they don't.
	steps:Null<Map<String, Array<Float>>>,
	// Both feet's places standing, as a stroke's ends.
	stance:Null<Array<Array<Float>>>,
	strokes:Array<Stroke>
};
