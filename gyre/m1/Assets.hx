#if macro
/** The suite's assets the milestone loads, copied into its directory as it builds. */
class Assets {
	static final FILES = [
		"models/female/Adventurer/Adventurer_Body.glb",
		"models/female/Adventurer/Adventurer_Feet.glb",
		"models/female/Adventurer/Adventurer_Head.glb",
		"models/female/Adventurer/Adventurer_Legs.glb",
		"models/female/Adventurer/Adventurer_Backpack.glb",
		"models/female/Animations.glb",
		"models/female/Sword.glb",
		"dungeon/floor_tile_large.gltf.glb",
		"dungeon/wall.gltf.glb",
		"dungeon/stairs.gltf.glb",
		"dungeon/stairs_narrow.gltf.glb",
		"dungeon/stairs_walled.gltf.glb",
		"dungeon/stairs_wide.gltf.glb",
		"dungeon/stairs_wood.gltf.glb",
		"dungeon/stairs_wood_decorated.gltf.glb"
	];

	/** Copies the files into a directory.

		@param into  The application's directory: web or native. */
	public static function copy(into:String):Void
		SuiteAssets.copy(into, FILES);
}
#end
