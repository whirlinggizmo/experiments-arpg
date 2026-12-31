import wgf.*;

/**
	The zombies' parts, assets/models/horde/: files on each body's whole skeleton, whose textures are in one atlas. A zombie wears its parts
	merged into one mesh, so it is one draw, and casts its body's one shadow mesh. Every part the run may use, the swaps' too, is loaded before the fight.
**/
class Wardrobe {
	/** The parts' detail: low or high. **/
	public var detail(default, null):String;

	final count:Int;
	final parts:Map<String, Mesh> = [];
	final color = Loads.texture("models/horde/BaseColor.png");
	final normal = Loads.texture("models/horde/Normal.jpg");
	final surface = Loads.texture("models/horde/ORM.jpg");
	final shadows:Map<String, Mesh> = [];

	/** Loads what the first `count` monsters of the file wear, at a detail: low or high. **/
	public function new(count:Int, detail:String) {
		this.count = count;
		change(detail);
		for (i in 0...count) {
			final one = Horde.shared.monsters[i];
			if (!shadows.exists(one.body))
				shadows[one.body] = Mesh.createMerged([for (name in one.parts) part(one.body, name, "low")], part(one.body, "Head"));
		}
	}

	/** Begins to load the parts at a detail, which every mesh merged from now on has. Returns whether it is another than before. **/
	public function change(detail:String):Bool {
		if (this.detail == detail)
			return false;
		this.detail = detail;
		for (i in 0...count) {
			final one = Horde.shared.monsters[i];
			for (name in one.parts)
				part(one.body, name);
			part(one.body, one.swap);
		}
		return true;
	}

	/** Returns whether every part and the atlas are loaded. **/
	public function isReady():Bool {
		for (mesh in parts)
			if (Resource.getStatus(mesh) == ResourceStatus.PENDING)
				return false;
		return Resource.getStatus(color) != ResourceStatus.PENDING && Resource.getStatus(normal) != ResourceStatus.PENDING
			&& Resource.getStatus(surface) != ResourceStatus.PENDING;
	}

	/** Merges parts into a mesh, which is the caller's to release. **/
	public function merge(body:String, names:Array<String>):Mesh
		return Mesh.createMerged([for (name in names) part(body, name)], part(body, "Head"));

	/** Draws a merged mesh, once it is READY, with the atlas; its base color's alpha is where the skin's tint goes. **/
	public function paint(mesh:Mesh) {
		for (slot in 0...mesh.getMaterialCount()) {
			final material = mesh.getMaterial(slot);
			material.setTexture("base_color_texture", color);
			material.setTexture("normal_texture", normal);
			material.setTexture("metallic_roughness_texture", surface);
			material.setTexture("occlusion_texture", surface);
			material.setTexture("tint_mask_texture", color);
			material.setInt("tint_mask_channel", 3);
		}
	}

	/**
		Returns what every zombie of a body casts into a light's shadow map, whatever it wears: the low parts of the first of
		its body, merged on the skeleton their own meshes have. A light's view then has one draw for all that cast it, each in its own pose.
	**/
	public function shadow(body:String):Mesh
		return shadows[body];

	function part(body:String, name:String, ?detail:String):Mesh {
		detail ??= this.detail;
		final path = 'models/horde/$detail/$body/$name.glb';
		if (!parts.exists(path))
			parts[path] = Loads.mesh(path);
		return parts[path];
	}
}
