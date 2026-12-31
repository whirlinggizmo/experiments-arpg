import wgf.*;

/** The inventory's pictures: each item's model drawn once into a texture of its cells' shape, under a light of its own. **/
class Pictures {
	// A cell's side in a picture's pixels, and the part of the picture the model fills.
	static inline final CELL = 64;
	static inline final FILLS = 0.86;
	static final low = new Vec3();
	static final high = new Vec3();

	static final all:Map<String, Texture> = [];

	/** Returns an item's picture; call `make` before. **/
	public static function of(id:String):Texture
		return all[id];

	/** Draws every item's, in a frame, once their models are loaded. **/
	public static function make() {
		final layer = Layer3d.create(), camera = Camera3d.create(), sun = Light.create(LightType.DIRECTIONAL);
		layer.setCamera(camera);
		layer.setAmbient(Color.WHITE, 0.8);
		layer.setTonemap(Layer3dTonemap.NEUTRAL, 1);
		camera.setOrthographic(true);
		camera.setClip(0.1, 20);
		camera.setPosition(0, 0, 10);
		camera.lookAt(0, 0, 0, 0, 1, 0);
		camera.setParent(layer);
		sun.setPosition(2, 4, 5);
		sun.lookAt(0, 0, 0, 0, 1, 0);
		sun.setIntensity(3);
		sun.setParent(layer);
		for (id => item in Table.shared.items) {
			final wide = item.size[0] * CELL, tall = item.size[1] * CELL, target = Texture.createTarget(wide, tall);
			final model = Model.create(Table.alone(item.model));
			// They are drawn once, so their edges are smooth whatever the hall's are.
			Render.setTargetMsaaSamples(target, 4);
			model.getBoundsMin(low);
			model.getBoundsMax(high);
			model.setPosition(-(low.x + high.x) / 2, -(low.y + high.y) / 2, -(low.z + high.z) / 2);
			model.setParent(layer);
			camera.setOrthoHeight(Math.max(high.y - low.y, (high.x - low.x) * tall / wide) / FILLS);
			if (Render.beginTarget(target)) {
				layer.draw();
				Render.endTarget();
			}
			model.destroy(ActorDestroy.DESTROY_CHILDREN);
			all[id] = target;
		}
		layer.destroy(ActorDestroy.DESTROY_CHILDREN);
	}
}
