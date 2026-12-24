/** Gyre's commit, read as the application builds: the commit of the checkout its library is read from. */
class Commit {
	/** Returns the commit's short hash, or "unknown" when Gyre isn't read from a git checkout. */
	public static macro function get():haxe.macro.Expr {
		var hash = try {
			var source = haxe.io.Path.directory(sys.FileSystem.fullPath(haxe.macro.Context.resolvePath("helix/gyre/Application.hx")));
			var process = new sys.io.Process("git", ["-C", source, "rev-parse", "--short=8", "HEAD"]);
			var read = StringTools.trim(process.stdout.readAll().toString());
			process.close();
			read != "" ? read : "unknown";
		} catch (e:Dynamic)
			"unknown";
		return macro $v{hash};
	}
}
