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

	/** Whether it is an item's, which a timed run counts, and where its thing is on the screen. **/
	public var counts = false;

	public var overX = 0.0;
	public var overY = 0.0;

	/** How far from that its box was put in the frame `putIn`. **/
	public var asideX = 0.0;

	public var asideY = 0.0;
	public var putIn = -1;

	/** The place on the floor's plane its middle was over, and in which frame. **/
	public var wasX = 0.0;

	public var wasZ = 0.0;
	public var wasIn = -1;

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

	/** Sets its box. **/
	public function place(x:Float, y:Float, width:Float, height:Float) {
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
	}
}

/**
	Lays the labels out so that none covers another or what is always on the screen, each whole on the screen. Each is over its thing, or above the
	labels that have that place already; where that is past the top of the screen it goes under them, and where that column is full, to the nearest one
	with room. A label stays where it was beside its thing while there is room, and the ones that came first choose first, so that few change places
	while the camera moves.
**/
class Labels {
	static inline final GAP = 2.0;
	static inline final PLATE = 0x100c0a;
	// How far apart the columns are that a label looks for room in.
	static inline final COLUMN = 24.0;
	// How high over the floor an item's label is placed, and the plane a jump is told on (docs/SPEC.md); and how far a jump is.
	public static inline final OVER = 0.35;
	static inline final JUMP = 8.0;
	static final at = new Vec3();
	static final along = new Vec3();
	static final view = new Vec4();

	// What has its place in this frame, the lowest on the screen first: the labels, and the boxes they keep off.
	final placed:Array<Label> = [];
	// The labels among them.
	final whole:Array<Label> = [];
	final boxes = [for (_ in 0...Hud.BOXES) new Label("", 0)];

	/** How many are on the screen, each of them whole. **/
	public var count(get, never):Int;

	/** How many there wasn't room for, though their thing is on the screen. **/
	public var left(default, null) = 0;

	// The frames begun, and those measured, so far.
	var begun = 0;
	var frame = 0;

	public function new() {}

	inline function get_count():Int
		return whole.length;

	/** Begins a frame's. **/
	public function begin() {
		begun++;
		placed.resize(0);
		whole.resize(0);
		left = 0;
		Presentation.getVisible(view);
		Hud.cover(boxes);
		for (box in boxes)
			insert(box);
	}

	/** Places a label over a place in the hall, if that is on the screen. An item's `counts` in a timed run. **/
	public function add(label:Label, camera:Camera3d, x:Float, y:Float, z:Float, counts:Bool) {
		label.counts = counts;
		label.measure(Font.getDefault(), Hud.text(15), Hud.measured);
		camera.worldToScreen(x, y, z, at);
		label.shown = at.z >= 0 && at.z <= 1 && at.x > view.x && at.x < view.x + view.z && at.y > view.y && at.y < view.y + view.w;
		if (!label.shown)
			return;
		label.overX = at.x;
		label.overY = at.y;
		final most = view.x + view.z - label.width, own = Math.max(view.x, Math.min(most, at.x - label.width / 2));
		final top = Math.max(view.y, at.y - label.height);
		label.shown = label.putIn == begun - 1 && stay(label) || fit(label, own, top);
		var aside = COLUMN;
		while (!label.shown && aside < view.z) {
			label.shown = own - aside >= view.x && fit(label, own - aside, top) || own + aside <= most && fit(label, own + aside, top);
			aside += COLUMN;
		}
		if (label.shown) {
			insert(label);
			whole.push(label);
			label.asideX = label.x - at.x;
			label.asideY = label.y - at.y;
			label.putIn = begun;
		} else
			left++;
	}

	// Puts a label where it was in the frame before, beside its thing; returns whether there is still room.
	function stay(label:Label):Bool {
		label.x = Math.max(view.x, Math.min(view.x + view.z - label.width, at.x + label.asideX));
		label.y = Math.max(view.y, Math.min(view.y + view.w - label.height, at.y + label.asideY));
		for (other in placed)
			if (meets(label, other))
				return false;
		return true;
	}

	// Puts a label at the nearest room above a place, or else under it; returns whether there is any on the screen.
	function fit(label:Label, x:Float, from:Float):Bool {
		label.x = x;
		// It only goes up, past one after another from the lowest, so once over them is enough.
		label.y = from;
		for (other in placed)
			if (meets(label, other))
				label.y = other.y - label.height - GAP;
		if (label.y >= view.y)
			return true;
		// And only down, from the highest.
		label.y = from;
		var i = placed.length;
		while (--i >= 0)
			if (meets(label, placed[i]))
				label.y = placed[i].y + placed[i].height + GAP;
		return label.y + label.height <= view.y + view.w;
	}

	static inline function meets(a:Label, b:Label):Bool
		return a.x < b.x + b.width + GAP && b.x < a.x + a.width + GAP && a.y < b.y + b.height + GAP && b.y < a.y + a.height + GAP;

	function insert(label:Label) {
		var i = placed.length;
		while (i > 0 && placed[i - 1].y < label.y)
			i--;
		placed.insert(i, label);
	}

	/** Returns the label a place on the screen is on, or null. **/
	public function find(x:Float, y:Float):Null<Label> {
		for (label in whole)
			if (x >= label.x && x < label.x + label.width && y >= label.y && y < label.y + label.height)
				return label;
		return null;
	}

	/** Draws them, the one pointed at the brighter. The plates come first, then the texts, so that each kind is drawn at once. **/
	public function draw(pointed:Null<Label>) {
		for (label in whole)
			Draw.rectangle(label.x, label.y, label.width, label.height, label == pointed ? Color.make(74, 62, 52, 235) : Hud.color(PLATE, 190));
		final size = Hud.text(15);
		for (label in whole)
			Draw.textAligned(Font.getDefault(), label.text, label.x + label.width / 2, label.y + label.height / 2, size, label.color, TextHalign.CENTER,
				TextValign.MIDDLE);
	}

	/** Notes a timed run's figures of the items' labels (docs/SPEC.md): how many, how far from their items, and how many jumped since the frame before. **/
	public function measure(measurement:Measurement, camera:Camera3d) {
		var count = 0, away = 0.0, jumps = 0;
		frame++;
		for (label in whole) {
			if (!label.counts)
				continue;
			final x = label.x + label.width / 2, y = label.y + label.height / 2;
			count++;
			away += Math.sqrt((x - label.overX) * (x - label.overX) + (y - label.overY) * (y - label.overY));
			if (label.wasIn == frame - 1) {
				camera.worldToScreen(label.wasX, OVER, label.wasZ, at);
				if (Math.abs(at.x - x) + Math.abs(at.y - y) > JUMP)
					jumps++;
			}
			camera.screenToOrigin(x, y, at);
			camera.screenToDirection(x, y, along);
			final far = (OVER - at.y) / along.y;
			label.wasX = at.x + along.x * far;
			label.wasZ = at.z + along.z * far;
			label.wasIn = frame;
		}
		measurement.counted("labels", count);
		measurement.lowest("labels_least", count);
		measurement.peaked("labels_left", left);
		measurement.counted("label_away", count > 0 ? away / count : 0);
		measurement.counted("label_jumps", jumps);
	}

	/** Returns how many labels aren't whole on the screen, for a test. **/
	public function countCut():Int {
		var cut = 0;
		for (label in whole)
			// A label at an edge may be past it by a rounding.
			if (Math.min(label.x - view.x, label.y - view.y) < -0.01 || label.x + label.width > view.x + view.z + 0.01
				|| label.y + label.height > view.y + view.w + 0.01)
				cut++;
		return cut;
	}

	/** Returns how many pairs of labels cover each other, or a label and what is always on the screen, for a test. **/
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
