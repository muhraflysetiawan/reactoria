extends Node
## Autoload singleton — menyimpan pilihan senjata pemain dan konfigurasi efek masing-masing senjata.

const SAVE_PATH := "user://campaign_save.cfg"
const STARTER_ELEMENTS: Array[String] = ["H", "O", "Mg", "C"]
const SFX_HOVER := preload("res://assets/audio/ui/hover-button.mp3")
const SFX_CLICK := preload("res://assets/audio/ui/select-button2.mp3")
const MENU_BGM := preload("res://assets/audio/main-menu/main-menu.mp3")
const SFX_TRANS_WIPE := preload("res://assets/audio/sword_swing1.wav")
const SFX_TRANS_PORTAL := preload("res://assets/audio/water_sword/charged-slash.mp3")
const TRANSITION_SHADER := preload("res://shaders/scene_transition.gdshader")
const UI_FONT_BOLD := preload("res://assets/fonts/Cinzel-Bold.ttf")
const UI_FONT_MEDIUM := preload("res://assets/fonts/Cinzel-Medium.ttf")

signal transition_revealing

const STYLE_MODES: Dictionary = {
	"fade": 0,
	"wipe": 1,
	"portal": 2,
}
const STYLE_EDGE_COLORS: Dictionary = {
	"fade": Color(0.55, 0.50, 0.40, 0.80),
	"wipe": Color(0.55, 0.50, 0.40, 0.95),
	"portal": Color(0.40, 0.72, 0.65, 1.0),
}

# Loadout 2-slot dan ID senjata aktif dari Combine Screen
var loadout_weapons: Array[String] = ["h2o_sword", ""]
var active_slot: int = 0
var selected_weapon_id: String = "h2o_sword":
	set(val):
		selected_weapon_id = val
		if loadout_weapons.size() < 2:
			loadout_weapons.assign([val, ""])
		loadout_weapons[active_slot] = val

# Pengaturan global permainan
var master_volume: float = 1.0
var mouse_sensitivity: float = 0.003

# State Campaign Progression (-1 = mode bebas/pratinjau arena langsung tanpa filter stage)
var current_stage_index: int = -1
var highest_unlocked_stage: int = 0
var cleared_stages: Dictionary = {}
var stage_best_times: Dictionary = {}
var unlocked_elements: Array[String] = ["H", "O", "Mg", "C"]
var persistence_enabled: bool = true
var save_path: String = SAVE_PATH
var last_unlocked_stage_for_anim: int = -1

var _is_transitioning: bool = false
var _is_revealing: bool = false
var _transition_layer: CanvasLayer = null
var _transition_rect: ColorRect = null
var _banner_box: VBoxContainer = null
var _banner_title: Label = null
var _banner_sub: Label = null
var _menu_bgm: AudioStreamPlayer = null
var _bgm_tween: Tween = null
var _trans_sfx: AudioStreamPlayer = null


func _ready() -> void:
	apply_master_volume(master_volume)
	load_campaign_progress()

func apply_master_volume(val: float) -> void:
	master_volume = clampf(val, 0.0, 1.0)
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx == -1:
		return
	AudioServer.set_bus_mute(bus_idx, master_volume <= 0.001)
	if master_volume > 0.001:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(master_volume))

# Daftar lengkap senjata, formula kimia, resep combine, dan konfigurasi efeknya:
# - trail_color: warna efek tebasan (Slash Trail VFX)
# - particle_color: warna efek partikel aura (Aura Glow Particles)
# - sounds: daftar efek suara ayunan (Audio Swing SFX)
# - sound_speeds: variasi kecepatan/pitch suara sesuai combo
# - trail_base & trail_tip: titik anchor khusus (opsional, jika tidak ada otomatis dihitung dari AABB mesh)
const WEAPONS: Array[Dictionary] = [
	{
		"id": "h2o_sword",
		"type": "sword",
		"name": "Aqua Saber",
		"formula": "H₂O",
		"elements": ["H", "O"],
		"chem_class": "water",
		"status_effect": "wet",
		"status_duration": 6.0,
		"status_dps": 0.0,
		"description": "Pedang air yang membelah musuh dan membasahi target.",
		"scene_path": "res://scenes/weapons/sword_h2o.tscn",
		"color": Color(0.2, 0.7, 1.0),
		"trail_color": Color(0.2, 0.85, 1.0),
		"particle_color": Color(0.3, 0.9, 1.0),
		"trail_base": Vector3(0.08, 0.15, 0.0),
		"trail_tip": Vector3(-0.39, 1.02, 0.0),
		"sounds": [
			"res://assets/audio/water_sword/thrust-slash.mp3",
			"res://assets/audio/water_sword/sword-slash.mp3",
			"res://assets/audio/water_sword/charged-slash.mp3",
			"res://assets/audio/water_sword/charged-up-sword-slash.mp3",
		],
		"sound_speeds": [2.0, 1.0, 1.0, 1.0],
	},
	{
		"id": "koh_bow",
		"type": "bow",
		"name": "Crystal Bow",
		"formula": "KOH",
		"elements": ["K", "O", "H"],
		"chem_class": "base",
		"status_effect": "alkali",
		"status_duration": 6.0,
		"status_dps": 0.0,
		"description": "Busur kristal basa yang menandai musuh dengan efek kaustik dari jauh.",
		"scene_path": "res://scenes/weapons/bow_koh.tscn",
		"arrow_scene": "res://scenes/weapons/arrow_projectile.tscn",
		"bone_attachment": "LeftHand",
		"color": Color(0.8, 0.5, 1.0),
		"trail_color": Color(0.85, 0.45, 1.0),
		"particle_color": Color(0.9, 0.55, 1.0),
		"bow_sounds": {
			"draw": "res://assets/audio/bow/bow_loading.mp3",
			"release": "res://assets/audio/bow/arrow_release.mp3",
			"hit": "res://assets/audio/sword_hit.wav"
		},
	},
	{
		"id": "hcl_gun",
		"type": "gun",
		"name": "Acid Mist Musket",
		"formula": "HCl",
		"elements": ["H", "Cl"],
		"chem_class": "acid",
		"status_effect": "acid",
		"status_duration": 6.0,
		"status_dps": 5.0,
		"description": "Senapan kabut asam yang mengikis pertahanan dan memicu korosi.",
		"scene_path": "res://scenes/weapons/gun_hcl.tscn",
		"projectile_scene": "res://scenes/weapons/acid_projectile.tscn",
		"bone_attachment": "RightHand",
		"color": Color(0.2, 1.0, 0.4),
		"trail_color": Color(0.25, 1.0, 0.35),
		"particle_color": Color(0.35, 1.0, 0.45),
		"gun_sounds": {
			"shoot": "res://assets/audio/water_sword/charged-slash.mp3",
			"charged": "res://assets/audio/water_sword/charged-up-sword-slash.mp3",
			"reload": "res://assets/audio/bow/bow_loading.mp3",
			"hit": "res://assets/audio/sword_hit.wav"
		},
	},
	{
		"id": "mgo_hammer",
		"type": "hammer",
		"name": "Magnesium Warhammer",
		"formula": "MgO",
		"elements": ["Mg", "O"],
		"chem_class": "oxide",
		"status_effect": "brittle",
		"status_duration": 5.0,
		"status_dps": 0.0,
		"description": "Palu magnesium oksida yang membuat target rapuh terhadap hantaman.",
		"scene_path": "res://scenes/weapons/hammer_mgo.tscn",
		"color": Color(1.0, 0.6, 0.2),
		"trail_color": Color(1.0, 0.6, 0.15),
		"particle_color": Color(1.0, 0.75, 0.2),
		"sounds": [
			"res://assets/audio/sword_swing3.wav",
			"res://assets/audio/water_sword/charged-up-sword-slash.mp3",
			"res://assets/audio/sword_swing3.wav",
			"res://assets/audio/water_sword/charged-slash.mp3",
		],
		"sound_speeds": [0.75, 0.8, 0.7, 0.85],
	},
	{
		"id": "naoh_spear",
		"type": "spear",
		"name": "Caustic Spear",
		"formula": "NaOH",
		"elements": ["Na", "O", "H"],
		"chem_class": "base",
		"status_effect": "alkali",
		"status_duration": 6.0,
		"status_dps": 0.0,
		"description": "Tombak basa kaustik yang melemahkan daya serang musuh.",
		"scene_path": "res://scenes/weapons/spear_naoh.tscn",
		"color": Color(1.0, 0.85, 0.3),
		"trail_color": Color(1.0, 0.88, 0.25),
		"particle_color": Color(1.0, 0.95, 0.4),
		"sounds": [
			"res://assets/audio/spear/naoh/spear-thrust1-naoh.mp3",
			"res://assets/audio/spear/naoh/spear-thrust2-naoh.mp3",
			"res://assets/audio/spear/naoh/spear-sweep-naoh.mp3",
			"res://assets/audio/spear/naoh/spear-pierce-naoh.mp3",
		],
		"sound_speeds": [1.0, 1.0, 1.0, 1.0],
	},
	{
		"id": "c10h8_sword",
		"type": "sword",
		"name": "Naphtha Blade",
		"formula": "C₁₀H₈",
		"elements": ["C", "H"],
		"chem_class": "fire",
		"status_effect": "burn",
		"status_duration": 4.0,
		"status_dps": 6.0,
		"description": "Pedang naftalena yang menyulut api bakar berkelanjutan pada musuh.",
		"scene_path": "res://scenes/weapons/sword_c10h8.tscn",
		"color": Color(1.0, 0.3, 0.3),
		"trail_color": Color(1.0, 0.25, 0.2),
		"particle_color": Color(1.0, 0.4, 0.15),
		"sounds": [
			"res://assets/audio/water_sword/sword-slash.mp3",
			"res://assets/audio/water_sword/charged-slash.mp3",
			"res://assets/audio/sword_swing3.wav",
			"res://assets/audio/water_sword/charged-up-sword-slash.mp3",
		],
		"sound_speeds": [1.2, 1.1, 1.15, 1.0],
	},
	{
		"id": "c3h8_hammer",
		"type": "hammer",
		"name": "Combustion Warhammer",
		"formula": "C₃H₈",
		"elements": ["C", "H"],
		"chem_class": "combustion",
		"status_effect": "burn",
		"status_duration": 4.0,
		"status_dps": 5.0,
		"description": "Palu propana pembakaran yang meledakkan target yang sudah terbakar.",
		"scene_path": "res://scenes/weapons/hammer_c3h8.tscn",
		"color": Color(1.0, 0.45, 0.1),
		"trail_color": Color(1.0, 0.45, 0.1),
		"particle_color": Color(1.0, 0.55, 0.15),
		"sounds": [
			"res://assets/audio/sword_swing3.wav",
			"res://assets/audio/water_sword/charged-slash.mp3",
			"res://assets/audio/sword_swing3.wav",
			"res://assets/audio/water_sword/charged-up-sword-slash.mp3",
		],
		"sound_speeds": [0.7, 0.75, 0.7, 0.8],
	},
	{
		"id": "cif3_spear",
		"type": "spear",
		"name": "Fluorine Spear",
		"formula": "ClF₃",
		"elements": ["Cl", "F"],
		"chem_class": "oxidizer",
		"status_effect": "burn",
		"status_duration": 4.0,
		"status_dps": 8.0,
		"description": "Tombak oksidator hiper-reaktif yang menembus seluruh ketahanan elemen.",
		"scene_path": "res://scenes/weapons/spear_cif3.tscn",
		"color": Color(0.2, 0.9, 0.8),
		"trail_color": Color(0.15, 0.95, 0.85),
		"particle_color": Color(0.25, 1.0, 0.9),
		"sounds": [
			"res://assets/audio/spear/naoh/spear-thrust1-naoh.mp3",
			"res://assets/audio/spear/naoh/spear-thrust2-naoh.mp3",
			"res://assets/audio/spear/naoh/spear-sweep-naoh.mp3",
			"res://assets/audio/spear/naoh/spear-pierce-naoh.mp3",
		],
		"sound_speeds": [2.3, 1.6, 2.4, 1.4],
	},
]

# Indeks elemen mengikuti enum GolemEnemy.Element: 0=EARTH, 1=ICE, 2=LAVA, 3=LIGHTNING, 4=WIND
const ELEMENT_MATCHUPS: Dictionary = {
	"water": {2: 1.6, 3: 1.35, 1: 0.75},
	"fire": {1: 1.6, 4: 1.35, 2: 0.7},
	"combustion": {1: 1.6, 4: 1.35, 2: 0.7},
	"acid": {0: 1.6, 1: 1.25},
	"base": {0: 1.35, 2: 1.25, 1: 1.2},
	"oxide": {3: 1.45, 0: 1.35},
	"oxidizer": {0: 1.4, 1: 1.4, 3: 1.4, 4: 1.4, 2: 1.15},
}

const STATUS_DISPLAY: Dictionary = {
	"wet": {"label": "BASAH", "color": Color(0.3, 0.82, 1.0)},
	"burn": {"label": "TERBAKAR", "color": Color(1.0, 0.42, 0.15)},
	"acid": {"label": "KOROSI", "color": Color(0.35, 1.0, 0.45)},
	"alkali": {"label": "KAUSTIK", "color": Color(1.0, 0.85, 0.35)},
	"brittle": {"label": "RAPUH", "color": Color(1.0, 0.65, 0.3)},
}

# Reaksi berantai antar-senyawa: [status_primer, kelas_masuk]
const CHAIN_REACTIONS: Array[Dictionary] = [
	{"primer": "acid", "incoming": "base", "name": "NETRALISASI!", "bonus": 45.0, "mult": 1.0, "aoe": 3.5, "stagger": true, "keep_status": "", "color": Color(0.4, 1.0, 0.55)},
	{"primer": "alkali", "incoming": "acid", "name": "NETRALISASI!", "bonus": 45.0, "mult": 1.0, "aoe": 3.5, "stagger": true, "keep_status": "", "color": Color(0.4, 1.0, 0.55)},
	{"primer": "wet", "incoming": "fire", "name": "UAP TERMAL!", "bonus": 38.0, "mult": 1.35, "aoe": 0.0, "stagger": false, "keep_status": "", "color": Color(0.7, 0.92, 1.0)},
	{"primer": "wet", "incoming": "combustion", "name": "UAP TERMAL!", "bonus": 38.0, "mult": 1.35, "aoe": 0.0, "stagger": false, "keep_status": "", "color": Color(0.7, 0.92, 1.0)},
	{"primer": "burn", "incoming": "water", "name": "UAP TERMAL!", "bonus": 38.0, "mult": 1.35, "aoe": 0.0, "stagger": false, "keep_status": "", "color": Color(0.7, 0.92, 1.0)},
	{"primer": "wet", "incoming": "oxide", "name": "HIDROLISIS!", "bonus": 40.0, "mult": 1.0, "aoe": 0.0, "stagger": true, "keep_status": "", "color": Color(0.35, 0.95, 0.9)},
	{"primer": "wet", "incoming": "oxidizer", "name": "HIDROLISIS!", "bonus": 40.0, "mult": 1.0, "aoe": 0.0, "stagger": true, "keep_status": "", "color": Color(0.35, 0.95, 0.9)},
	{"primer": "brittle", "incoming": "water", "name": "HIDROLISIS!", "bonus": 40.0, "mult": 1.0, "aoe": 0.0, "stagger": true, "keep_status": "", "color": Color(0.35, 0.95, 0.9)},
	{"primer": "burn", "incoming": "combustion", "name": "DETONASI!", "bonus": 35.0, "mult": 1.0, "aoe": 3.5, "stagger": false, "keep_status": "", "color": Color(1.0, 0.52, 0.15)},
	{"primer": "burn", "incoming": "oxidizer", "name": "DETONASI!", "bonus": 35.0, "mult": 1.0, "aoe": 3.5, "stagger": false, "keep_status": "", "color": Color(1.0, 0.52, 0.15)},
	{"primer": "acid", "incoming": "oxidizer", "name": "GAS KOROSIF!", "bonus": 32.0, "mult": 1.0, "aoe": 0.0, "stagger": false, "keep_status": "acid", "color": Color(0.65, 1.0, 0.3)},
]

func get_weapon_by_id(weapon_id: String) -> Dictionary:
	if weapon_id.is_empty():
		return {}
	for w in WEAPONS:
		if w["id"] == weapon_id:
			return w
	return {}

func get_weapon_data(weapon_id: String = "") -> Dictionary:
	var target_id := weapon_id
	if target_id.is_empty():
		if active_slot >= 0 and active_slot < loadout_weapons.size() and not loadout_weapons[active_slot].is_empty():
			target_id = loadout_weapons[active_slot]
		else:
			target_id = selected_weapon_id
	var found := get_weapon_by_id(target_id)
	return found if not found.is_empty() else WEAPONS[0]

func set_loadout(slot0_id: String, slot1_id: String = "") -> void:
	loadout_weapons.assign([slot0_id, slot1_id])
	active_slot = 0
	selected_weapon_id = slot0_id

func get_slot_weapon_id(slot_idx: int) -> String:
	if slot_idx >= 0 and slot_idx < loadout_weapons.size():
		return loadout_weapons[slot_idx]
	return ""

func switch_slot(slot_idx: int) -> bool:
	if slot_idx < 0 or slot_idx >= loadout_weapons.size() or slot_idx == active_slot:
		return false
	if loadout_weapons[slot_idx].is_empty():
		return false
	active_slot = slot_idx
	selected_weapon_id = loadout_weapons[active_slot]
	return true

func evaluate_hit(weapon_data: Dictionary, golem_element: int, current_status: String) -> Dictionary:
	var chem_class: String = weapon_data.get("chem_class", "")
	var matchups: Dictionary = ELEMENT_MATCHUPS.get(chem_class, {})
	var mult: float = float(matchups.get(golem_element, 1.0))

	var eff_tag := ""
	if mult >= 1.25:
		eff_tag = "EFEKTIF!"
	elif mult <= 0.85:
		eff_tag = "TAHAN"

	var result := {
		"multiplier": mult,
		"effectiveness_tag": eff_tag,
		"reaction_name": "",
		"reaction_bonus": 0.0,
		"reaction_aoe": 0.0,
		"reaction_stagger": false,
		"reaction_color": weapon_data.get("color", Color.WHITE),
		"apply_status": weapon_data.get("status_effect", ""),
		"status_duration": float(weapon_data.get("status_duration", 0.0)),
		"status_dps": float(weapon_data.get("status_dps", 0.0)),
		"consumed_status": false,
	}

	if not current_status.is_empty() and not chem_class.is_empty():
		for rx in CHAIN_REACTIONS:
			if rx["primer"] == current_status and rx["incoming"] == chem_class:
				result["reaction_name"] = rx["name"]
				result["reaction_bonus"] = float(rx["bonus"])
				result["multiplier"] = mult * float(rx["mult"])
				result["reaction_aoe"] = float(rx["aoe"])
				result["reaction_stagger"] = bool(rx["stagger"])
				result["reaction_color"] = rx["color"]
				result["consumed_status"] = true
				result["apply_status"] = rx["keep_status"]
				if rx["keep_status"] == "":
					result["status_duration"] = 0.0
					result["status_dps"] = 0.0
				break

	return result


const CAMPAIGN_STAGES: Array[Dictionary] = [
	{
		"id": "stage_1",
		"stage_number": 1,
		"title": "Gerbang Lembah",
		"location": "Jembatan Lembah Awal",
		"map_uv": Vector2(0.408, 0.688),
		"enemy_nodes": ["GolemEarth"],
		"enemy_summary": "1x Golem Tanah",
		"hp_scale": 0.85,
		"damage_scale": 0.90,
		"unlock_elements": ["Na"],
		"reward_label": "Unsur Na (Natrium - Tombak NaOH)",
		"chemistry_hint": "Golem Tanah peka terhadap MgO, Asam, dan Basa. Latih kombo serta [RMB] Parry.",
	},
	{
		"id": "stage_2",
		"stage_number": 2,
		"title": "Lembah Kristal",
		"location": "Reruntuhan Kristal Aether",
		"map_uv": Vector2(0.342, 0.492),
		"enemy_nodes": ["GolemIce"],
		"enemy_summary": "1x Golem Es",
		"hp_scale": 0.95,
		"damage_scale": 0.95,
		"unlock_elements": ["Cl"],
		"reward_label": "Unsur Cl (Klorin - Musket HCl)",
		"chemistry_hint": "Es lemah terhadap Api/Pembakaran (C₁₀H₈, C₃H₈), tetapi menahan Air (H₂O).",
	},
	{
		"id": "stage_3",
		"stage_number": 3,
		"title": "Belokan Senja",
		"location": "Padang Pohon Kuning",
		"map_uv": Vector2(0.525, 0.778),
		"enemy_nodes": ["GolemWind", "GolemEarth"],
		"enemy_summary": "Golem Angin + Golem Tanah",
		"hp_scale": 0.95,
		"damage_scale": 0.95,
		"unlock_elements": ["K"],
		"reward_label": "Unsur K (Kalium - Busur KOH)",
		"chemistry_hint": "Manfaatkan 2 slot senjata ([Q]): HCl Korosi lalu NaOH memicu ledakan Netralisasi!",
	},
	{
		"id": "stage_4",
		"stage_number": 4,
		"title": "Jurang Belerang",
		"location": "Ngarai Batu Timur",
		"map_uv": Vector2(0.690, 0.730),
		"enemy_nodes": ["GolemLava", "GolemIce"],
		"enemy_summary": "Golem Lava + Golem Es",
		"hp_scale": 1.0,
		"damage_scale": 1.0,
		"unlock_elements": ["F"],
		"reward_label": "Unsur F (Fluorin - Tombak ClF₃)",
		"chemistry_hint": "Padukan H₂O untuk membasahi Lava dan Api untuk Es, atau picu reaksi Uap Termal.",
	},
	{
		"id": "stage_5",
		"stage_number": 5,
		"title": "Tebing Badai",
		"location": "Jalur Tebing Tengah",
		"map_uv": Vector2(0.730, 0.595),
		"enemy_nodes": ["GolemLightning", "GolemWind"],
		"enemy_summary": "Golem Petir + Golem Angin",
		"hp_scale": 1.10,
		"damage_scale": 1.05,
		"unlock_elements": [],
		"reward_label": "Akses Puncak Kastil (Stage 6)",
		"chemistry_hint": "ClF₃ menembus semua ketahanan elemen, sedangkan MgO sangat efektif pada Petir.",
	},
	{
		"id": "stage_6",
		"stage_number": 6,
		"title": "Puncak Kastil Reactoria",
		"location": "Benteng Utama Reactoria",
		"map_uv": Vector2(0.715, 0.352),
		"enemy_nodes": ["GolemEarth", "GolemIce", "GolemWind", "GolemLava", "GolemLightning"],
		"enemy_summary": "5 Golem Elemen (Pertarungan Puncak)",
		"hp_scale": 1.15,
		"damage_scale": 1.10,
		"unlock_elements": [],
		"reward_label": "Penakluk Benteng Reactoria",
		"chemistry_hint": "Kunci target dengan [MMB/X] dan manfaatkan reaksi berantai AoE (Netralisasi / Detonasi).",
	},
]


func is_campaign_mode() -> bool:
	return current_stage_index >= 0 and current_stage_index < CAMPAIGN_STAGES.size()


func get_current_stage() -> Dictionary:
	if is_campaign_mode():
		return CAMPAIGN_STAGES[current_stage_index]
	return {}


func is_stage_unlocked(idx: int) -> bool:
	return idx >= 0 and idx < CAMPAIGN_STAGES.size() and idx <= highest_unlocked_stage


func is_stage_cleared(idx: int) -> bool:
	if idx < 0 or idx >= CAMPAIGN_STAGES.size():
		return false
	return bool(cleared_stages.get(CAMPAIGN_STAGES[idx]["id"], false))


func is_element_unlocked(symbol: String) -> bool:
	if not is_campaign_mode():
		return true
	return unlocked_elements.has(symbol)


func is_weapon_unlocked(weapon_data: Dictionary) -> bool:
	if weapon_data.is_empty():
		return false
	if not is_campaign_mode():
		return true
	for el: String in weapon_data.get("elements", []):
		if not unlocked_elements.has(el):
			return false
	return true


func sanitize_loadout_for_unlocks() -> void:
	if not is_campaign_mode():
		return
	if loadout_weapons.size() < 2:
		loadout_weapons.assign(["h2o_sword", ""])
	for i in 2:
		var wid := loadout_weapons[i]
		if not wid.is_empty() and not is_weapon_unlocked(get_weapon_by_id(wid)):
			loadout_weapons[i] = ""
	if loadout_weapons[0].is_empty() and not loadout_weapons[1].is_empty():
		loadout_weapons[0] = loadout_weapons[1]
		loadout_weapons[1] = ""
	if loadout_weapons[0].is_empty():
		loadout_weapons[0] = "h2o_sword"
	if active_slot == 1 and loadout_weapons[1].is_empty():
		active_slot = 0
	selected_weapon_id = loadout_weapons[active_slot]


func complete_current_stage(clear_time_sec: float) -> Dictionary:
	if not is_campaign_mode():
		return {"campaign_mode": false}

	var stage := CAMPAIGN_STAGES[current_stage_index]
	var stage_id: String = stage["id"]
	cleared_stages[stage_id] = true

	var clean_time := maxf(0.1, clear_time_sec)
	var prev_best := float(stage_best_times.get(stage_id, -1.0))
	var is_new_best := prev_best < 0.0 or clean_time < prev_best
	if is_new_best:
		stage_best_times[stage_id] = clean_time

	var next_idx := current_stage_index + 1
	var newly_unlocked_stage := -1
	if next_idx < CAMPAIGN_STAGES.size() and next_idx > highest_unlocked_stage:
		highest_unlocked_stage = next_idx
		newly_unlocked_stage = next_idx
		last_unlocked_stage_for_anim = newly_unlocked_stage

	var newly_unlocked_elements: Array[String] = []
	for el: String in stage.get("unlock_elements", []):
		if not unlocked_elements.has(el):
			unlocked_elements.append(el)
			newly_unlocked_elements.append(el)

	save_campaign_progress()
	return {
		"campaign_mode": true,
		"stage": stage,
		"is_new_best": is_new_best,
		"best_time": float(stage_best_times[stage_id]),
		"newly_unlocked_stage_index": newly_unlocked_stage,
		"newly_unlocked_elements": newly_unlocked_elements,
		"has_next_stage": next_idx < CAMPAIGN_STAGES.size(),
	}


func _reset_progress_memory() -> void:
	highest_unlocked_stage = 0
	cleared_stages.clear()
	stage_best_times.clear()
	unlocked_elements.assign(STARTER_ELEMENTS)


func reset_campaign_progress() -> void:
	_reset_progress_memory()
	if current_stage_index >= 0:
		current_stage_index = 0
	sanitize_loadout_for_unlocks()
	save_campaign_progress()


func save_campaign_progress() -> void:
	if not persistence_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("campaign", "highest_unlocked_stage", highest_unlocked_stage)
	cfg.set_value("campaign", "cleared_stages", cleared_stages.duplicate())
	cfg.set_value("campaign", "stage_best_times", stage_best_times.duplicate())
	cfg.set_value("campaign", "unlocked_elements", unlocked_elements.duplicate())
	cfg.save(save_path)


func load_campaign_progress() -> void:
	_reset_progress_memory()
	if not persistence_enabled or not FileAccess.file_exists(save_path):
		return
	var cfg := ConfigFile.new()
	if cfg.load(save_path) != OK:
		return
	highest_unlocked_stage = clampi(int(cfg.get_value("campaign", "highest_unlocked_stage", 0)), 0, CAMPAIGN_STAGES.size() - 1)
	var loaded_cleared = cfg.get_value("campaign", "cleared_stages", {})
	if loaded_cleared is Dictionary:
		cleared_stages = loaded_cleared.duplicate()
	var loaded_times = cfg.get_value("campaign", "stage_best_times", {})
	if loaded_times is Dictionary:
		stage_best_times = loaded_times.duplicate()
	var loaded_els = cfg.get_value("campaign", "unlocked_elements", STARTER_ELEMENTS)
	if loaded_els is Array:
		for el in loaded_els:
			var sym := str(el)
			if not sym.is_empty() and not unlocked_elements.has(sym):
				unlocked_elements.append(sym)
	sanitize_loadout_for_unlocks()


# ---------- Helper UI & Efek Bersama ----------

func attach_ui_sfx(host: Node) -> Array[AudioStreamPlayer]:
	var hover := AudioStreamPlayer.new()
	hover.stream = SFX_HOVER
	host.add_child(hover)
	var click := AudioStreamPlayer.new()
	click.stream = SFX_CLICK
	host.add_child(click)
	return [hover, click]


func connect_shader_button(btn: Button, frame: ColorRect, hover_sfx: AudioStreamPlayer = null) -> void:
	btn.mouse_entered.connect(func():
		if not btn.disabled:
			if hover_sfx:
				hover_sfx.play()
			_animate_button_hover(frame, 1.0)
	)
	btn.mouse_exited.connect(func():
		if not btn.has_focus():
			_animate_button_hover(frame, 0.0)
	)
	btn.focus_entered.connect(func():
		if not btn.disabled:
			_animate_button_hover(frame, 1.0)
	)
	btn.focus_exited.connect(func():
		if not btn.is_hovered():
			_animate_button_hover(frame, 0.0)
	)


func _animate_button_hover(frame: ColorRect, target: float) -> void:
	if not is_instance_valid(frame):
		return
	if frame.has_meta("_hover_tw"):
		var prev_tw = frame.get_meta("_hover_tw")
		if prev_tw is Tween and prev_tw.is_running():
			prev_tw.kill()
	var mat := frame.material as ShaderMaterial
	if mat == null:
		return
	var raw_hover = mat.get_shader_parameter("hover")
	var current := float(raw_hover) if raw_hover != null else 0.0
	var dur := 0.14 if target > 0.5 else 0.2
	var t := frame.create_tween()
	t.tween_method(func(v: float): mat.set_shader_parameter("hover", v), current, target, dur)
	frame.set_meta("_hover_tw", t)


func is_transitioning() -> bool:
	return _is_transitioning


func on_next_reveal(host: Node, callback: Callable) -> void:
	if not _is_transitioning or _is_revealing:
		callback.call()
		return
	transition_revealing.connect(func():
		if is_instance_valid(host) and host.is_inside_tree():
			callback.call()
	, CONNECT_ONE_SHOT)


func _play_transition_sfx(style: String) -> void:
	if _trans_sfx == null or not is_instance_valid(_trans_sfx):
		_trans_sfx = AudioStreamPlayer.new()
		_trans_sfx.name = "TransitionSFXPlayer"
		_trans_sfx.bus = "Master"
		_trans_sfx.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_trans_sfx)
	if style == "portal":
		_trans_sfx.stream = SFX_TRANS_PORTAL
		_trans_sfx.pitch_scale = 1.15
		_trans_sfx.volume_db = -14.0
	elif style == "wipe":
		_trans_sfx.stream = SFX_TRANS_WIPE
		_trans_sfx.pitch_scale = 0.88
		_trans_sfx.volume_db = -16.0
	else:
		_trans_sfx.stream = SFX_TRANS_WIPE
		_trans_sfx.pitch_scale = 0.72
		_trans_sfx.volume_db = -20.0
	_trans_sfx.play()


func consume_last_unlocked_stage_anim() -> int:
	var idx := last_unlocked_stage_for_anim
	last_unlocked_stage_for_anim = -1
	return idx


func ensure_menu_bgm_playing() -> void:
	if _menu_bgm == null or not is_instance_valid(_menu_bgm):
		_menu_bgm = AudioStreamPlayer.new()
		_menu_bgm.name = "MenuBGMPlayer"
		_menu_bgm.bus = "Master"
		_menu_bgm.process_mode = Node.PROCESS_MODE_ALWAYS
		var stream_copy := MENU_BGM.duplicate()
		if stream_copy is AudioStreamMP3:
			stream_copy.loop = true
		_menu_bgm.stream = stream_copy
		add_child(_menu_bgm)

	if _bgm_tween and _bgm_tween.is_running():
		_bgm_tween.kill()

	if not _menu_bgm.playing:
		_menu_bgm.volume_db = -18.0
		_menu_bgm.play()
		_bgm_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_bgm_tween.tween_property(_menu_bgm, "volume_db", 0.0, 0.45).set_ease(Tween.EASE_OUT)
	elif _menu_bgm.volume_db < -1.0:
		_bgm_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_bgm_tween.tween_property(_menu_bgm, "volume_db", 0.0, 0.30).set_ease(Tween.EASE_OUT)


func fade_out_menu_bgm(duration: float = 0.35) -> void:
	if _menu_bgm == null or not is_instance_valid(_menu_bgm) or not _menu_bgm.playing:
		return
	if _bgm_tween and _bgm_tween.is_running():
		_bgm_tween.kill()
	_bgm_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_bgm_tween.tween_property(_menu_bgm, "volume_db", -30.0, maxf(0.1, duration)).set_ease(Tween.EASE_IN)
	_bgm_tween.tween_callback(func():
		if is_instance_valid(_menu_bgm):
			_menu_bgm.stop()
	)


func _ensure_transition_overlay() -> void:
	if _transition_layer != null and is_instance_valid(_transition_layer):
		return
	_transition_layer = CanvasLayer.new()
	_transition_layer.name = "SceneTransitionLayer"
	_transition_layer.layer = 128
	_transition_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_transition_layer.visible = false
	add_child(_transition_layer)

	_transition_rect = ColorRect.new()
	_transition_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = TRANSITION_SHADER
	mat.set_shader_parameter("bg_color", Color(0.078, 0.078, 0.11, 1.0))
	mat.set_shader_parameter("edge_color", Color(0.40, 0.72, 0.65, 1.0))
	mat.set_shader_parameter("progress", 0.0)
	mat.set_shader_parameter("mode", 0)
	_transition_rect.material = mat
	_transition_layer.add_child(_transition_rect)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_layer.add_child(center)

	_banner_box = VBoxContainer.new()
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_box.modulate.a = 0.0
	_banner_box.add_theme_constant_override("separation", 6)
	center.add_child(_banner_box)

	_banner_title = Label.new()
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_title.add_theme_font_override("font", UI_FONT_BOLD)
	_banner_title.add_theme_font_size_override("font_size", 28)
	_banner_title.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85, 1.0))
	_banner_box.add_child(_banner_title)

	_banner_sub = Label.new()
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.add_theme_font_override("font", UI_FONT_MEDIUM)
	_banner_sub.add_theme_font_size_override("font_size", 15)
	_banner_sub.add_theme_color_override("font_color", Color(0.40, 0.72, 0.65, 1.0))
	_banner_box.add_child(_banner_sub)


func fade_to_scene(screen: CanvasItem, scene_path: String, duration: float = 0.44, style: String = "fade", banner_title: String = "", banner_subtitle: String = "") -> void:
	if _is_transitioning:
		return
	if screen and is_instance_valid(screen):
		screen.set_process_input(false)
	if scene_path == "res://scenes/main.tscn":
		fade_out_menu_bgm(duration * 0.90)
	_run_transition_sequence(func(): get_tree().change_scene_to_file(scene_path), style, duration, banner_title, banner_subtitle)


func reload_scene_with_transition(duration: float = 0.38, style: String = "fade", banner_title: String = "", banner_subtitle: String = "") -> void:
	if _is_transitioning:
		return
	_run_transition_sequence(func(): get_tree().reload_current_scene(), style, duration, banner_title, banner_subtitle)


func _run_transition_sequence(swap_cb: Callable, style: String, duration: float, banner_title: String, banner_subtitle: String) -> void:
	_is_transitioning = true
	_is_revealing = false
	_ensure_transition_overlay()
	_play_transition_sfx(style)

	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp else Vector2(1280.0, 720.0)
	var mat := _transition_rect.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("mode", int(STYLE_MODES.get(style, 0)))
		mat.set_shader_parameter("edge_color", STYLE_EDGE_COLORS.get(style, Color(0.55, 0.50, 0.40, 0.80)))
		mat.set_shader_parameter("aspect", vp_size.x / maxf(1.0, vp_size.y))
		mat.set_shader_parameter("progress", 0.0)

	var has_banner := not banner_title.is_empty()
	_banner_title.text = banner_title
	_banner_sub.text = banner_subtitle
	_banner_sub.visible = not banner_subtitle.is_empty()
	_banner_box.modulate.a = 0.0
	_banner_box.visible = has_banner

	_transition_layer.visible = true
	_transition_rect.mouse_filter = Control.MOUSE_FILTER_STOP

	var close_dur := clampf(duration * 0.80, 0.24, 0.46)
	var tw_close := _transition_layer.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	if mat:
		tw_close.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 0.0, 1.0, close_dur).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	if has_banner:
		tw_close.tween_property(_banner_box, "modulate:a", 1.0, close_dur * 0.65).set_delay(close_dur * 0.30).set_ease(Tween.EASE_OUT)
	await tw_close.finished

	if not is_inside_tree():
		_finish_transition_cleanup()
		return

	if has_banner:
		await get_tree().create_timer(0.24, true).timeout
	else:
		await get_tree().process_frame

	if not is_inside_tree():
		_finish_transition_cleanup()
		return

	get_tree().paused = false
	swap_cb.call()
	await get_tree().process_frame
	if is_inside_tree():
		await get_tree().process_frame

	if not is_inside_tree():
		_finish_transition_cleanup()
		return

	_is_revealing = true
	transition_revealing.emit()

	var open_dur := clampf(duration * 0.96, 0.30, 0.54)
	var tw_open := _transition_layer.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	if has_banner:
		tw_open.tween_property(_banner_box, "modulate:a", 0.0, open_dur * 0.45).set_ease(Tween.EASE_IN)
	if mat:
		tw_open.tween_method(func(v: float): mat.set_shader_parameter("progress", v), 1.0, 0.0, open_dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	tw_open.tween_callback(func():
		if is_instance_valid(_transition_rect):
			_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	).set_delay(open_dur * 0.45)
	await tw_open.finished
	_finish_transition_cleanup()


func _finish_transition_cleanup() -> void:
	if is_instance_valid(_transition_rect):
		_transition_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(_banner_box):
		_banner_box.modulate.a = 0.0
	if is_instance_valid(_transition_layer):
		_transition_layer.visible = false
	_is_revealing = false
	_is_transitioning = false


func format_time(secs: float) -> String:
	var total := int(maxf(0.0, secs))
	return "%02d:%02d" % [total / 60, total % 60]


func spawn_spark_burst(parent_node: Node, pos: Vector3, col: Color, amount: int = 14, lifetime: float = 0.35, radius: float = 0.04, speed_min: float = 2.0, speed_max: float = 5.0, gravity_y: float = -4.0, spread: float = 180.0, explosiveness: float = 0.95, emission_energy: float = 3.0, free_delay: float = 0.4) -> CPUParticles3D:
	if not parent_node:
		return null
	var spark := CPUParticles3D.new()
	parent_node.add_child(spark)
	spark.global_position = pos
	spark.emitting = true
	spark.one_shot = true
	spark.explosiveness = explosiveness
	spark.lifetime = lifetime
	spark.amount = amount
	spark.spread = spread
	spark.gravity = Vector3(0, gravity_y, 0)
	spark.initial_velocity_min = speed_min
	spark.initial_velocity_max = speed_max

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = emission_energy

	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.material = mat
	spark.mesh = sphere

	var tree := parent_node.get_tree()
	if tree:
		tree.create_timer(free_delay, false).timeout.connect(spark.queue_free)
	else:
		spark.queue_free()
	return spark


func play_sfx_3d(parent_node: Node, stream: AudioStream, pos: Vector3, pitch: float = 1.0, vol_db: float = 0.0, max_dist: float = 0.0) -> AudioStreamPlayer3D:
	if not stream or not parent_node or not parent_node.is_inside_tree():
		return null
	var sfx := AudioStreamPlayer3D.new()
	sfx.stream = stream
	sfx.bus = "Master"
	sfx.pitch_scale = pitch
	sfx.volume_db = vol_db
	if max_dist > 0.0:
		sfx.max_distance = max_dist
	parent_node.add_child(sfx)
	sfx.global_position = pos
	sfx.play()
	sfx.finished.connect(sfx.queue_free)
	return sfx
