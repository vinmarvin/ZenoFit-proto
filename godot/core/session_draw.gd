class_name SessionDraw
extends RefCounted

## Exercise registry, category / difficulty filters, and the Quick Break 5-round playlist generator.
## Quick Break = Easy, Medium, Hard, Hard, Easy (any tiers); covers Active, Mobility and Posture with no consecutive Level B rounds.

static func get_all_exercises() -> Array[int]:
	return [
		ZenoEnums.ExerciseId.BOARD_SMASH,
		ZenoEnums.ExerciseId.WIDE_SPLIT,
		ZenoEnums.ExerciseId.SKY_REACH,
		ZenoEnums.ExerciseId.ORBIT_FLOW,
		ZenoEnums.ExerciseId.WRIST_TWIST,
		ZenoEnums.ExerciseId.TORSO_TWIST,
		ZenoEnums.ExerciseId.HORIZON_GAZE,
		ZenoEnums.ExerciseId.SHOULDER_PRESS,
		ZenoEnums.ExerciseId.BICEP_CURL,
		ZenoEnums.ExerciseId.ARM_CIRCLES,
		ZenoEnums.ExerciseId.LATERAL_RAISE
	]

static func get_exercises_by_category(category: int) -> Array[int]:
	if category == ZenoEnums.ExerciseCategory.ALL:
		return get_all_exercises()
	var out: Array[int] = []
	for id in get_all_exercises():
		if ZenoEnums.get_exercise_category(id) == category:
			out.append(id)
	return out

## Library order: Easy first, then Medium, then Hard (stable within a level).
static func sort_by_difficulty(ids: Array[int]) -> Array[int]:
	var out: Array[int] = []
	for level in [ZenoEnums.ExerciseDifficulty.EASY, ZenoEnums.ExerciseDifficulty.MEDIUM, ZenoEnums.ExerciseDifficulty.HARD]:
		for id in ids:
			if ZenoEnums.get_exercise_difficulty(id) == level:
				out.append(id)
	return out

## Quick Break order by ExerciseDifficulty: warm-up -> peak -> cool-down.
const QUICK_BREAK_SHAPE := [
	ZenoEnums.ExerciseDifficulty.EASY,
	ZenoEnums.ExerciseDifficulty.MEDIUM,
	ZenoEnums.ExerciseDifficulty.HARD,
	ZenoEnums.ExerciseDifficulty.HARD,
	ZenoEnums.ExerciseDifficulty.EASY,
]

static func get_exercises_by_difficulty(level: int) -> Array[int]:
	var out: Array[int] = []
	for id in get_all_exercises():
		if ZenoEnums.get_exercise_difficulty(id) == level:
			out.append(id)
	return out

## 5 distinct exercises, always 2 Easy / 1 Medium / 2 Hard in the order Easy, Medium, Hard, Hard,
## Easy. Works for any difficulty tiers: it draws a mix, places Level B moves where they cannot touch
## (Easy one first, Hard one in slot 3), and re-draws until Active, Mobility and Posture are all in it
## and no two Level B rounds are back-to-back.
const QUICK_BREAK_MAX_TRIES: int = 64

static func draw_quick_break_mix(
	previous_lineup: Array[int] = [],
	rng: RandomNumberGenerator = null
) -> Array[int]:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var best: Array[int] = []
	for _try in range(QUICK_BREAK_MAX_TRIES):
		var lineup := _draw_shaped_lineup(previous_lineup, rng)
		if best.is_empty():
			best = lineup
		if _covers_all_categories(lineup) and not _has_consecutive_level_b(lineup):
			return lineup
	return best

static func _draw_shaped_lineup(previous_lineup: Array[int], rng: RandomNumberGenerator) -> Array[int]:
	var easy := _pick_distinct(get_exercises_by_difficulty(ZenoEnums.ExerciseDifficulty.EASY), 2, previous_lineup, rng)
	var medium := _pick_distinct(get_exercises_by_difficulty(ZenoEnums.ExerciseDifficulty.MEDIUM), 1, previous_lineup, rng)
	var hard := _pick_distinct(get_exercises_by_difficulty(ZenoEnums.ExerciseDifficulty.HARD), 2, previous_lineup, rng)
	if easy.size() < 2 or medium.size() < 1 or hard.size() < 2:
		return []
	# Level B Hard move goes to slot 3 (next to Medium), Level B Easy move to slot 1, so they never touch.
	if _is_level_b(hard[1]) and not _is_level_b(hard[0]):
		hard.reverse()
	var easy_b_first := _is_level_b(easy[0]) or _is_level_b(easy[1])
	if easy_b_first and not _is_level_b(easy[0]):
		easy.reverse()
	elif not easy_b_first and rng.randf() < 0.5:
		easy.reverse()
	return [easy[0], medium[0], hard[0], hard[1], easy[1]]

static func _pick_distinct(pool: Array[int], count: int, prev_seen: Array[int], rng: RandomNumberGenerator) -> Array[int]:
	var left := pool.duplicate()
	var out: Array[int] = []
	while out.size() < count and not left.is_empty():
		var id := _weighted_pick(left, prev_seen, rng)
		out.append(id)
		left.erase(id)
	return out

static func _is_level_b(id: int) -> bool:
	return ZenoEnums.get_exercise_safety_level(id) == ZenoEnums.SafetyLevel.LEVEL_B

static func _covers_all_categories(lineup: Array[int]) -> bool:
	var cats := {}
	for id in lineup:
		cats[ZenoEnums.get_exercise_category(id)] = true
	return cats.has(ZenoEnums.ExerciseCategory.ACTIVE) and cats.has(ZenoEnums.ExerciseCategory.MOBILITY) and cats.has(ZenoEnums.ExerciseCategory.POSTURE)

static func _has_consecutive_level_b(lineup: Array[int]) -> bool:
	for i in range(1, lineup.size()):
		if _is_level_b(lineup[i]) and _is_level_b(lineup[i - 1]):
			return true
	return false

## Draws the next 5-exercise batch for an Endless Quick Break stream while ensuring no duplicate
## exercise and no consecutive Level B across the boundary from `last_exercise_id`.
static func draw_endless_quick_break_batch(
	last_exercise_id: int,
	previous_lineup: Array[int] = [],
	rng: RandomNumberGenerator = null
) -> Array[int]:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var prev_was_b := last_exercise_id > 0 and ZenoEnums.get_exercise_safety_level(last_exercise_id) == ZenoEnums.SafetyLevel.LEVEL_B
	var candidate: Array[int] = []
	for _attempt in range(16):
		candidate = draw_quick_break_mix(previous_lineup, rng)
		if candidate.is_empty():
			return candidate
		var first_id := candidate[0]
		var boundary_b := prev_was_b and ZenoEnums.get_exercise_safety_level(first_id) == ZenoEnums.SafetyLevel.LEVEL_B
		if first_id != last_exercise_id and not boundary_b:
			return candidate
	# Deterministic fallback: swap the two Easy slots (first / last) so the Easy-Medium-Hard-Hard-Easy
	# shape is kept while the batch boundary avoids a repeat or back-to-back Level B.
	var last_i := candidate.size() - 1
	if last_i > 0 and candidate[last_i] != last_exercise_id \
		and not (prev_was_b and ZenoEnums.get_exercise_safety_level(candidate[last_i]) == ZenoEnums.SafetyLevel.LEVEL_B):
		var swapped: Array[int] = candidate.duplicate()
		swapped[0] = candidate[last_i]
		swapped[last_i] = candidate[0]
		return swapped
	return candidate

static func _weighted_pick(pool: Array[int], prev_seen: Array[int], rng: RandomNumberGenerator) -> int:
	var weights: Array[float] = []
	var total_w := 0.0
	for id in pool:
		var w := 0.5 if prev_seen.has(id) else 1.0
		weights.append(w)
		total_w += w
	var roll := rng.randf() * total_w
	var accum := 0.0
	for i in range(pool.size()):
		accum += weights[i]
		if roll <= accum:
			return pool[i]
	return pool[pool.size() - 1]
