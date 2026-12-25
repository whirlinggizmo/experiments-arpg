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
	/**
		Copies the files `list` names (a text file, one path a line, relative to the suite's assets/) into `into`'s assets/, each only
		when it is new, changed in size, or newer than its copy (an edit may keep the size). With `own`, the files are the milestone's own, relative to
		that folder.
	**/
	public static function copy(into:String, list:String, ?own:String):Void {
		final defined = haxe.macro.Context.definedValue("arpg_assets");
		final from = own != null ? own : defined != null ? defined : "../../assets";
		if (!FileSystem.exists(from))
			haxe.macro.Context.fatalError('the suite\'s assets aren\'t at $from: name them with -D arpg_assets=<path>',
				haxe.macro.Context.currentPos());
		for (file in [for (line in File.getContent(list).split("\n")) if (StringTools.trim(line) != "") StringTools.trim(line)]) {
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
