class_name ZenoCredits
extends RefCounted

## Single source of truth for the in-game Credits screen (`ZenoWorldUI`, CREDITS state).
## Every shipped model / audio file must be listed in one entry's `files` (checked by the
## acceptance suite), so a new asset cannot ship without attribution.
##
## Entry: { "title": [en, id], "by": [en, id], "license": String, "files": PackedStringArray }

const TEAM_NAME := ["Team ZenoFit — Group 4 (Lebah Ganteng)", "Tim ZenoFit — Kelompok 4 (Lebah Ganteng)"]
const INSTITUTION := "Institut Teknologi Sepuluh Nopember (ITS)"
const COURSE := ["Extended Reality course (EF234711 / EA234505)", "Mata kuliah Extended Reality (EF234711 / EA234505)"]

const TEAM_MEMBERS := [
	["Muhammad Naufal Dzakwan", ["Project Manager & UI Designer", "Manajer Proyek & Desainer UI"]],
	["Muhammad Rafi Budiman", ["Asset Manager", "Pengelola Aset"]],
	["Rynofaldi Damario Dzaki", ["Game Developer", "Pengembang Game"]],
	["Ryan Marvin Sirait", ["Game Developer", "Pengembang Game"]],
]

## 3D models.
const MODELS := [
	{"title": ["\"Japanese Traditional Room\" (dojo room)", "\"Japanese Traditional Room\" (ruang dojo)"],
		"by": ["jrevel — Sketchfab", "jrevel — Sketchfab"], "license": "CC BY 4.0",
		"files": ["Environment.glb"]},
	{"title": ["\"Rigged Low Poly Hand\" (player hands)", "\"Rigged Low Poly Hand\" (tangan pemain)"],
		"by": ["Stickman — Sketchfab (skin texture added)", "Stickman — Sketchfab (tekstur kulit ditambahkan)"], "license": "CC BY 4.0",
		"files": ["Hand_textured.glb"]},
	{"title": ["\"orb of Chi\" (Wide Split)", "\"orb of Chi\" (Wide Split)"],
		"by": ["themighty808 — Sketchfab", "themighty808 — Sketchfab"], "license": "CC BY 4.0",
		"files": ["orb_of_chi.glb"]},
	{"title": ["Zeno mascot, karate breaking board", "Maskot Zeno, papan pukul karate"],
		"by": ["Generated with Claude Sonnet 5.5, prepared in Blender by the team", "Dibuat dengan Claude Sonnet 5.5, dirapikan di Blender oleh tim"], "license": "",
		"files": ["Zeno_WithTexture.glb", "KarateBoard.glb"]},
	{"title": ["\"handpan modell\" (Orbit Flow handpans)", "\"handpan modell\" (handpan Orbit Flow)"],
		"by": ["paluskaEszti — Sketchfab (retextured as nitrided steel and split into tone fields by Team ZenoFit)", "paluskaEszti — Sketchfab (tekstur baru baja nitrida & area nada dipisah oleh Tim ZenoFit)"], "license": "CC BY 4.0",
		"files": ["Handpan.glb"]},
	{"title": ["\"Chinese Hand Fan\" (Wrist Twist fans)", "\"Chinese Hand Fan\" (kipas Wrist Twist)"],
		"by": ["Alex Sanches — Sketchfab (cut into folding sections, hand-colour rivet added by Team ZenoFit)", "Alex Sanches — Sketchfab (dipotong jadi bagian lipat & paku warna tangan ditambah oleh Tim ZenoFit)"], "license": "CC BY 4.0",
		"files": ["ChineseFan.glb"]},
	{"title": ["Bell-rope rig, bokken swords, meditation hoops", "Lonceng tali, pedang bokken, ring meditasi"],
		"by": ["Team ZenoFit — procedural Blender models (asset/Objects/*_build.py)", "Tim ZenoFit — model Blender prosedural (asset/Objects/*_build.py)"], "license": "",
		"files": ["BellRig.glb", "Bokken.glb", "MeditationHoop.glb"]},
]

## Audio.
const AUDIO := [
	{"title": ["\"wood hit.wav\" (board break)", "\"wood hit.wav\" (papan pecah)"],
		"by": ["VitaWrap — Freesound #345679", "VitaWrap — Freesound #345679"], "license": "CC BY 4.0",
		"files": ["WoodHit.ogg"]},
	{"title": ["\"Anime_charge_03\" (chi gather)", "\"Anime_charge_03\" (kumpul chi)"],
		"by": ["Euphrosyyn (Freesound) via Pixabay #96230", "Euphrosyyn (Freesound) via Pixabay #96230"], "license": "Pixabay Content License",
		"files": ["OrbCharge.ogg"]},
	{"title": ["Background music: menu, workout and results themes", "Musik latar: tema menu, latihan, dan hasil"],
		"by": ["", ""], "license": "",
		"files": ["MainMenu_BGM.ogg", "Workout_Play.ogg", "Workout_Complete.ogg"]},
	{"title": ["Zeno's generated voice", "Suara sintetis Zeno"],
		"by": ["Kokoro-82M (hexgrad), af_heart", "Kokoro-82M (hexgrad), af_heart"], "license": "Apache 2.0 model",
		"files": ["welcome.ogg", "yay.ogg", "yippee.ogg", "finish.ogg", "high_five.ogg",
			"board_smash.ogg", "wide_split.ogg", "sky_reach.ogg", "orbit_flow.ogg", "wrist_twist.ogg",
			"torso_twist.ogg", "horizon_gaze.ogg", "shoulder_press.ogg", "bicep_curl.ogg", "arm_circles.ogg", "lateral_raise.ogg"]},
	{"title": ["Bronze bell, handpan notes (D Kurd), fan snap, chime, gong, menu click", "Lonceng perunggu, nada handpan (D Kurd), kipas, chime, gong, klik menu"],
		"by": ["Team ZenoFit — synthesized in Godot (autoload/platform.gd)", "Tim ZenoFit — disintesis di Godot (autoload/platform.gd)"], "license": "",
		"files": []},
]

const TOOLS := [
	["Godot Engine 4.7 (MIT License)", "Godot Engine 4.7 (Lisensi MIT)"],
	["OpenXR — Khronos Group", "OpenXR — Khronos Group"],
	["Blender (procedural modelling, asset preparation)", "Blender (pemodelan prosedural, persiapan aset)"],
]

## Contact for attribution / plagiarism concerns about any asset.
const CONTACT_EMAIL := "ryanbelajarcoding@gmail.com"
const CONTACT := [
	"Asset or attribution concern? Email us: " + CONTACT_EMAIL,
	"Ada keberatan soal aset atau atribusi? Email kami: " + CONTACT_EMAIL,
]

const DISCLAIMER := [
	"Preventive seated active-break game for screen workers and gamers. Not a medical device.",
	"Game istirahat aktif duduk untuk pekerja layar & gamer. Bukan alat medis.",
]

static func entry_title(e: Dictionary) -> String:
	return ZenoI18n.pick(e["title"][0], e["title"][1])

## Author + licence line under the title ("" when the entry has neither).
static func entry_detail(e: Dictionary) -> String:
	var by := ZenoI18n.pick(e["by"][0], e["by"][1])
	var lic := String(e["license"])
	if by != "" and lic != "":
		return by + "  ·  " + lic
	return by + lic

static func entry_line(e: Dictionary) -> String:
	var detail := entry_detail(e)
	return entry_title(e) + ("\n   " + detail if detail != "" else "")

## Every file named by any entry (models + audio).
static func credited_files() -> PackedStringArray:
	var out := PackedStringArray()
	for group in [MODELS, AUDIO]:
		for e in group:
			for f in e["files"]:
				out.append(String(f))
	return out
