import wgf.*;

/** A name over a thing in the hall: its text and color, and where it is on the screen in this frame. **/
class Label {
	public final text:String;
	public final color:Int;

	/** Its box, in the screen's units, and whether it is on the screen. **/
	public var x = 0.0;

	public var y = 0.0;
	public var width = 0.0;
	public var height = 0.0;
	public var shown = false;

	// The size its width was measured at.
	var measured = 0.0;

	public function new(text:String, color:Int) {
		this.text = text;
		this.color = color;
	}

	/** Measures its box, where the size has changed. **/
	public function measure(font:Font, size:Float, into:Vec2) {
		if (measured == size)
			return;
		measured = size;
		font.measure(text, size, into);
		width = into.x + size;
		height = size * 1.4;
	}
}

/**
	Lays the labels out so that none covers another. Each is over its thing, or above the labels that have that place already. The ones that came
	first choose first, so a label moves as little as it can while the camera does.
**/
class Labels {
	static inline final GAP = 2.0;
	static inline final PLATE = 0x100c0a;
	static final at = new Vec3();
	static final view = new Vec4();

	// Those placed in this frame, the lowest on the screen first.
	final placed:Array<Label> = [];

	/** How many are on the screen. **/
	public var count(get, never):Int;

	public function new() {}

	inline function get_count():Int
		return placed.length;

	/** Begins a frame's. **/
	public function begin() {
		placed.resize(0);
		Presentation.getVisible(view);
	}

	/** Places a label over a place in the hall, all of it on the screen. **/
	public function add(label:Label, camera:Camera3d, x:Float, y:Float, z:Float) {
		label.measure(Font.getDefault(), Hud.text(15), Hud.measured);
		camera.worldToScreen(x, y, z, at);
		label.shown = at.z >= 0 && at.z <= 1 && at.x > view.x && at.x < view.x + view.z && at.y > view.y && at.y < view.y + view.w;
		if (!label.shown)
			return;
		label.x = Math.max(view.x, Math.min(view.x + view.z - label.width, at.x - label.width / 2));
		var top = at.y - label.height;
		// It only goes up, past one after another from the lowest, so once over them is enough.
		for (other in placed)
			if (label.x < other.x + other.width + GAP && other.x < label.x + label.width + GAP && top < other.y + other.height + GAP
				&& other.y < top + label.height + GAP)
				top = other.y - label.height - GAP;
		label.y = top;
		var i = placed.length;
		while (i > 0 && placed[i - 1].y < top)
			i--;
		placed.insert(i, label);
	}

	/** Returns the label a place on the screen is on, or null. **/
	public function find(x:Float, y:Float):Null<Label> {
		for (label in placed)
			if (x >= label.x && x < label.x + label.width && y >= label.y && y < label.y + label.height)
				return label;
		return null;
	}

	/** Draws them, the one pointed at the brighter. The plates come first, then the texts, so that each kind is drawn at once. **/
	public function draw(pointed:Null<Label>) {
		for (label in placed)
			Draw.rectangle(label.x, label.y, label.width, label.height, label == pointed ? Color.make(74, 62, 52, 235) : Hud.color(PLATE, 190));
		final size = Hud.text(15);
		for (label in placed)
			Draw.textAligned(Font.getDefault(), label.text, label.x + label.width / 2, label.y + label.height / 2, size, label.color, TextHalign.CENTER,
				TextValign.MIDDLE);
	}

	/** Returns how many pairs of labels cover each other, for a test. **/
	public function countOverlaps():Int {
		var pairs = 0;
		for (i => a in placed)
			for (j in i + 1...placed.length) {
				final b = placed[j];
				if (a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height)
					pairs++;
			}
		return pairs;
	}
}
