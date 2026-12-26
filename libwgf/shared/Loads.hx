import wgf.*;

/**
	What an application waits for before it starts: each resource created or named here, by its status, however long it takes. libwgf counts the loads
	in flight for an autopilot alone (`core.loading`).
**/
class Loads {
	static final all:Map<Int, {name:String, resource:Handle}> = [];
	static var most = 0.0;

	/** Creates the texture in a file, and waits for it. **/
	public static function texture(path:String):Texture {
		final texture = Texture.create(path);
		add(path, texture);
		return texture;
	}

	/** Creates the mesh in a file, and waits for it. **/
	public static function mesh(path:String):Mesh {
		final mesh = Mesh.create(path);
		add(path, mesh);
		return mesh;
	}

	/** Creates the shader in a file, and waits for it. **/
	public static function shader(path:String):Shader {
		final shader = Shader.create(path);
		add(path, shader);
		return shader;
	}

	/** Waits for a resource that something keeps, called `name` if it fails. **/
	public static function add(name:String, resource:Handle)
		all[(resource : Int)] = {name: name, resource: resource};

	/** Returns how much has loaded, 0 to 1. It doesn't go back when more is added. **/
	public static function getProgress():Float {
		var count = 0, settled = 0;
		for (one in all) {
			count++;
			if (Resource.getStatus(one.resource) != ResourceStatus.PENDING)
				settled++;
		}
		return most = Math.max(most, count == 0 ? 1 : settled / count);
	}

	/** Returns whether nothing is pending, whether it loaded or failed. **/
	public static function isSettled():Bool {
		for (one in all)
			if (Resource.getStatus(one.resource) == ResourceStatus.PENDING)
				return false;
		return true;
	}

	/** Returns the names of what failed; the log says why. **/
	public static function getFailed():Array<String>
		return [for (one in all) if (Resource.getStatus(one.resource) == ResourceStatus.FAILED) one.name];
}
