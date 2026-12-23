import wgf.*;

/** The hero, moving as M1's does with the keys: two runs with an orientation warp, facing the aim, and a slash on the upper body. **/
class Hero extends Walker {
	static final SPEED = Data.shared.hero.run_speed;
	static inline final FORWARD_SPEED = 4.29;
	static inline final BACKWARD_SPEED = 4.55;
	static inline final BLEND_RATE = 10.0;
	static inline final FADE = 0.2;
	static final events = [0, 0, 0, 0];

	/** The slash's event, at the moment it hits. **/
	public static inline final SLASH = 1;

	/** The hero's health; without any left, the hero starts again. **/
	public var health(default, null) = Data.shared.hero.health;

	/** Whether hits don't count, as in the timed run. **/
	public var unhurt = false;

	var warp:Warp;
	var space:BlendSpace;
	var slash = -1;
	var speed = 0.0;
	var wanted = 0.0;

	override function start() {
		super.start();
		warp = new Warp(body, "UpperLeg.L", "Abdomen", [
			{name: "Abdomen", share: 0.3},
			{name: "Torso", share: 0.35},
			{name: "Chest", share: 0.35}
		], [{name: "Neck", share: 0.4}, {name: "Head", share: 0.6}]);
		space = BlendSpace.create();
		space.add(Walker.PREFIX + "Idle", 0, 0);
		space.add(Walker.PREFIX + "Run_Forward", 0, 1);
		space.add(Walker.PREFIX + "Run_Backward", 0, -1);
		slash = clip(Data.shared.hero.swing.clip);
		body.setAnimationLoop(true);
		body.playBlendSpace(space, 0);
		body.setLayerTimeScale(0, Data.shared.hero.swing.time_scale);
	}

	/** Moves toward (`mx`, `mz`), a direction or 0, facing the aim, once a frame. **/
	public function update(mx:Float, mz:Float, ax:Float, az:Float, attack:Bool, delta:Float) {
		look();
		final moving = mx != 0 || mz != 0;
		move(mx * SPEED, mz * SPEED);
		final slashing = body.getLayerState(0) == PlayState.PLAYING;
		if (moving || slashing || attack)
			wanted = Math.atan2(ax - x, az - z);
		turn(wanted, delta);
		if (warp.update(delta, facing, mx * SPEED, mz * SPEED)) {
			final time = body.getAnimationTime();
			body.playBlendSpace(space, FADE);
			body.setAnimationTime(time);
		}
		speed += ((moving ? 1 : 0) - speed) * (1 - Math.exp(-BLEND_RATE * delta));
		body.setBlendPosition(0, warp.backward ? -speed : speed);
		body.setAnimationTimeScale(SPEED / (warp.backward ? BACKWARD_SPEED : FORWARD_SPEED));
		if (attack && !slashing)
			body.playLayerAnimation(0, slash, "Abdomen", 0.1, false);
		else if (body.getLayerState(0) == PlayState.COMPLETE)
			body.stopLayerAnimation(0, FADE);
	}

	/** Returns whether the slash hits now, its clip at its event. **/
	public function strikes():Bool {
		var hits = false;
		for (i in 0...body.popAnimationEvents(events))
			hits = hits || events[i] == SLASH;
		return hits;
	}

	/** Hurts the hero. **/
	public function harm(damage:Float) {
		if (unhurt)
			return;
		health -= damage;
		if (health <= 0) {
			final start = Data.shared.hero.start;
			health = Data.shared.hero.health;
			stand(start[0], start[1], start[2]);
		}
	}

	/** Turns the joints over this frame's pose. **/
	public function pose()
		warp.apply(Warp.wrap(wanted - facing));
}
