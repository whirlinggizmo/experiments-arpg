#if macro
import haxe.Json;
import sys.io.File;

/** The assets of the hall and its fight, copied into a milestone's directory as it builds. */
class KeepAssets {
	static final FILES = [
		"JetBrainsMono.ttf",
		"JetBrainsMono-OFL.txt",
		"graphics.json",
		"keep/Glow.png",
		"keep/Marker_Ring.png",
		"keep/Smoke.png",
		"keep/Spray.png",
		"models/universal/female/Animations.glb",
		"models/universal/female/Ranger.glb",
		"models/universal/male/Animations.glb",
		"models/horde/BaseColor.png",
		"models/horde/Normal.jpg",
		"models/horde/ORM.jpg"
	];

	/** Copies the files, each piece of the hall with its buffers and textures, and each part the zombies of assets/m4.json wear or swap.

		@param into  The application's directory: web or native.
		@param more  Optional. The milestone's own files, relative to the suite's assets/, a glTF file's buffers and images with it. */
	public static function copy(into:String, ?more:Array<String>):Void {
		var files = FILES.copy();
		var add = (file:String) -> if (!files.contains(file)) files.push(file);
		var keep:{
			floor:{piece:String},
			walls:Array<{piece:String}>,
			props:Array<{piece:String}>,
			decals:{hit:{pictures:Array<String>}, death:{pictures:Array<String>}, scorches:Array<{picture:String}>, bodies:{picture:String}},
			monsters:Array<{body:String, parts:Array<String>, swap:String}>
		} = Json.parse(File.getContent("../../assets/m4.json"));
		for (piece in [keep.floor.piece].concat([for (placed in keep.walls.concat(keep.props)) placed.piece])) {
			var file = 'keep/$piece.gltf';
			if (files.contains(file))
				continue;
			add(file);
			var gltf:{buffers:Array<{uri:String}>, images:Array<{uri:String}>} = Json.parse(File.getContent('../../assets/$file'));
			for (part in gltf.buffers.concat(gltf.images))
				add('keep/${part.uri}');
		}
		for (picture in keep.decals.hit.pictures.concat(keep.decals.death.pictures).concat([for (one in keep.decals.scorches) one.picture])
			.concat([keep.decals.bodies.picture]))
			add('keep/$picture.png');
		for (one in keep.monsters)
			for (part in one.parts.concat([one.swap]))
				for (detail in ["low", "high"])
					add('models/horde/$detail/${one.body}/$part.glb');
		if (more != null)
			for (file in more) {
				if (files.contains(file))
					continue;
				add(file);
				if (!StringTools.endsWith(file, ".gltf"))
					continue;
				var gltf:{?buffers:Array<{uri:String}>, ?images:Array<{uri:String}>} = Json.parse(File.getContent('../../assets/$file'));
				for (part in (gltf.buffers ?? []).concat(gltf.images ?? []))
					add(haxe.io.Path.normalize(haxe.io.Path.join([haxe.io.Path.directory(file), part.uri])));
			}
		SuiteAssets.copy(into, files);
		File.copy("../shared/atlas.gltf", '$into/assets/models/horde/atlas.gltf');
	}
}
#end
