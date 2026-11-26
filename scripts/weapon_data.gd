extends Node
## Autoload singleton — menyimpan pilihan senjata pemain dan konfigurasi efek masing-masing senjata.

const SAVE_PATH := "user://campaign_save.cfg"
const STARTER_ELEMENTS: Array[String] = ["H", "O", "Mg", "C"]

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
			"res://assets/audio/water_sword/thrust-slash.MP3",
			"res://assets/audio/water_sword/sword-slash.MP3",
			"res://assets/audio/water_sword/charged-slash.MP3",
			"res://assets/audio/water_sword/charged-up-sword-slash.MP3",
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
		# "sounds": [
		# 	"res://assets/audio/sword_swing1.wav",
		# 	"res://assets/audio/sword_swing2.wav",
		# 	"res://assets/audio/sword_swing1.wav",
		# 	"res://assets/audio/sword_swing2.wav",
		# ],
		"sound_speeds": [3, 1, 1.4, 1.7],
		"bow_sounds": {
			"draw": "res://assets/audio/bow/bow_loading.MP3",
			"release": "res://assets/audio/bow/arrow_release.MP3",
			"fly": "",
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
		"sounds": [
			"res://assets/audio/water_sword/thrust-slash.MP3",
			"res://assets/audio/sword_swing2.wav",
			"res://assets/audio/water_sword/charged-slash.MP3",
			"res://assets/audio/sword_swing3.wav",
		],
		"sound_speeds": [2.2, 1.5, 1.3, 1.4],
		"gun_sounds": {
			"shoot": "res://assets/audio/water_sword/charged-slash.MP3",
			"charged": "res://assets/audio/water_sword/charged-up-sword-slash.MP3",
			"reload": "res://assets/audio/bow/bow_loading.MP3",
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
			"res://assets/audio/water_sword/charged-up-sword-slash.MP3",
			"res://assets/audio/sword_swing3.wav",
			"res://assets/audio/water_sword/charged-slash.MP3",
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
			"res://assets/audio/water_sword/thrust-slash.MP3",
			"res://assets/audio/water_sword/thrust-slash.MP3",
			"res://assets/audio/water_sword/sword-slash.MP3",
			"res://assets/audio/water_sword/charged-slash.MP3",
		],
		"sound_speeds": [2.2, 2.4, 1.5, 1.3],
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
			"res://assets/audio/water_sword/sword-slash.MP3",
			"res://assets/audio/water_sword/charged-slash.MP3",
			"res://assets/audio/sword_swing3.wav",
			"res://assets/audio/water_sword/charged-up-sword-slash.MP3",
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
			"res://assets/audio/water_sword/charged-slash.MP3",
			"res://assets/audio/sword_swing3.wav",
			"res://assets/audio/water_sword/charged-up-sword-slash.MP3",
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
			"res://assets/audio/water_sword/thrust-slash.MP3",
			"res://assets/audio/sword_swing1.wav",
			"res://assets/audio/water_sword/thrust-slash.MP3",
			"res://assets/audio/water_sword/charged-slash.MP3",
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

func set_slot_weapon(slot_idx: int, weapon_id: String) -> void:
	if loadout_weapons.size() < 2:
		loadout_weapons.assign([selected_weapon_id, ""])
	if slot_idx < 0 or slot_idx >= loadout_weapons.size():
		return
	loadout_weapons[slot_idx] = weapon_id
	if slot_idx == active_slot and not weapon_id.is_empty():
		selected_weapon_id = weapon_id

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

func swap_active_slot() -> bool:
	var other_slot := 1 if active_slot == 0 else 0
	return switch_slot(other_slot)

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


func get_cleared_stage_count() -> int:
	var count := 0
	for i in CAMPAIGN_STAGES.size():
		if is_stage_cleared(i):
			count += 1
	return count


func get_stage_best_time(idx: int) -> float:
	if idx < 0 or idx >= CAMPAIGN_STAGES.size():
		return -1.0
	return float(stage_best_times.get(CAMPAIGN_STAGES[idx]["id"], -1.0))


func is_element_unlocked(symbol: String) -> bool:
	if not is_campaign_mode():
		return true
	return unlocked_elements.has(symbol)


func get_element_unlock_stage_number(symbol: String) -> int:
	for st in CAMPAIGN_STAGES:
		var unlocks: Array = st.get("unlock_elements", [])
		if unlocks.has(symbol):
			return int(st.get("stage_number", 0))
	return 0


func is_weapon_unlocked(weapon_data: Dictionary) -> bool:
	if weapon_data.is_empty():
		return false
	if not is_campaign_mode():
		return true
	for el: String in weapon_data.get("elements", []):
		if not unlocked_elements.has(el):
			return false
	return true


func get_unlocked_weapon_count() -> int:
	var count := 0
	for w in WEAPONS:
		if is_weapon_unlocked(w):
			count += 1
	return count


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


func unlock_all_for_sandbox() -> void:
	highest_unlocked_stage = CAMPAIGN_STAGES.size() - 1
	for w in WEAPONS:
		for el: String in w.get("elements", []):
			if not unlocked_elements.has(el):
				unlocked_elements.append(el)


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
