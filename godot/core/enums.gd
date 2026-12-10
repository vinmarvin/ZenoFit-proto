class_name ZenoEnums
extends RefCounted

enum AppState {
	BOOT,
	MAIN_MENU,
	EXERCISE_SELECT,
	EXERCISE_PREVIEW,
	CALIBRATION,
	SESSION_START,
	ROUND_INTRO,
	ROUND_PLAY,
	ROUND_OUTRO,
	PAUSED,
	RESULTS,
	SETTINGS,
	TUTORIAL,
	CREDITS,
	EXIT_CONFIRM,
	MODE_SELECT,
	EXERCISE_PRACTICE,
	WEIGHT_INPUT
}

enum WorkoutMode {
	STANDARD = 0,
	ENDLESS = 1
}

enum MissingControllers { NONE = 0, LEFT = 1, RIGHT = 2, BOTH = 3 }

enum ExerciseId {
	BOARD_SMASH = 1,
	WIDE_SPLIT = 2,
	SKY_REACH = 3,
	ORBIT_FLOW = 4,
	WRIST_TWIST = 5,
	TORSO_TWIST = 6,
	HORIZON_GAZE = 7,
	SHOULDER_PRESS = 8,
	BICEP_CURL = 9,
	ARM_CIRCLES = 10,
	LATERAL_RAISE = 11
}

enum ExerciseCategory {
	ALL = 0,
	ACTIVE = 1,
	MOBILITY = 2,
	POSTURE = 3
}

enum DifficultyTier {
	GENTLE = 0,
	STANDARD = 1,
	ACTIVE = 2
}

enum HandMode {
	BOTH_HANDS = 0,
	LEFT_ONLY = 1,
	RIGHT_ONLY = 2
}

enum Hand {
	LEFT = 0,
	RIGHT = 1
}

enum TargetHand {
	LEFT = 0,
	RIGHT = 1,
	EITHER = 2,
	BOTH = 3
}

enum SafetyLevel {
	LEVEL_A = 0,
	LEVEL_B = 1
}

## How demanding a move is for a new player (library tags + Quick Break 2 / 1 / 2 balance).
## Not the same as DifficultyTier (Gentle / Standard / ... preset that scales targets).
enum ExerciseDifficulty {
	EASY = 0,
	MEDIUM = 1,
	HARD = 2
}

enum PauseReason {
	NONE = 0,
	MANUAL = 1,
	AUTO_PAUSE_LAP = 2,
	REST_REMINDER = 3,
	LEAN_WARNING = 4,
	RECENTER_REQUIRED = 5,
	INPUT_LOST = 6,
	SYSTEM_MENU = 7
}

enum CalibrationStep {
	SEAT_ANCHOR = 1,
	COMFORT_REACH = 2,
	LAP_ZONE = 3,
	COMPLETE = 4
}

static func get_exercise_title(id: int) -> String:
	match id:
		ExerciseId.BOARD_SMASH: return "Board Smash"
		ExerciseId.WIDE_SPLIT: return "Wide Split"
		ExerciseId.SKY_REACH: return "Sky Reach"
		ExerciseId.ORBIT_FLOW: return "Orbit Flow"
		ExerciseId.WRIST_TWIST: return "Wrist Twist"
		ExerciseId.TORSO_TWIST: return "Torso Twist"
		ExerciseId.HORIZON_GAZE: return "Horizon Gaze"
		ExerciseId.SHOULDER_PRESS: return "Shoulder Press"
		ExerciseId.BICEP_CURL: return "Bicep Curl"
		ExerciseId.ARM_CIRCLES: return "Arm Circles"
		ExerciseId.LATERAL_RAISE: return "Lateral Raise"
		_: return ZenoI18n.pick("Seated Flow", "Gerak Duduk")

static func get_exercise_tagline(id: int) -> String:
	match id:
		ExerciseId.BOARD_SMASH:
			return ZenoI18n.pick("Break wooden boards with your hands", "Patahkan papan kayu dengan tanganmu")
		ExerciseId.WIDE_SPLIT:
			return ZenoI18n.pick("Open chest and upper back", "Buka dada dan punggung atas")
		ExerciseId.SKY_REACH:
			return ZenoI18n.pick("Lift lantern from chest to sky ring", "Angkat lentera dari dada ke atas")
		ExerciseId.ORBIT_FLOW:
			return ZenoI18n.pick("Smooth shoulder circle flow", "Putaran bahu halus dan terarah")
		ExerciseId.WRIST_TWIST:
			return ZenoI18n.pick("Gentle wrist rotation anti-RSI", "Putar pergelangan ringan anti-RSI")
		ExerciseId.TORSO_TWIST:
			return ZenoI18n.pick("Rotate upper torso left and right", "Putar tubuh atas ke kiri dan kanan")
		ExerciseId.HORIZON_GAZE:
			return ZenoI18n.pick("Slow neck turns across horizon", "Toleh leher pelan sepanjang horizon")
		ExerciseId.SHOULDER_PRESS:
			return ZenoI18n.pick("Press both hands overhead and lower with control", "Dorong kedua tangan ke atas teratur")
		ExerciseId.BICEP_CURL:
			return ZenoI18n.pick("Curl both arms toward shoulders and extend smoothly", "Tekuk dan luruskan lengan perlahan")
		ExerciseId.ARM_CIRCLES:
			return ZenoI18n.pick("Circle both arms forward, then backward", "Putar lengan ke depan, lalu ke belakang")
		ExerciseId.LATERAL_RAISE:
			return ZenoI18n.pick("Raise both arms to shoulder height and lower", "Angkat lengan ke samping setinggi bahu")
		_:
			return ZenoI18n.pick("Comfortable seated movement", "Gerakan duduk yang nyaman")

static func get_exercise_area(id: int) -> String:
	match id:
		ExerciseId.BOARD_SMASH: return ZenoI18n.pick("Arms & Chest", "Lengan & Dada")
		ExerciseId.WIDE_SPLIT: return ZenoI18n.pick("Upper Back & Chest", "Punggung Atas & Dada")
		ExerciseId.SKY_REACH: return ZenoI18n.pick("Shoulders", "Bahu")
		ExerciseId.ORBIT_FLOW: return ZenoI18n.pick("Shoulders & Mobility", "Bahu & Mobilitas")
		ExerciseId.WRIST_TWIST: return ZenoI18n.pick("Wrists & Forearms", "Pergelangan & Lengan")
		ExerciseId.TORSO_TWIST: return ZenoI18n.pick("Core & Spine", "Otot Inti & Punggung")
		ExerciseId.HORIZON_GAZE: return ZenoI18n.pick("Neck", "Leher")
		ExerciseId.SHOULDER_PRESS: return ZenoI18n.pick("Shoulders & Triceps", "Bahu & Trisep")
		ExerciseId.BICEP_CURL: return ZenoI18n.pick("Biceps", "Bisep")
		ExerciseId.ARM_CIRCLES: return ZenoI18n.pick("Shoulders", "Bahu")
		ExerciseId.LATERAL_RAISE: return ZenoI18n.pick("Lateral Deltoid", "Bahu Samping")
		_: return ZenoI18n.pick("Upper Body", "Tubuh Bagian Atas")

static func get_exercise_cue(id: int) -> String:
	match id:
		ExerciseId.BOARD_SMASH:
			return ZenoI18n.pick(
				"Strike Mint (left) & Amber (right) boards with the matching hand",
				"Pukul papan Mint (kiri) & Amber (kanan) dengan tangan yang sesuai"
			)
		ExerciseId.WIDE_SPLIT:
			return ZenoI18n.pick(
				"Gather chi at the orb, then split wide",
				"Kumpulkan chi di orb, lalu buka lebar"
			)
		ExerciseId.SKY_REACH:
			return ZenoI18n.pick(
				"Scoop the lantern near chest, lift up and hold to release",
				"Ambil lentera di depan dada, angkat & tahan untuk melepas"
			)
		ExerciseId.ORBIT_FLOW:
			return ZenoI18n.pick(
				"Trace mirrored circles on tilted rings",
				"Ikuti lingkaran cermin pada cincin miring"
			)
		ExerciseId.WRIST_TWIST:
			return ZenoI18n.pick(
				"Keep forearms steady and rotate wrists",
				"Jaga lengan bawah stabil lalu putar pergelangan"
			)
		ExerciseId.TORSO_TWIST:
			return ZenoI18n.pick(
				"Hold hands near chest and turn your torso",
				"Jaga tangan di depan dada lalu putar tubuh atas"
			)
		ExerciseId.HORIZON_GAZE:
			return ZenoI18n.pick(
				"Aim head ring slowly onto each lantern (hands rest)",
				"Arahkan cincin kepala pelan ke tiap lentera (tangan istirahat)"
			)
		ExerciseId.SHOULDER_PRESS:
			return ZenoI18n.pick(
				"Grip the bell ropes: press up, then pull down to ring the bell",
				"Pegang tali lonceng: dorong ke atas, lalu tarik turun membunyikan lonceng"
			)
		ExerciseId.BICEP_CURL:
			return ZenoI18n.pick(
				"From arms down, curl up along the arc — elbows stay still",
				"Dari lengan lurus ke bawah, tekuk naik — siku tetap diam"
			)
		ExerciseId.ARM_CIRCLES:
			return ZenoI18n.pick(
				"Arms straight out — small circles along the ring",
				"Lengan lurus ke samping — putar kecil mengikuti cincin"
			)
		ExerciseId.LATERAL_RAISE:
			return ZenoI18n.pick(
				"Lift and lower both arms along the lateral tension arc",
				"Angkat dan turunkan kedua lengan ikuti lengkung samping"
			)
		_:
			return ZenoI18n.pick(
				"Move comfortably within your reach",
				"Bergeraklah dengan nyaman sesuai jangkauanmu"
			)

static func get_exercise_preview_steps(id: int) -> Array[String]:
	if ZenoI18n.is_indonesian():
		match id:
			ExerciseId.BOARD_SMASH:
				return [
					"Papan Mint untuk tangan kiri, Amber untuk tangan kanan — papan diam, julurkan tanganmu",
					"Pukul lurus, jab jauh sampai lengan lurus, silang melewati tengah badan, ke atas, hook, atau uppercut sesuai posisi papan",
					"Pukul tegas dari bahu; dorongan pelan tidak mematahkan papan"
				]
			ExerciseId.WIDE_SPLIT:
				return [
					"Tangkupkan kedua tangan di orb chi di depan dada",
					"Tahan sebentar sampai orb penuh dan memancarkan partikel",
					"Kepalkan tangan lalu buka kedua lengan lebar untuk memecahkan papan sisi"
				]
			ExerciseId.SKY_REACH:
				return [
					"Raih setinggi dada ke cincin awal untuk mengambil tiap lentera",
					"Angkat diagonal ke depan-atas menuju cincin langit bercahaya",
					"Tahan sebentar hingga cincin langit penuh lalu lepaskan"
				]
			ExerciseId.ORBIT_FLOW:
				return [
					"Posisikan kedua tangan di atas cincin Zen miring di depanmu",
					"Gerakkan kedua lengan melingkar simetris ikuti kilau panduan",
					"Balik arah putaran dengan tenang saat panduan berbalik"
				]
			ExerciseId.WRIST_TWIST:
				return [
					"Tahan kedua lengan bawah dengan stabil di dalam cincin dial",
					"Mulai dengan jempol ke atas, lalu putar kedua jempol ke luar/ke dalam ke penanda emas",
					"Tahan sejenak di posisi target hingga terdengar nada konfirmasi"
				]
			ExerciseId.TORSO_TWIST:
				return [
					"Duduk tegak stabil dengan kedua kaki menapak lantai",
					"Jaga tangan dekat dada lalu putar tubuh bagian atas bersama kepala",
					"Tahan bidikan ke papan samping hingga papan pecah"
				]
			ExerciseId.HORIZON_GAZE:
				return [
					"Istirahatkan kedua tangan dengan nyaman (kontroler boleh dilepas)",
					"Tolehkan kepala perlahan agar cincin cahaya mengarah ke lentera",
					"Tahan stabil selama satu detik hingga cincin lentera penuh"
				]
			ExerciseId.SHOULDER_PRESS:
				return [
					"Pegang kedua tali setinggi bahu; Set 1: dorong ke atas sampai cincin atas",
					"Set 2: Tarik tali turun pelan ke setinggi bahu, lonceng berbunyi",
					"Bahu tetap turun (jangan terangkat ke telinga), ikuti jalur cahaya"
				]
			ExerciseId.BICEP_CURL:
				return [
					"Siku di samping badan, mulai dengan lengan hampir lurus ke bawah",
					"Set 1: Tekuk kedua siku mengangkat tangan menuju bahu",
					"Set 2: Luruskan siku kembali ke bawah secara halus"
				]
			ExerciseId.ARM_CIRCLES:
				return [
					"Rentangkan kedua lengan lurus ke samping setinggi bahu",
					"Set 1: Buat lingkaran kecil ke depan mengikuti cincin",
					"Set 2: Lingkaran kecil ke belakang, bahu tetap rileks"
				]
			ExerciseId.LATERAL_RAISE:
				return [
					"Set 1: Angkat kedua lengan ke samping hingga setinggi bahu",
					"Set 2: Turunkan kedua lengan kembali ke sisi tubuh pelan-pelan",
					"Ikuti lengkung cahaya samping agar gerakan tetap seimbang"
				]
			_:
				return [
					"Duduk tegak dengan nyaman di kursimu",
					"Ikuti pratinjau gerakan Zeno sesuai ritmemu",
					"Berhenti kapan saja jika terasa tidak nyaman"
				]
	match id:
		ExerciseId.BOARD_SMASH:
			return [
				"Mint boards are for your left hand, Amber for your right — boards stay put, reach out to them",
				"Punch straight, long-jab to full reach, cross over the body, high, hook, or uppercut to match where the board sits",
				"Punch crisply from the shoulder; a slow push will not break a board"
			]
		ExerciseId.WIDE_SPLIT:
			return [
				"Cup both hands around the chi orb in front of your chest",
				"Hold briefly until the orb is full and sparkles",
				"Make fists and open both arms wide to break both side boards"
			]
		ExerciseId.SKY_REACH:
			return [
				"Reach chest-low into the start ring to scoop each lantern",
				"Lift diagonally forward-up into the glowing overhead sky ring",
				"Hold steady briefly until the sky ring fills and releases it"
			]
		ExerciseId.ORBIT_FLOW:
			return [
				"Hold both hands above the tilted Zen rings in front of you",
				"Sweep both arms in smooth mirrored circles with the sparks",
				"Reverse sweep direction calmly when the cue flips"
			]
		ExerciseId.WRIST_TWIST:
			return [
				"Rest your forearms comfortably inside the dial rings",
				"Start thumbs-up, then roll both thumbs outward/inward to the gold marker",
				"Hold briefly at the target until the dial chimes"
			]
		ExerciseId.TORSO_TWIST:
			return [
				"Sit steadily with both feet grounded on the floor",
				"Keep hands close to your chest and turn your upper torso",
				"Hold your aim on the side board to shatter it"
			]
		ExerciseId.HORIZON_GAZE:
			return [
				"Rest your hands comfortably (controllers can stay off)",
				"Turn your head slowly so the glowing ring meets each lantern",
				"Hold steady for one second until the lantern ring fills"
			]
		ExerciseId.SHOULDER_PRESS:
			return [
				"Grip both ropes at shoulder height; Set 1: press up to the top rings",
				"Set 2: Pull the ropes down slowly to shoulder height to ring the bell",
				"Keep shoulders down (not up by your ears) and follow the glowing path"
			]
		ExerciseId.BICEP_CURL:
			return [
				"Elbows by your sides, start with arms almost straight down",
				"Set 1: Bend both elbows to curl hands up toward your shoulders",
				"Set 2: Extend both elbows smoothly back down"
			]
		ExerciseId.ARM_CIRCLES:
			return [
				"Hold both arms straight out to the sides at shoulder height",
				"Set 1: Draw small circles forward along the glowing ring",
				"Set 2: Small circles backward, shoulders relaxed"
			]
		ExerciseId.LATERAL_RAISE:
			return [
				"Set 1: Raise both arms out to the sides up to shoulder height",
				"Set 2: Lower both arms smoothly back down along the arc",
				"Follow the lateral tension path for balanced form"
			]
		_:
			return [
				"Sit comfortably upright in your chair",
				"Follow Zeno's movement preview at your own pace",
				"Stop anytime if you feel discomfort"
			]

static func get_exercise_dumbbell_note(id: int) -> String:
	match id:
		ExerciseId.SHOULDER_PRESS, ExerciseId.BICEP_CURL, ExerciseId.ARM_CIRCLES:
			return ZenoI18n.pick(
				"Want a more effective workout? You can use a pair of dumbbells to add resistance during this exercise. Don't have dumbbells? No problem! You can still do this exercise using just your hands.",
				"Ingin mendapatkan latihan yang lebih optimal? Kamu bisa menggunakan sepasang dumbbell untuk menambahkan resistensi selama latihan. Tidak punya dumbbell? Tidak masalah! Kamu tetap bisa melakukan exercise ini hanya dengan menggunakan tangan."
			)
		_:
			return ""

static func get_exercise_category(id: int) -> int:
	match id:
		ExerciseId.BOARD_SMASH, ExerciseId.WIDE_SPLIT, ExerciseId.SHOULDER_PRESS, ExerciseId.BICEP_CURL, ExerciseId.LATERAL_RAISE:
			return ExerciseCategory.ACTIVE
		ExerciseId.SKY_REACH, ExerciseId.ORBIT_FLOW, ExerciseId.WRIST_TWIST, ExerciseId.ARM_CIRCLES:
			return ExerciseCategory.MOBILITY
		ExerciseId.TORSO_TWIST, ExerciseId.HORIZON_GAZE:
			return ExerciseCategory.POSTURE
		_:
			return ExerciseCategory.ACTIVE

## Rated by how hard a move FEELS to a seated player (not by code thresholds): team playtest +
## pilot feedback ("Board Smash takes little effort"), arm time spent raised, body rotation on a
## fixed chair, and how easy the motion is to understand the first time.
static func get_exercise_difficulty(id: int) -> int:
	match id:
		ExerciseId.BOARD_SMASH, ExerciseId.WIDE_SPLIT, ExerciseId.HORIZON_GAZE:
			return ExerciseDifficulty.EASY
		ExerciseId.SKY_REACH, ExerciseId.WRIST_TWIST, ExerciseId.ORBIT_FLOW, ExerciseId.BICEP_CURL:
			return ExerciseDifficulty.MEDIUM
		_:
			return ExerciseDifficulty.HARD # Torso Twist, Shoulder Press, Lateral Raise, Arm Circles

static func get_exercise_difficulty_name(level: int) -> String:
	match level:
		ExerciseDifficulty.EASY: return ZenoI18n.pick("Easy", "Mudah")
		ExerciseDifficulty.MEDIUM: return ZenoI18n.pick("Medium", "Sedang")
		_: return ZenoI18n.pick("Hard", "Sulit")

## Metabolic equivalent (MET) of each seated upper-body move, for the daily calorie estimate
## (kcal = MET x body weight kg x hours). Light seated calisthenics / stretching range (~1.5-3).
static func get_exercise_met(id: int) -> float:
	match id:
		ExerciseId.BOARD_SMASH: return 3.0
		ExerciseId.SHOULDER_PRESS: return 2.8
		ExerciseId.WIDE_SPLIT, ExerciseId.BICEP_CURL, ExerciseId.LATERAL_RAISE, ExerciseId.ARM_CIRCLES: return 2.5
		ExerciseId.SKY_REACH, ExerciseId.ORBIT_FLOW: return 2.3
		ExerciseId.TORSO_TWIST: return 2.0
		ExerciseId.WRIST_TWIST: return 1.8
		ExerciseId.HORIZON_GAZE: return 1.5
		_: return 2.0

static func get_exercise_safety_level(id: int) -> int:
	match id:
		ExerciseId.TORSO_TWIST, ExerciseId.HORIZON_GAZE:
			return SafetyLevel.LEVEL_B
		_:
			return SafetyLevel.LEVEL_A

static func get_category_name(cat: int) -> String:
	match cat:
		ExerciseCategory.ALL: return ZenoI18n.pick("All Exercises", "Semua Latihan")
		ExerciseCategory.ACTIVE: return ZenoI18n.pick("Active", "Aktif")
		ExerciseCategory.MOBILITY: return ZenoI18n.pick("Mobility", "Mobilitas")
		ExerciseCategory.POSTURE: return ZenoI18n.pick("Posture", "Postur")
		_: return ZenoI18n.pick("All Exercises", "Semua Latihan")

## ZenoFit is controller-only (hand tracking is not supported): the single input source label.
static func get_input_label() -> String:
	return ZenoI18n.pick("Controllers", "Kontroler")

static func get_workout_mode_name(mode: int) -> String:
	match mode:
		WorkoutMode.ENDLESS: return ZenoI18n.pick("Endless", "Endless")
		_: return ZenoI18n.pick("Standard", "Standar")

# ==============================================================================
# Round pacing: timed vs. rep/set-based
# ==============================================================================
## Reactive / continuous-flow exercises keep a countdown (Board Smash, Orbit Flow).
## Everything with a natural rep goes rep-based (no visible timer), sized to roughly match
## the old 45 s single-exercise / 30 s Quick Break round.
const TWO_SET_REPS_SINGLE: int = 10
const TWO_SET_REPS_QUICK_BREAK: int = 6

static func is_two_set_exercise(id: int) -> bool:
	return id == ExerciseId.SHOULDER_PRESS or id == ExerciseId.BICEP_CURL \
		or id == ExerciseId.ARM_CIRCLES or id == ExerciseId.LATERAL_RAISE

static func is_timed_exercise(id: int) -> bool:
	return id == ExerciseId.BOARD_SMASH or id == ExerciseId.ORBIT_FLOW

## Reps per set for two-set exercises.
static func get_two_set_reps(quick_break: bool) -> int:
	return TWO_SET_REPS_QUICK_BREAK if quick_break else TWO_SET_REPS_SINGLE

## Total rep goal for single-set rep-based exercises (0 = timed or two-set).
static func get_rep_goal(id: int, quick_break: bool) -> int:
	match id:
		ExerciseId.WIDE_SPLIT: return 8 if quick_break else 12
		ExerciseId.SKY_REACH: return 6 if quick_break else 10
		ExerciseId.WRIST_TWIST: return 8 if quick_break else 12
		ExerciseId.TORSO_TWIST: return 6 if quick_break else 10
		ExerciseId.HORIZON_GAZE: return 6 if quick_break else 10
		_: return 0

## Short duration/goal label for the Exercise Preview & Library ("45 sec", "12 reps", "2 × 10").
static func get_round_goal_label(id: int, quick_break: bool = false) -> String:
	if is_two_set_exercise(id):
		return ZenoI18n.pick("2 sets × %d", "2 set × %d") % get_two_set_reps(quick_break)
	var goal := get_rep_goal(id, quick_break)
	if goal > 0:
		return ZenoI18n.pick("%d reps", "%d repetisi") % goal
	return ZenoI18n.pick("%d sec", "%d dtk") % (30 if quick_break else 45)
