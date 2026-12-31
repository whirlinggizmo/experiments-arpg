import helix.gyre.Model3d;
import helix.math.Quaternion;

/** M4's still test (docs/SPEC.md, "The still test"): places in the hall to look from, the zombies and the stains always where assets/m4_still.json
	has them, and a clock that goes by the frames drawn, so both engines draw the same frames however fast they are. */
class Still {
	/** The seconds a frame is worth. */
	public static final STEP = 1 / 60;

	/** The file, built into the application. */
	public static final data:StillData = haxe.Json.parse(haxe.Resource.getString("m4_still"));

	static final RADIANS = Math.PI / 180;

	final hero:Hero;
	final monsters:Array<Monster>;
	// The view a run looks from alone, or -1, and the frame of it that it stays at.
	final only:Int;
	final held:Int;
	var frame = -1;

	/** Gets the view it looks from, from 0. */
	public var view(default, null) = -1;

	/** Gets the seconds the view has been looked from, by its frames. */
	public var seconds(default, null) = 0.;

	/** Places the zombies, their blood and the stains.

		@param hero  The hero.
		@param monsters  The zombies, in the file's order.
		@param blood  The stains.
		@param gore  The zombies' blood.
		@param only  A view to stay at, for its picture, or -1 to look from each in turn.
		@param held  The frame it stays at. */
	public function new(hero:Hero, monsters:Array<Monster>, blood:Blood, gore:Gore, only:Int, held:Int) {
		this.hero = hero;
		this.monsters = monsters;
		this.only = only;
		this.held = held;
		for (i in 0...monsters.length) {
			var one = data.monsters[i], monster = monsters[i];
			place(monster, one.feet, one.yaw_degrees);
			play(monster.model, one.clip);
			if (one.blood > 0)
				gore.show(monster, one.blood, one.side);
		}
		play(hero.model, data.hero.clip);
		for (one in data.stains)
			blood.place(one.picture, one.size, one.at, one.yaw_degrees * RADIANS);
	}

	/** Goes to the next frame.

		@return  Whether it is the first from its view. */
	public function next():Bool {
		frame++;
		var frames = data.settle_frames + data.timed_frames, before = view;
		view = only >= 0 ? only : Std.int(Math.min(Std.int(frame / frames), data.views.length - 1));
		if (view != before) {
			var from = data.views[view];
			place(hero, from.hero, from.yaw_degrees);
		}
		seconds = (only >= 0 ? Std.int(Math.min(frame, held)) : frame % frames) * STEP;
		pose(hero.model, data.hero.seconds + seconds);
		for (i in 0...monsters.length)
			pose(monsters[i].model, data.monsters[i].seconds + seconds);
		return view != before;
	}

	static function place(fighter:Fighter, feet:Array<Float>, yawDegrees:Float):Void {
		// Out of the physics, so it stays where it is.
		fighter.enabled = false;
		var p = fighter.transform.position;
		p.set(feet[0], feet[1] + Data.shared.agent.height / 2, feet[2]);
		Quaternion.fromAxisAngle(0, 1, 0, yawDegrees * RADIANS, fighter.model.transform.rotation);
		fighter.resetInterpolation();
	}

	static function play(model:Model3d, clip:String):Void {
		model.animator.play(clip, 0);
		model.animator.base.speed = 0;
	}

	// A clip's time wraps as it loops.
	static function pose(model:Model3d, seconds:Float):Void
		model.animator.base.time = seconds;
}

/** assets/m4_still.json. */
typedef StillData = {
	settle_frames:Int,
	timed_frames:Int,
	hero:{clip:String, seconds:Float},
	views:Array<{hero:Array<Float>, yaw_degrees:Float}>,
	monsters:Array<{
		feet:Array<Float>,
		yaw_degrees:Float,
		clip:String,
		seconds:Float,
		blood:Int,
		side:Int
	}>,
	stains:Array<{
		picture:String,
		at:Array<Float>,
		size:Float,
		yaw_degrees:Float
	}>
}
