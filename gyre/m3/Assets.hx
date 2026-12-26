#if macro
/** The suite's assets the milestone loads, copied into its directory as it builds. */
class Assets {
	static final FILES = [
		"models/universal/female/Animations.glb",
		"models/universal/female/Ranger.glb",
		"models/universal/male/Animations.glb",
		"models/horde/BaseColor.png",
		"models/horde/Normal.jpg",
		"models/horde/ORM.jpg",
		"dungeon/floor_tile_large.gltf.glb",
		"dungeon/wall.gltf.glb",
		"dungeon/stairs.gltf.glb",
		"dungeon/stairs_wide.gltf.glb",
		"dungeon/stairs_wood_decorated.gltf.glb"
	];

	/** Copies the files, and each part the monsters of assets/m3.json wear or swap, into a directory.

		@param into  The application's directory: web or native. */
	public static function copy(into:String):Void {
		var files = FILES.copy();
		var monsters:Array<{body:String, parts:Array<String>, swap:String}> = haxe.Json.parse(sys.io.File.getContent("../../assets/m3.json")).monsters;
		for (one in monsters)
			for (part in one.parts.concat([one.swap]))
				for (detail in ["low", "high"]) {
					var file = 'models/horde/$detail/${one.body}/$part.glb';
					if (!files.contains(file))
						files.push(file);
				}
		SuiteAssets.copy(into, files);
		sys.io.File.copy("../shared/atlas.gltf", '$into/assets/models/horde/atlas.gltf');
	}
}
#end
