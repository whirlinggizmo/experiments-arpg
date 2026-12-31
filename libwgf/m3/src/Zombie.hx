import wgf.*;

/** M2's monster in the parts assets/m3.json gives it, one of which it changes for its swap and back. **/
class Zombie extends Monster {
	static inline final MOVES = 0.4;

	/** How many times it has changed a part. **/
	public var swaps(default, null) = 0;

	final wardrobe:Wardrobe;
	final wears:String;

	/** Its skin's shade. **/
	public final skin:Int;

	final drawn:Model->Void;
	final names:Array<String>;
	// The part's place among its parts, and the one it changes for next.
	final slot:Int;
	var other:String;
	// The next look, until its mesh is merged.
	var next:Null<Model> = null;

	/** `drawn` is given each model it wears, a file's root, to set how it is drawn. **/
	public function new(layer:Layer3d, wardrobe:Wardrobe, clips:Mesh, pack:Array<Monster>, index:Int, drawn:Model->Void) {
		final one = Horde.shared.monsters[index], mesh = wardrobe.merge(one.body, one.parts);
		super(layer, mesh, clips, one.body, pack, index, one.feet);
		Resource.release(mesh);
		this.wardrobe = wardrobe;
		this.drawn = drawn;
		wears = one.body;
		skin = Data.color(one.tint);
		names = one.parts.copy();
		other = one.swap;
		final kind = other.split("_")[1];
		slot = Lambda.findIndex(names, name -> name.split("_")[1] == kind);
		dress(body);
	}

	override function start() {
		wardrobe.paint(body.getMesh());
		super.start();
	}

	/** Returns whether it lives and isn't attacking, and really goes faster than 0.4 m/s. **/
	public function isMoving():Bool
		return isAlive() && doing != ATTACKING && goesX * goesX + goesZ * goesZ > MOVES * MOVES;

	/** Begins to change its part for its swap, or back; `redress` ends it. **/
	public function swap() {
		if (next != null)
			return;
		final off = names[slot];
		names[slot] = other;
		other = off;
		put();
		swaps++;
	}

	/** Begins to change its parts for the same at the wardrobe's detail; `redress` ends it. **/
	public function refit() {
		// A part it is changing already stays changed.
		if (next != null)
			next.destroy(ActorDestroy.DESTROY_CHILDREN);
		put();
	}

	/** Returns whether its next look waits for its mesh. **/
	public function isChanging():Bool
		return next != null;

	function put() {
		final mesh = wardrobe.merge(wears, names);
		next = Model.create(mesh);
		Resource.release(mesh);
		next.setAnimations(clips);
	}

	/** Shows the new look once it is merged, going on in the clip as the old one was. **/
	public function redress() {
		if (next == null || Resource.getStatus(next.getMesh()) != ResourceStatus.READY)
			return;
		wardrobe.paint(next.getMesh());
		dress(next);
		replace(next);
		next = null;
	}

	function dress(model:Model) {
		model.setMaskTint(skin);
		// Every zombie of a body casts its one shadow mesh, whatever it wears: a part changed for another doesn't change its shape enough to show.
		model.setShadowMesh(wardrobe.shadow(wears));
		drawn(model);
	}
}
