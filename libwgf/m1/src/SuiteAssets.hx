#if macro
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
#end

/**
	Copies the suite's assets this milestone loads into the application's folder as it builds, from the suite's assets/ (or the
	path `-D arpg_assets=<path>` names), as Gyre's milestones do.
**/
class SuiteAssets {
	#if macro
	/** The files copied, relative to the suite's assets/. **/
	static final FILES = [
		"models/female/Adventurer/Adventurer_Body.glb",
		"models/female/Adventurer/Adventurer_Feet.glb",
		"models/female/Adventurer/Adventurer_Head.glb",
		"models/female/Adventurer/Adventurer_Legs.glb",
		"models/female/Adventurer/Adventurer_Backpack.glb",
		"models/female/Animations.glb",
		"models/female/Sword.glb",
		"models/male/Adventurer/Adventurer_Body.glb",
		"models/male/Adventurer/Adventurer_Feet.glb",
		"models/male/Adventurer/Adventurer_Head.glb",
		"models/male/Adventurer/Adventurer_Legs.glb",
		"models/male/Adventurer/Adventurer_Backpack.glb",
		"models/male/Animations.glb",
		"models/male/Sword.glb",
		"dungeon/floor_tile_large.gltf.glb",
		"dungeon/wall.gltf.glb",
		"dungeon/stairs.gltf.glb",
		"dungeon/stairs_narrow.gltf.glb",
		"dungeon/stairs_walled.gltf.glb",
		"dungeon/stairs_wide.gltf.glb",
		"dungeon/stairs_wood.gltf.glb",
		"dungeon/stairs_wood_decorated.gltf.glb"
	];

	/** Copies the files into `into`'s assets/, each only when it is new, changed in size, or newer than its copy (an edit may keep the size). **/
	public static function copy(into:String):Void {
		final defined = haxe.macro.Context.definedValue("arpg_assets");
		final from = defined != null ? defined : "../../assets";
		if (!FileSystem.exists(from))
			haxe.macro.Context.fatalError('the suite\'s assets aren\'t at $from: name them with -D arpg_assets=<path>',
				haxe.macro.Context.currentPos());
		for (file in FILES) {
			final target = Path.join([into, "assets", file]);
			FileSystem.createDirectory(Path.directory(target));
			final source = FileSystem.stat(Path.join([from, file]));
			if (!FileSystem.exists(target) || FileSystem.stat(target).size != source.size
				|| FileSystem.stat(target).mtime.getTime() < source.mtime.getTime())
				File.copy(Path.join([from, file]), target);
		}
	}
	#end
}
