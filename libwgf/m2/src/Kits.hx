/** The heroes' characters. **/
class Kits {
	/** The suite's Adventurer. **/
	public static final adventurer:Kit = {
		idle: "CharacterArmature|Idle",
		forward: "CharacterArmature|Run_Forward",
		forward_speed: 4.29,
		backward: "CharacterArmature|Run_Backward",
		backward_speed: 4.55,
		thigh: "UpperLeg.L",
		toes: ["Toe.L", "Toe.R"],
		spine: [{name: "Abdomen", share: 0.3}, {name: "Torso", share: 0.35}, {name: "Chest", share: 0.35}],
		head: [{name: "Neck", share: 0.4}, {name: "Head", share: 0.6}],
		upper: "Abdomen",
		whole: null,
		time_scale: Data.shared.hero.swing.time_scale,
		steps: null,
		stance: null,
		strokes: [
			for (s in Data.shared.hero.swing.strokes)
				{clip: "CharacterArmature|" + Data.shared.hero.swing.clip, hit: s.hit_seconds, end: s.end_seconds}
		]
	};

	/** A trial (`hero=ranger`): the Universal skeleton, with 360run's reworked runs and the Universal Animation Library 2's combo. **/
	public static final ranger:Kit = {
		idle: "Sword_Idle",
		forward: "Jog_F",
		forward_speed: 5.07,
		backward: "Jog_B",
		backward_speed: 4.1,
		thigh: "thigh_l",
		toes: ["ball_l", "ball_r"],
		spine: [{name: "spine_01", share: 0.3}, {name: "spine_02", share: 0.35}, {name: "spine_03", share: 0.35}],
		head: [{name: "neck_01", share: 0.4}, {name: "Head", share: 0.6}],
		upper: "spine_01",
		whole: "pelvis",
		time_scale: 1.2,
		steps: Steps.ranger,
		stance: [[0.18, 0.22], [-0.28, -0.19]],
		strokes: [
			{clip: "Sword_A", hit: 0.24, end: 0.4, back: "Sword_A_Rec", turns: {foot: 0, at: [0.27, 0.24]}, ends: [[-0.63, 0.26], [0.23, -0.28]]},
			{clip: "Sword_B", hit: 0.25, end: 0.5, back: "Sword_B_Rec", turns: {foot: 0, at: [-0.63, 0.26]}, ends: [[-0.75, 0.22], [0.27, -0.2]]},
			{clip: "Sword_C", hit: 0.66, end: 1.0, back: "Sword_C", turns: {foot: 1, at: [0.27, -0.2]}, ends: [[0.45, -0.14], [-0.89, -0.33]]}
		]
	};
}
