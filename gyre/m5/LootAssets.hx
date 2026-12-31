#if macro
import haxe.Json;
import sys.io.File;

/** The milestone's assets, copied into its directory as it builds: the hall's, and every model of assets/items.json. */
class LootAssets {
	/** Copies the files.

		@param into  The application's directory: web or native. */
	public static function copy(into:String):Void {
		var table:{models:haxe.DynamicAccess<{file:String, ?alone:String, ?low:String}>, hero:{clips:String}} = Json.parse(File.getContent("../../assets/items.json"));
		var files = [table.hero.clips];
		for (model in table.models)
			for (file in [model.file, model.alone, model.low])
				if (file != null && !files.contains(file))
					files.push(file);
		KeepAssets.copy(into, files);
	}
}
#end
