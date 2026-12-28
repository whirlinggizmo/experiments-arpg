import wgf.*;

/** assets/m4_still.json. **/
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

/**
	M4's still test (docs/SPEC.md, "The still test"): places in the hall to look from in turn, with the zombies and the stains where assets/m4_still.json has
	them. Nothing is simulated. The clock goes by the frames drawn, a 60th of a second each, and starts again for each view.
**/
class Still {
	public static final data:StillData = haxe.Json.parse(haxe.Resource.getString("still"));

	/** The seconds of a frame. **/
	public static inline final STEP = 1 / 60;

	/** The view looked from, -1 before the first, and the seconds of its clock. **/
	public var view(default, null) = -1;

	public var seconds(default, null) = 0.0;

	final hero:Hero;
	final zombies:Array<Zombie>;
	final blood:Blood;
	final gore:Gore;
	// The one view to stay at, or -1, and the frame of it to stay at.
	final only:Int;
	final stay:Int;
	// The frames so far, each one's clip's seconds, and the hero's.
	var frame = 0;
	final lasts:Array<Float> = [];
	var idles = 0.0;

	public function new(hero:Hero, zombies:Array<Zombie>, blood:Blood, gore:Gore, only:Int, stay:Int) {
		this.hero = hero;
		this.zombies = zombies;
		this.blood = blood;
		this.gore = gore;
		this.only = only < data.views.length ? only : -1;
		this.stay = stay;
	}

	/** Puts the zombies and the stains in their places, once the files are loaded. **/
	public function start() {
		for (i => zombie in zombies) {
			final one = data.monsters[i], body = zombie.body, clip = zombie.clip(one.clip);
			zombie.actor.setPosition(one.feet[0], one.feet[1] + Walker.HEIGHT / 2, one.feet[2]);
			zombie.actor.snap();
			zombie.look();
			zombie.turn(one.yaw_degrees * Math.PI / 180, 1e9);
			body.playAnimation(clip, 0);
			body.setAnimationLoop(true);
			body.setAnimationTimeScale(0);
			body.snap();
			lasts.push(body.getAnimationDuration(clip));
			gore.wound(zombie, i, one.side, one.blood);
		}
		for (one in data.stains)
			blood.lie(one.picture, one.at[0], one.at[1], one.at[2], one.size, one.yaw_degrees * Math.PI / 180);
		final body = hero.body, clip = hero.clip(data.hero.clip);
		body.playAnimation(clip, 0);
		body.setAnimationLoop(true);
		body.setAnimationTimeScale(0);
		idles = body.getAnimationDuration(clip);
	}

	/** Goes on a frame: the next view's first, or the next of this one. Returns whether the view is another. **/
	public function next():Bool {
		final frames = data.settle_frames + data.timed_frames, before = view;
		view = only >= 0 ? only : Std.int(Math.min(Std.int(frame / frames), data.views.length - 1));
		final moved = view != before;
		if (moved) {
			final from = data.views[view].hero;
			hero.actor.setPosition(from[0], from[1] + Walker.HEIGHT / 2, from[2]);
			hero.actor.snap();
			hero.look();
			hero.turn(data.views[view].yaw_degrees * Math.PI / 180, 1e9);
			hero.body.snap();
		}
		seconds = (only >= 0 ? Std.int(Math.min(frame, stay)) : frame % frames) * STEP;
		frame++;
		for (i => zombie in zombies)
			zombie.body.setAnimationTime((data.monsters[i].seconds + seconds) % lasts[i]);
		hero.body.setAnimationTime((data.hero.seconds + seconds) % idles);
		return moved;
	}
}
