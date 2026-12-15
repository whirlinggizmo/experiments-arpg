#if macro
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
#end

/** Copies the suite's assets this milestone loads into the application's directory as it builds, from the suite's assets/ (or the
	path `-D arpg_assets=<path>` names). */
class SuiteAssets {
	#if macro
	/** The files copied, relative to the suite's assets/. */
	static final FILES = [
		"characters/Adventurer/Adventurer_Body.glb",
		"characters/Adventurer/Adventurer_Feet.glb",
		"characters/Adventurer/Adventurer_Head.glb",
		"characters/Adventurer/Adventurer_Legs.glb",
		"characters/Adventurer/Adventurer_Backpack.glb",
		"characters/Animations.glb",
		"characters/Sword.glb",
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
	public static function copy(into:String):Void {
		var defined = haxe.macro.Context.definedValue("arpg_assets");
		var from = defined != null ? defined : "../../assets";
		if (!FileSystem.exists(from))
			haxe.macro.Context.fatalError('the suite\'s assets aren\'t at $from: name them with -D arpg_assets=<path>', haxe.macro.Context.currentPos());
		for (file in FILES) {
			var target = Path.join([into, "assets", file]);
			FileSystem.createDirectory(Path.directory(target));
			if (!FileSystem.exists(target) || FileSystem.stat(target).size != FileSystem.stat(Path.join([from, file])).size)
				File.copy(Path.join([from, file]), target);
		}
	}
	#end
}
