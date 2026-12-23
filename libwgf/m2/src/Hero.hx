import wgf.*;

/** The hero, moving as M1's does with the keys: two runs with an orientation warp, facing the aim, and a slash on the upper body. **/
class Hero extends Walker {
	static inline final SPEED = 4.2;
	static inline final FORWARD_SPEED = 4.29;
	static inline final BACKWARD_SPEED = 4.55;
	static inline final BLEND_RATE = 10.0;
	static inline final FADE = 0.2;
	static final PREFIX = "CharacterArmature|";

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
		space.add(PREFIX + "Idle", 0, 0);
		space.add(PREFIX + "Run_Forward", 0, 1);
		space.add(PREFIX + "Run_Backward", 0, -1);
		slash = body.findAnimation(PREFIX + "Sword_Slash");
		body.setAnimationLoop(true);
		body.playBlendSpace(space, 0);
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
		body.setAnimationSpeed(SPEED / (warp.backward ? BACKWARD_SPEED : FORWARD_SPEED));
		if (attack && !slashing)
			body.playLayerAnimation(0, slash, "Abdomen", 0.1, false);
		else if (body.getLayerState(0) == PlayState.COMPLETE)
			body.stopLayerAnimation(0, FADE);
	}

	/** Turns the joints over this frame's pose. **/
	public function pose()
		warp.apply(Warp.wrap(wanted - facing));
}
