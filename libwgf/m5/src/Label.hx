import wgf.*;

/** A name over a thing in the hall: its text and color, and where it is on the screen in this frame. **/
class Label {
	public final text:String;
	public final color:Int;

	/** Its box in this frame, in the screen's units. **/
	public var x = 0.0;

	public var y = 0.0;
	public var width = 0.0;
	public var height = 0.0;

	/** Whether it is an item's, which a timed run counts. **/
	public var counts = false;

	/** The place in the hall it is over. **/
	public final over = new Vec3();

	/** How far its box's corner is from that place on the screen, which stays until what lies about it changes. **/
	public var asideX = 0.0;

	public var asideY = 0.0;

	/** Its box in the plan the labels are arranged on. **/
	public var planX = 0.0;

	public var planY = 0.0;

	/** Which it was asked for in this frame, from 0, and how far from the camera it is, squared. **/
	public var order = 0;

	public var far = 0.0;

	/** The last frame it was asked for. **/
	public var asked = -1;

	public function new(text:String, color:Int) {
		this.text = text;
		this.color = color;
	}

	/** Measures its box. **/
	public function measure(font:Font, size:Float, into:Vec2) {
		font.measure(text, size, into);
		width = into.x + size;
		height = size * 1.4;
	}
}

/**
	Arranges the labels so that none covers another, once, as something comes to lie on the floor or is taken away. From then on each stays where it is beside
	its thing, and moves with it as the camera does.

	They are arranged on a plan: the floor as the camera sees it at the middle of the screen, where the hero is, without the perspective, so that what is off the screen
	has its place too. The camera only moves and doesn't turn, so the plan stays. Toward the top of the screen things are closer together than on the plan, and
	a label may cover a part of another there: the nearer one is in front.
**/
class Labels {
	/** How high over the floor an item's label is placed (docs/SPEC.md). **/
	public static inline final OVER = 0.35;

	static inline final TEXT = 18.0;
	static inline final GAP = 2.0;
	static inline final PLATE = 0x100c0a;
	// How far apart the columns are that a label looks for room in.
	static inline final COLUMN = 24.0;
	static final at = new Vec3();
	static final along = new Vec3();
	static final view = new Vec4();

	// Those that have a place, the lowest on the plan first.
	final placed:Array<Label> = [];
	// Those that wait for one, and those on the screen in this frame, the farthest first.
	final waiting:Array<Label> = [];
	final seen:Array<Label> = [];

	// What a meter along x, y and z is on the plan.
	final alongX = new Vec2();
	final alongY = new Vec2();
	final alongZ = new Vec2();
	// The text's size, and the screen's shape, that they were arranged at.
	var size = 0.0;
	var shape = 0.0;
	var frame = 0;
	var orders = 0;

	/** How many are on the screen. **/
	public var count(get, never):Int;

	// Whether they are kept apart.
	final apart:Bool;

	/** @param apart  Whether they are kept apart; else each is right over its thing, as in a timed run (docs/SPEC.md). **/
	public function new(apart:Bool)
		this.apart = apart;

	inline function get_count():Int
		return seen.length;

	/** Begins a frame's. **/
	public function begin() {
		frame++;
		orders = 0;
		seen.resize(0);
		waiting.resize(0);
	}

	/** Asks for a label over a place in the hall in this frame. An item's `counts` in a timed run. **/
	public function add(label:Label, x:Float, y:Float, z:Float, counts:Bool) {
		// One not asked for in the frame before hasn't a place.
		if (label.asked != frame - 1 || label.over.x != x || label.over.y != y || label.over.z != z)
			waiting.push(label);
		label.asked = frame;
		label.order = orders++;
		label.counts = counts;
		label.over.set(x, y, z);
	}

	/** Gives each a place that hasn't one, and finds those on the screen. **/
	public function arrange(camera:Camera3d) {
		Presentation.getVisible(view);
		final text = Hud.text(TEXT);
		if (text != size || view.z / view.w != shape) {
			size = text;
			shape = view.z / view.w;
			plan(camera);
			for (label in placed)
				if (label.asked == frame && !waiting.contains(label))
					waiting.push(label);
		}
		var i = placed.length, gone = false;
		while (--i >= 0)
			if (placed[i].asked != frame) {
				placed.splice(i, 1);
				gone = true;
			} else if (waiting.contains(placed[i]))
				placed.splice(i, 1);
		// Where one is gone, those that were put aside may come closer.
		if (gone)
			for (label in placed.copy())
				if (label.asideX != -label.width / 2 || label.asideY != -label.height) {
					placed.remove(label);
					settle(label);
				}
		for (label in waiting) {
			label.measure(Font.getDefault(), size, Hud.measured);
			if (apart)
				settle(label);
			else {
				label.asideX = -label.width / 2;
				label.asideY = -label.height;
				placed.push(label);
			}
		}
		(camera : Actor).getPosition(along);
		for (label in placed) {
			camera.worldToScreen(label.over.x, label.over.y, label.over.z, at);
			if (at.z < 0 || at.z > 1)
				continue;
			label.x = at.x + label.asideX;
			label.y = at.y + label.asideY;
			if (label.x < view.x + view.z && label.x + label.width > view.x && label.y < view.y + view.w && label.y + label.height > view.y) {
				seen.push(label);
				final dx = label.over.x - along.x, dy = label.over.y - along.y, dz = label.over.z - along.z;
				label.far = dx * dx + dy * dy + dz * dz;
			}
		}
		seen.sort((a, b) -> a.far != b.far ? (a.far > b.far ? -1 : 1) : a.order - b.order);
	}

	// Measures the plan, from the floor at the middle of the screen.
	function plan(camera:Camera3d) {
		final x = view.x + view.z / 2, y = view.y + view.w / 2;
		camera.screenToOrigin(x, y, at);
		camera.screenToDirection(x, y, along);
		final far = (OVER - at.y) / along.y, midX = at.x + along.x * far, midZ = at.z + along.z * far;
		for (i => to in [alongX, alongY, alongZ]) {
			final dx = i == 0 ? 0.5 : 0, dy = i == 1 ? 0.5 : 0, dz = i == 2 ? 0.5 : 0;
			camera.worldToScreen(midX + dx, OVER + dy, midZ + dz, at);
			camera.worldToScreen(midX - dx, OVER - dy, midZ - dz, along);
			to.set(at.x - along.x, at.y - along.y);
		}
	}

	// Gives a label the room nearest to over its thing, on the plan.
	function settle(label:Label) {
		final over = label.over, x = over.x * alongX.x + over.y * alongY.x + over.z * alongZ.x, y = over.x * alongX.y + over.y * alongY.y + over.z * alongZ.y;
		var best = Math.POSITIVE_INFINITY, column = 0;
		// A column on each side in turn, until one is farther than the room already found.
		while (Std.int((column + 1) / 2) * COLUMN < best) {
			final dx = Std.int((column + 1) / 2) * COLUMN * (column % 2 == 0 ? 1 : -1);
			label.planX = x - label.width / 2 + dx;
			for (up in [true, false]) {
				label.planY = y - label.height;
				var i = up ? 0 : placed.length - 1;
				// Past one after another, from the lowest up or from the highest down, so once over them is enough.
				while (i >= 0 && i < placed.length) {
					final other = placed[i];
					if (label.planX < other.planX + other.width + GAP && other.planX < label.planX + label.width + GAP
						&& label.planY < other.planY + other.height + GAP && other.planY < label.planY + label.height + GAP)
						label.planY = up ? other.planY - label.height - GAP : other.planY + other.height + GAP;
					i += up ? 1 : -1;
				}
				final dy = label.planY - (y - label.height), far = Math.sqrt(dx * dx + dy * dy);
				if (far < best) {
					best = far;
					label.asideX = dx - label.width / 2;
					label.asideY = dy - label.height;
				}
			}
			column++;
		}
		label.planX = x + label.asideX;
		label.planY = y + label.asideY;
		var i = placed.length;
		while (i > 0 && placed[i - 1].planY < label.planY)
			i--;
		placed.insert(i, label);
	}

	/** Returns the nearest label a place on the screen is on, or null. **/
	public function find(x:Float, y:Float):Null<Label> {
		var i = seen.length;
		while (--i >= 0) {
			final label = seen[i];
			if (x >= label.x && x < label.x + label.width && y >= label.y && y < label.y + label.height)
				return label;
		}
		return null;
	}

	/** Draws them, the farthest first and the one pointed at last, which is the brighter. **/
	public function draw(pointed:Null<Label>) {
		for (label in seen)
			if (label != pointed)
				show(label, Hud.color(PLATE, 190));
		if (pointed != null && seen.contains(pointed))
			show(pointed, Color.make(74, 62, 52, 235));
	}

	function show(label:Label, plate:Int) {
		Draw.rectangle(label.x, label.y, label.width, label.height, plate);
		Draw.textAligned(Font.getDefault(), label.text, label.x + label.width / 2, label.y + label.height / 2, size, label.color, TextHalign.CENTER,
			TextValign.MIDDLE);
	}

	/** Returns how many items' labels are whole on the screen, for a timed run. **/
	public function countWhole():Int {
		var whole = 0;
		for (label in seen)
			if (label.counts && label.x >= view.x && label.y >= view.y && label.x + label.width <= view.x + view.z && label.y + label.height <= view.y + view.w)
				whole++;
		return whole;
	}

	/** Returns how many pairs of labels cover each other, for a test. **/
	public function countOverlaps():Int {
		var pairs = 0;
		for (i => a in seen)
			for (j in i + 1...seen.length) {
				final b = seen[j];
				if (a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height)
					pairs++;
			}
		return pairs;
	}
}
