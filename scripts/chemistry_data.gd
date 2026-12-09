class_name ChemistryData
extends RefCounted
## Basis data statis senjata kimia, kecocokan elemen, reaksi berantai, dan definisi stage Campaign.

const STARTER_ELEMENTS: Array[String] = ["H", "O", "Mg", "C"]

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
			"draw": "res://assets/audio/bow/bow_loading.MP3",
			"release": "res://assets/audio/bow/arrow_release.MP3",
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
			"shoot": "res://assets/audio/gun/gun-hcl-shoot.mp3",
			"charged": "res://assets/audio/gun/gun-hcl-shoot.mp3",
			"reload": "res://assets/audio/gun/gun-hcl-reload.mp3",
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
			"res://assets/audio/hammer/hammer-mgo.mp3",
			"res://assets/audio/hammer/hammer-mgo.mp3",
			"res://assets/audio/hammer/hammer-mgo-heavy.mp3",
			"res://assets/audio/hammer/hammer-mgo-heavy.mp3",
		],
		"sound_speeds": [1.05, 0.95, 1.0, 0.9],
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
			"res://assets/audio/hammer/hammer-mgo.mp3",
			"res://assets/audio/hammer/hammer-mgo.mp3",
			"res://assets/audio/hammer/hammer-mgo-heavy.mp3",
			"res://assets/audio/hammer/hammer-mgo-heavy.mp3",
		],
		"sound_speeds": [0.9, 0.85, 0.85, 0.8],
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
			"res://assets/audio/spear/spear-thrust1.mp3",
			"res://assets/audio/spear/spear-thrust2.mp3",
			"res://assets/audio/spear/spear-sweep.mp3",
			"res://assets/audio/spear/spear-pierce.mp3",
		],
		"sound_speeds": [1.1, 1.05, 1.15, 1.0],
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

static var _weapon_index: Dictionary = {}


static func get_weapon_by_id(weapon_id: String) -> Dictionary:
	if weapon_id.is_empty():
		return {}
	if _weapon_index.is_empty():
		for w in WEAPONS:
			_weapon_index[w["id"]] = w
	return _weapon_index.get(weapon_id, {})


static func evaluate_hit(weapon_data: Dictionary, golem_element: int, current_status: String) -> Dictionary:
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

