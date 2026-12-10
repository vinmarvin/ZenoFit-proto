class_name ZenoI18n
extends RefCounted

## Central static localization helper for ZenoFit (English "en" & Bahasa Indonesia "id").
## Implemented as static class state so ZenoEnums, detached mechanics, calibration,
## spatial UI panels, and headless acceptance tests work seamlessly with zero autoload lookups.

const LANG_EN: String = "en"
const LANG_ID: String = "id"

static var current_lang: String = LANG_EN

static func normalize_language(lang: String) -> String:
	return LANG_ID if lang.strip_edges().to_lower() == LANG_ID else LANG_EN

static func set_language(lang: String) -> String:
	current_lang = normalize_language(lang)
	return current_lang

static func get_language() -> String:
	return current_lang

static func is_indonesian() -> bool:
	return current_lang == LANG_ID

static func pick(en_text: String, id_text: String) -> String:
	return id_text if current_lang == LANG_ID else en_text

static func get_language_display_name(lang: String = "") -> String:
	var target := current_lang if lang.is_empty() else normalize_language(lang)
	return "Bahasa Indonesia" if target == LANG_ID else "English"

static func get_difficulty_name(tier: int) -> String:
	match tier:
		ZenoEnums.DifficultyTier.GENTLE:
			return pick("Gentle", "Ringan")
		ZenoEnums.DifficultyTier.ACTIVE:
			return pick("Active", "Aktif")
		_:
			return pick("Standard", "Standar")

static func get_hand_mode_name(mode: int) -> String:
	match mode:
		ZenoEnums.HandMode.LEFT_ONLY:
			return pick("Left Only", "Tangan Kiri")
		ZenoEnums.HandMode.RIGHT_ONLY:
			return pick("Right Only", "Tangan Kanan")
		_:
			return pick("Both Hands", "Kedua Tangan")

static func get_tracking_recovery_message(mask: int) -> String:
	match mask:
		ZenoEnums.MissingControllers.LEFT:
			return pick("Left controller lost tracking. Bring it into view.", "Pelacakan kontroler kiri hilang. Bawa ke area pandang.")
		ZenoEnums.MissingControllers.RIGHT:
			return pick("Right controller lost tracking. Bring it into view.", "Pelacakan kontroler kanan hilang. Bawa ke area pandang.")
		ZenoEnums.MissingControllers.BOTH:
			return pick("Both controllers lost tracking. Bring them into view.", "Pelacakan kedua kontroler hilang. Bawa kembali ke area pandang.")
	return pick("Tracking is back. Resume when ready.", "Pelacakan pulih. Lanjutkan saat siap.")

static func get_pause_message(reason: int) -> String:
	match reason:
		ZenoEnums.PauseReason.AUTO_PAUSE_LAP:
			return pick(
				"Hands rested in lap for 2 seconds. Take a breather!",
				"Tangan beristirahat di pangkuan selama 2 detik. Tarik napas dulu!"
			)
		ZenoEnums.PauseReason.INPUT_LOST:
			return pick(
				"Controller tracking was lost. Wake or reconnect both controllers to continue.",
				"Pelacakan kontroler terputus. Nyalakan atau sambungkan lagi kedua kontroler untuk lanjut."
			)
		ZenoEnums.PauseReason.LEAN_WARNING:
			return pick(
				"Please return to a centered, upright seated posture.",
				"Kembali ke posisi duduk tegak dan seimbang di tengah."
			)
		ZenoEnums.PauseReason.REST_REMINDER:
			return pick(
				"Time for a quick breather — relax your shoulders and neck.",
				"Waktunya rehat sejenak — rilekskan bahu dan lehermu."
			)
		ZenoEnums.PauseReason.SYSTEM_MENU:
			return pick(
				"Headset menu opened, so the workout paused. Your progress is saved.",
				"Menu headset terbuka, jadi latihan dijeda. Progresmu tersimpan."
			)
		ZenoEnums.PauseReason.RECENTER_REQUIRED:
			return pick(
				"View recentered. Confirm your seated posture to continue.",
				"Tampilan dipusatkan ulang. Pastikan posisi duduk nyaman lalu lanjutkan."
			)
		_:
			return pick(
				"Your progress is saved. Resume when you're ready.",
				"Progresmu tersimpan. Lanjutkan saat kamu siap."
			)
