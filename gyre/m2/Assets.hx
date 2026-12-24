#if macro
/** The suite's assets the milestone loads, copied into its directory as it builds. */
class Assets {
	static final FILES = [
		"models/universal/female/Animations.glb",
		"models/universal/female/Ranger.glb",
		"models/universal/female/Peasant.glb",
		"models/universal/female/Wizard.glb",
		"models/universal/male/Animations.glb",
		"models/universal/male/Peasant.glb",
		"models/universal/male/Wizard.glb",
		"dungeon/floor_tile_large.gltf.glb",
		"dungeon/wall.gltf.glb",
		"dungeon/stairs.gltf.glb",
		"dungeon/stairs_wide.gltf.glb",
		"dungeon/stairs_wood_decorated.gltf.glb"
	];

	/** Copies the files into a directory.

		@param into  The application's directory: web or native. */
	public static function copy(into:String):Void
		SuiteAssets.copy(into, FILES);
}
#end
