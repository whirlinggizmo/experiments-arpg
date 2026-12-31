import helix.gyre.Camera3d;
import helix.gyre.UiLabel;
import helix.gyre.UiNode;
import helix.gyre.UiPanel;
import helix.math.Vector3;
import helix.services.window.Window;

/** The names over what lies on the floor (docs/SPEC.md, M5, Labels). They are arranged once, as one is added or taken away, and then each
	stays where it is beside its place as the hero walks.

	They are arranged on a plan: the floor as the camera sees it at the middle of the screen, without the perspective. The camera moves and
	never turns, so a place on the plan stays, and what is off the screen has one too. */
class Labels {
	/** How high over the floor an item's place is, in meters. */
	public static inline final OVER = .35;

	static inline final SIZE = 18.;
	static inline final PLATE = 0xbe100c0a;
	static inline final POINTED = 0xeb4a3e34;
	// The least room between two, and between the columns tried for one, in design pixels.
	static inline final GAP = 2.;
	static inline final COLUMN = 24.;

	/** Gets or sets the label the mouse is over, drawn last and brighter, or null. */
	public var pointed:Null<Label> = null;

	/** Gets how many counted labels were whole on the screen at the last `place`. */
	public var wholeCount(default, null) = 0;

	/** Gets or sets a value indicating whether they are drawn. */
	public var visible(get, set):Bool;

	// Every label's plate is under one node, whose z index keeps them under the rest of the UI.
	final under:UiNode;
	final all:Array<Label> = [];
	final shown:Array<Label> = [];
	final arranged:Bool;
	final at = new Vector3();
	final eye = new Vector3();
	// A meter's length along x and along z on the plan, across and down, and the text's size and the screen's shape they were read at.
	var alongXx = 0.;
	var alongXy = 0.;
	var alongZx = 0.;
	var alongZy = 0.;
	var size = 0.;
	var shape = 0.;
	var stale = false;

	/** Creates them.

		@param ui  The scene's UI.
		@param arranged  Whether they are kept apart. Each is right over its place otherwise, as in a timed run. */
	public function new(ui:UiNode, arranged:Bool) {
		this.arranged = arranged;
		under = ui.add(new UiNode());
		under.zIndex = -1000000;
	}

	function get_visible():Bool
		return under.visible;

	function set_visible(value:Bool):Bool
		return under.visible = value;

	/** Adds a label.

		@param text  Its text.
		@param color  The text's color, `0xAARRGGBB`.
		@param x  Its place in the hall.
		@param y  The place's height.
		@param z  The place's z.
		@param counted  Whether `wholeCount` counts it.
		@return  The label. */
	public function add(text:String, color:Int, x:Float, y:Float, z:Float, counted:Bool):Label {
		var label = new Label(under, text, color, x, y, z, counted);
		all.push(label);
		label.isNew = true;
		stale = true;
		return label;
	}

	/** Takes a label away.

		@param label  The label. */
	public function remove(label:Label):Void {
		all.remove(label);
		shown.remove(label);
		if (pointed == label)
			pointed = null;
		label.plate.dispose();
		// Those put aside may come nearer.
		for (one in all)
			if (one.aside)
				one.isNew = true;
		stale = true;
	}

	/** Places them for a frame.

		@param camera  The hall's camera.
		@param window  The application's window. */
	public function place(camera:Camera3d, window:Window):Void {
		wholeCount = 0;
		if (all.length == 0)
			return;
		arrange(camera, window);
		var left = window.visibleX, top = window.visibleY, right = left + window.visibleWidth, bottom = top + window.visibleHeight;
		camera.computeDrawnPosition(eye);
		shown.resize(0);
		for (label in all) {
			camera.project(label.x, label.y, label.z, at);
			label.left = at.x + label.asideX;
			label.top = at.y + label.asideY;
			var seen = at.z >= 0 && at.z <= 1 && label.left < right && label.left + label.width > left && label.top < bottom && label.top + label.height > top;
			label.plate.visible = seen;
			if (!seen)
				continue;
			label.plate.x = label.left - left;
			label.plate.y = label.top - top;
			if (label.counted && label.left >= left && label.top >= top && label.left + label.width <= right && label.top + label.height <= bottom)
				wholeCount++;
			var dx = label.x - eye.x, dy = label.y - eye.y, dz = label.z - eye.z;
			label.away = dx * dx + dy * dy + dz * dz;
			shown.push(label);
		}
		// The farthest first, of two as far the one added first.
		shown.sort((a, b) -> a.away > b.away ? -1 : a.away < b.away ? 1 : a.order - b.order);
		for (i in 0...shown.length) {
			var label = shown[i];
			label.plate.zIndex = label == pointed ? shown.length : i;
			label.plate.color = label == pointed ? POINTED : PLATE;
		}
	}

	/** Returns the label drawn last of those at a place on the screen.

		@param x  The place's x, in design pixels.
		@param y  The place's y.
		@return  The label, or null. */
	public function find(x:Float, y:Float):Null<Label> {
		if (!visible)
			return null;
		var i = shown.length;
		while (i-- > 0) {
			var label = shown[i];
			if (x >= label.left && x < label.left + label.width && y >= label.top && y < label.top + label.height)
				return label;
		}
		return null;
	}

	// Finds a place for those that are new, and for every one again when the text's size or the screen's shape changed.
	function arrange(camera:Camera3d, window:Window):Void {
		var text = Hud.textSize(SIZE, window), wide = window.visibleWidth / window.visibleHeight;
		if (text != size || wide != shape) {
			size = text;
			shape = wide;
			readPlan(camera, window);
			for (label in all)
				label.isNew = true;
			stale = true;
		}
		if (!stale)
			return;
		stale = false;
		var placed = all.filter(label -> !label.isNew);
		placed.sort((a, b) -> a.planY > b.planY ? -1 : a.planY < b.planY ? 1 : 0);
		for (label in all)
			if (label.isNew) {
				label.isNew = false;
				label.measure(size);
				label.asideX = -label.width / 2;
				label.asideY = -label.height;
				label.aside = false;
				if (arranged)
					settle(label, placed);
			}
	}

	// Reads what a meter on the floor is on the screen, at its middle.
	function readPlan(camera:Camera3d, window:Window):Void {
		var ray = camera.computeRay(window.visibleX + window.visibleWidth / 2, window.visibleY + window.visibleHeight / 2);
		var far = (OVER - ray.origin.y) / ray.direction.y;
		var x = ray.origin.x + ray.direction.x * far, z = ray.origin.z + ray.direction.z * far;
		camera.project(x + .5, OVER, z, at);
		alongXx = at.x;
		alongXy = at.y;
		camera.project(x - .5, OVER, z, at);
		alongXx -= at.x;
		alongXy -= at.y;
		camera.project(x, OVER, z + .5, at);
		alongZx = at.x;
		alongZy = at.y;
		camera.project(x, OVER, z - .5, at);
		alongZx -= at.x;
		alongZy -= at.y;
	}

	// Gives a label the free room on the plan nearest to right over its place, those placed being the lowest first.
	function settle(label:Label, placed:Array<Label>):Void {
		var homeX = label.x * alongXx + label.z * alongZx - label.width / 2, homeY = label.x * alongXy + label.z * alongZy - label.height;
		var best = Math.POSITIVE_INFINITY, bestX = 0., bestY = 0., column = 0;
		// The columns by turns to the right and to the left, until one is farther than the room found.
		while (true) {
			var aside = ((column + 1) >> 1) * COLUMN;
			if (aside >= best)
				break;
			var dx = column % 2 == 0 ? -aside : aside, x = homeX + dx;
			for (up in 0...2) {
				var y = homeY;
				// Past one after another, the lowest first going up and the highest first going down.
				for (k in 0...placed.length) {
					var other = placed[up == 0 ? k : placed.length - 1 - k];
					if (x < other.planX + other.width + GAP && other.planX < x + label.width + GAP && y < other.planY + other.height + GAP
						&& other.planY < y + label.height + GAP)
						y = up == 0 ? other.planY - label.height - GAP : other.planY + other.height + GAP;
				}
				var dy = y - homeY, far = Math.sqrt(dx * dx + dy * dy);
				if (far < best) {
					best = far;
					bestX = dx;
					bestY = dy;
				}
			}
			column++;
		}
		label.asideX += bestX;
		label.asideY += bestY;
		label.aside = best > 0;
		label.planX = homeX + bestX;
		label.planY = homeY + bestY;
		var i = placed.length;
		while (i > 0 && placed[i - 1].planY < label.planY)
			i--;
		placed.insert(i, label);
	}
}

/** One name: its plate with its text on it, and its place. */
@:allow(Labels)
class Label {
	static var count = 0;

	/** Gets the text's color, `0xAARRGGBB`: its rarity's. */
	public var color(get, never):Int;

	final x:Float;
	final y:Float;
	final z:Float;
	final counted:Bool;
	final order = count++;
	final plate:UiPanel;
	final text:UiLabel;
	// Its box on the screen in this frame, and how far that is from its place there.
	var left = 0.;
	var top = 0.;
	var width = 0.;
	var height = 0.;
	var asideX = 0.;
	var asideY = 0.;
	// Its box's corner on the plan, whether it isn't right over its place, and whether it waits for a place.
	var planX = 0.;
	var planY = 0.;
	var aside = false;
	var isNew = false;
	// How far its place is from the camera, squared.
	var away = 0.;

	function new(under:UiNode, text:String, color:Int, x:Float, y:Float, z:Float, counted:Bool) {
		this.x = x;
		this.y = y;
		this.z = z;
		this.counted = counted;
		plate = under.add(new UiPanel());
		plate.visible = false;
		this.text = plate.add(new UiLabel(text));
		this.text.anchor = Center;
		this.text.color = color;
	}

	function get_color():Int
		return text.color;

	function measure(size:Float):Void {
		text.size = size;
		text.computeRectangle();
		plate.width = width = text.width + size;
		plate.height = height = size * 1.4;
	}
}
