import wgf.*;

/**
	The marker on the floor under the hero: a circle of runes that turns slowly between two rings, and flares as the hero is hit; a chevron the way the hero moves, which fades while the hero stands, and a smaller one
	farther out the way the hero faces.
**/
class Marker {
	static inline final SIZE = 2.4;
	static inline final ABOVE = 0.025;
	static inline final TURN_RATE = 18.0;
	static inline final FADE_RATE = 12.0;
	static inline final WARM = 0xffe2bd;
	// The runes: the seconds of a turn and of a breath, and how fast a flare fades.
	static inline final TURN = 24.0;
	static inline final BREATH = 3.2;
	static inline final FLARES = 0.45;

	final hero:Hero;
	final runes:Model;
	final facing:Model;
	final moving:Model;
	var way = 0.0;
	var shown = 0.0;
	var seconds = 0.0;
	var health = 0.0;
	var flare = 0.0;

	public function new(hero:Hero) {
		this.hero = hero;
		piece("Ring", WARM, 90);
		runes = piece("Runes", WARM, 0);
		facing = piece("Facing", 0x9fd8ff, 200);
		moving = piece("Moving", WARM, 0);
	}

	/** Turns the chevrons as of this frame. **/
	public function show(delta:Float) {
		seconds += delta;
		if (hero.health < health)
			flare = 1;
		health = hero.health;
		runes.setRotation(0, seconds * 2 * Math.PI / TURN, 0);
		// They breathe between dim and clear, and a hit turns them bright and red.
		final breath = 0.5 + 0.5 * Math.sin(seconds * 2 * Math.PI / BREATH);
		runes.setTint(Color.make(255, Math.round(226 - 150 * flare), Math.round(189 - 130 * flare), Math.round(Math.max(110 + 70 * breath, 255 * flare))));
		flare = Math.max(0, flare - delta / FLARES);
		facing.setRotation(0, hero.drawnFacing, 0);
		final moves = hero.moveX != 0 || hero.moveZ != 0;
		if (moves) {
			final to = Math.atan2(hero.moveX, hero.moveZ);
			// From standing, it shows the new way at once; from another way, it turns to it.
			way = shown < 0.05 ? to : way + Warp.wrap(to - way) * (1 - Math.exp(-TURN_RATE * delta));
		}
		shown += ((moves ? 1 : 0) - shown) * (1 - Math.exp(-FADE_RATE * delta));
		moving.setRotation(0, way, 0);
		moving.setTint(Color.make(WARM >> 16 & 255, WARM >> 8 & 255, WARM & 255, Math.round(210 * shown)));
	}

	function piece(name:String, rgb:Int, alpha:Int):Model {
		final mesh = Mesh.createPlane(SIZE, SIZE, 1), model = Model.create(mesh);
		Resource.release(mesh);
		final material = Material.create(MaterialShading.UNLIT), texture = Texture.create('keep/Marker_$name.png');
		material.setTexture("base_color_texture", texture);
		material.setAlphaMode(AlphaMode.BLEND, 0);
		Resource.release(texture);
		model.setMaterial(-1, material);
		Resource.release(material);
		model.setTint(Color.make(rgb >> 16 & 255, rgb >> 8 & 255, rgb & 255, alpha));
		model.setShadowCasting(false);
		model.setPosition(0, ABOVE - Walker.HEIGHT / 2, 0);
		model.setParent(hero.actor);
		return model;
	}
}
