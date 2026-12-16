/** libwgf's commit, read as the application builds: the first line of the staged tree's COMMIT file (`$WGF_HOME/COMMIT`). */
class Commit {
	/** Returns the commit's first 8 characters, with "-modified" when the tree was staged from uncommitted changes, or "unknown"
		when WGF_HOME doesn't have a COMMIT file. */
	public static macro function get():haxe.macro.Expr {
		final home = Sys.getEnv("WGF_HOME");
		var text = "unknown";
		if (home != null && sys.FileSystem.exists('$home/COMMIT')) {
			final line = StringTools.trim(sys.io.File.getContent('$home/COMMIT').split("\n")[0]);
			final modified = StringTools.endsWith(line, "-modified");
			if (line != "")
				text = line.substr(0, 8) + (modified ? "-modified" : "");
		}
		return macro $v{text};
	}
}
