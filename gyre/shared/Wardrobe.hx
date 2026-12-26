import helix.gyre.Material3d;
import helix.gyre.Model3d;
import helix.gyre.ResourceHandle;
import helix.gyre.Resources;
import helix.services.models.ModelData;
import helix.services.shaders.Shader;

/** The zombies' outfits: each set of parts merged into one model the first time it is worn, and shared by every zombie that wears the
	same. Every part has its textures in one atlas, so an outfit is one draw, however many wear it. */
class Wardrobe {
	/** Gets the atlas's material, its skin in each zombie's own color. */
	public final materialHandle:ResourceHandle<Material3d>;

	/** Gets how many outfits have been merged. */
	public var outfitCount(default, null) = 0;

	static inline final ATLAS = "assets/models/horde/atlas.gltf";

	final resources:Resources;
	final detail:String;
	// Each outfit's merged model, which isn't in the scene, by its body and parts.
	final outfits = new Map<String, Model3d>();

	/** Creates a wardrobe.

		@param resources  The application's, the parts and the atlas loaded.
		@param detail  The parts' detail: `low` or `high`.
		@param shader  The zombies' surface shader, whose instance uniform `skin` colors the skin. */
	public function new(resources:Resources, detail:String, shader:Shader) {
		this.resources = resources;
		this.detail = detail;
		// The atlas's images are a model file's, as its base color has colors where its alpha is 0, which an image loaded by itself loses in
		// a page.
		var atlas = new Model3d(resources.loadModelData(ATLAS));
		materialHandle = resources.cloneMaterial3d(atlas.meshes[0].materialHandle, resources.createShader(shader));
		atlas.dispose();
	}

	/** Loads the atlas, and the parts of the zombies with the ones they swap, for a scene's preload.

		@param resources  The application's.
		@param detail  The parts' detail.
		@param zombies  The zombies. */
	public static function load(resources:Resources, detail:String, zombies:Array<ZombieData>):Void {
		resources.loadModelData(ATLAS);
		for (one in zombies)
			for (part in one.parts.concat([one.swap]))
				resources.loadModelData(file(detail, one.body, part));
	}

	/** Returns a zombie's parts with its swap in the place of the part of its kind.

		@param one  The zombie.
		@return  The parts. */
	public static function swapped(one:ZombieData):Array<String> {
		var kind = kindOf(one.swap);
		return [for (part in one.parts) kindOf(part) == kind ? one.swap : part];
	}

	/** Returns an outfit's model data, merged when it wasn't before.

		@param body  The body: `female` or `male`.
		@param parts  Its parts.
		@return  The data's handle, which the wardrobe retains. */
	public function outfit(body:String, parts:Array<String>):ResourceHandle<ModelData> {
		var key = body + " " + parts.join(" ");
		var merged = outfits.get(key);
		if (merged == null) {
			var pieces = [for (part in parts) new Model3d(resources.loadModelData(file(detail, body, part)))];
			merged = Model3d.fromModels(pieces, pieces[0]);
			for (piece in pieces)
				piece.dispose();
			outfits.set(key, merged);
			outfitCount++;
		}
		return merged.modelHandle;
	}

	// A part's kind, the word that says where it is worn: Arms, Legs or Feet, or null.
	static function kindOf(part:String):Null<String> {
		for (kind in ["Arms", "Legs", "Feet"])
			if (part.split("_").contains(kind))
				return kind;
		return null;
	}

	static function file(detail:String, body:String, part:String):String
		return 'assets/models/horde/$detail/$body/$part.glb';
}

/** A zombie as a milestone's file has it: its place, its body, its skin's color, its parts and the one it changes to. */
typedef ZombieData = {
	feet:Array<Float>,
	body:String,
	tint:String,
	parts:Array<String>,
	swap:String
}
