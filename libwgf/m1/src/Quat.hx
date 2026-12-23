import wgf.Vec3;

/**
	The few of wgf_quat.h's rotations the warp requires: x, y, z, w. wgf_quat.h's calls are inline in its header, not exported, so the
	binding doesn't reach them.
**/
class Quat {
	public final x:Float;
	public final y:Float;
	public final z:Float;
	public final w:Float;

	public function new(x:Float, y:Float, z:Float, w:Float) {
		this.x = x;
		this.y = y;
		this.z = z;
		this.w = w;
	}

	// Returns the rotation of `radians` about an axis, as wgf_quat_from_axis_angle.
	public static function fromAxisAngle(ax:Float, ay:Float, az:Float, radians:Float):Quat {
		final length = Math.sqrt(ax * ax + ay * ay + az * az);
		if (length == 0)
			return new Quat(0, 0, 0, 1);
		final s = Math.sin(radians / 2) / length;
		return new Quat(ax * s, ay * s, az * s, Math.cos(radians / 2));
	}

	// Returns the rotation of three angles about x, then y, then z, as wgf_quat_from_euler.
	public static function fromEuler(e:Vec3):Quat {
		final cx = Math.cos(e.x / 2), sx = Math.sin(e.x / 2), cy = Math.cos(e.y / 2), sy = Math.sin(e.y / 2);
		final cz = Math.cos(e.z / 2), sz = Math.sin(e.z / 2);
		return new Quat(sx * cy * cz - cx * sy * sz, cx * sy * cz + sx * cy * sz, cx * cy * sz - sx * sy * cz, cx * cy * cz + sx * sy * sz);
	}

	// Returns b, then a.
	public static function mul(a:Quat, b:Quat):Quat {
		return new Quat(a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y, a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
			a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w, a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z);
	}

	// Returns the three angles fromEuler accepts, as wgf_quat_to_euler.
	public function toEuler():Array<Float> {
		final sinY = 2 * (w * y - z * x);
		if (sinY >= 0.99999 || sinY <= -0.99999)
			return [0, sinY > 0 ? Math.PI / 2 : -Math.PI / 2, -2 * Math.atan2(x, w) * (sinY > 0 ? -1 : 1)];
		return [
			Math.atan2(2 * (w * x + y * z), 1 - 2 * (x * x + y * y)),
			Math.asin(sinY),
			Math.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))
		];
	}
}
