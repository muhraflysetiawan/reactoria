class_name AchievementData
extends RefCounted
## Basis data statis 16 Achievement Reactoria (Campaign, Alkimia, Reaksi Kimia, Pertarungan, Tantangan & Rahasia).

const ChemistryDataRef := preload("res://scripts/chemistry_data.gd")

const ACHIEVEMENTS: Array[Dictionary] = [
	# --- Campaign ---
	{
		"id": "first_spark",
		"title": "Langkah Pertama Alkemis",
		"description": "Taklukkan Stage 1 (Gerbang Lembah) pada mode Campaign.",
		"category": "Campaign",
		"target": 1,
		"color": Color(0.40, 0.72, 0.65),
	},
	{
		"id": "element_collector",
		"title": "Kolektor Tabel Periodik",
		"description": "Buka seluruh 8 unsur kimia dalam mode Campaign.",
		"category": "Campaign",
		"target": 8,
		"color": Color(0.35, 0.85, 0.95),
	},
	{
		"id": "castle_conqueror",
		"title": "Penakluk Benteng Reactoria",
		"description": "Selesaikan Stage 6 (Puncak Kastil Reactoria).",
		"category": "Campaign",
		"target": 1,
		"color": Color(0.95, 0.78, 0.32),
	},
	# --- Alkimia ---
	{
		"id": "alchemist_arsenal",
		"title": "Pandai Besi Alkimia",
		"description": "Racik seluruh 8 senjata kimia di meja alkimia.",
		"category": "Alkimia",
		"target": 8,
		"set_key": "crafted_weapons",
		"color": Color(0.85, 0.55, 1.0),
	},
	{
		"id": "isomer_explorer",
		"title": "Rahasia Isomer Karbon",
		"description": "Pilih kedua senjata isomer dari unsur C + H (C₁₀H₈ dan C₃H₈).",
		"category": "Alkimia",
		"target": 2,
		"set_key": "isomers_seen",
		"color": Color(1.0, 0.45, 0.20),
	},
	{
		"id": "dual_reaction_prep",
		"title": "Ahli Strategi Dua Slot",
		"description": "Bawa 2 senjata yang saling memicu reaksi kimia berantai ke arena.",
		"category": "Alkimia",
		"target": 1,
		"color": Color(0.45, 0.90, 0.78),
	},
	# --- Reaksi Kimia ---
	{
		"id": "chain_initiate",
		"title": "Katalisator Pemula",
		"description": "Picu Reaksi Kimia Berantai pertamamu di arena.",
		"category": "Reaksi",
		"target": 1,
		"stat_key": "reactions",
		"color": Color(0.40, 1.0, 0.55),
	},
	{
		"id": "reaction_scientist",
		"title": "Maestro Reaksi Berantai",
		"description": "Picu seluruh 5 jenis Reaksi Kimia Berantai yang berbeda.",
		"category": "Reaksi",
		"target": 5,
		"set_key": "reaction_types",
		"color": Color(0.35, 0.95, 0.90),
	},
	{
		"id": "explosive_chemist",
		"title": "Ahli Ledakan Reaktif",
		"description": "Picu total 15 kali Reaksi Kimia Berantai.",
		"category": "Reaksi",
		"target": 15,
		"stat_key": "reactions",
		"color": Color(1.0, 0.52, 0.15),
	},
	{
		"id": "silent_corrosion",
		"title": "Kematian Perlahan",
		"description": "Kalahkan Golem menggunakan damage berkelanjutan (Terbakar atau Korosi).",
		"category": "Reaksi",
		"target": 1,
		"color": Color(0.65, 1.0, 0.30),
	},
	# --- Pertarungan ---
	{
		"id": "iron_parry",
		"title": "Tangkisan Sempurna",
		"description": "Berhasil melakukan Parry serangan Golem sebanyak 5 kali.",
		"category": "Pertarungan",
		"target": 5,
		"stat_key": "parries",
		"color": Color(0.45, 0.98, 0.90),
	},
	{
		"id": "phantom_dodge",
		"title": "Bayangan Tak Tersentuh",
		"description": "Hindari serangan Golem tepat pada jendela Dodge sebanyak 5 kali.",
		"category": "Pertarungan",
		"target": 5,
		"stat_key": "dodge_evades",
		"color": Color(0.75, 0.88, 1.0),
	},
	{
		"id": "weakness_exploiter",
		"title": "Pembaca Kelemahan",
		"description": "Hantam Golem dengan kelemahan elemen (EFEKTIF!) sebanyak 20 kali.",
		"category": "Pertarungan",
		"target": 20,
		"stat_key": "effective_hits",
		"color": Color(0.45, 1.0, 0.60),
	},
	# --- Tantangan & Rahasia ---
	{
		"id": "untouchable_victor",
		"title": "Alkemis Tanpa Cela",
		"description": "Menangkan pertarungan arena tanpa menerima serangan satu pun.",
		"category": "Tantangan",
		"target": 1,
		"color": Color(1.0, 0.85, 0.35),
	},
	{
		"id": "blitz_alchemist",
		"title": "Reaksi Kilat",
		"description": "Kalahkan seluruh 5 Golem sekaligus (Stage 6 atau Creative) di bawah 90 detik.",
		"category": "Tantangan",
		"target": 1,
		"color": Color(1.0, 0.72, 0.25),
	},
	{
		"id": "gravity_test",
		"title": "Uji Gravitasi",
		"description": "Terjatuh keluar batas arena untuk pertama kalinya.",
		"category": "Rahasia",
		"target": 1,
		"secret": true,
		"color": Color(0.88, 0.45, 0.55),
	},
]

static var _index: Dictionary = {}


static func get_by_id(ach_id: String) -> Dictionary:
	if ach_id.is_empty():
		return {}
	if _index.is_empty():
		for a in ACHIEVEMENTS:
			_index[a["id"]] = a
	return _index.get(ach_id, {})


static func are_weapons_synergistic(w0_id: String, w1_id: String) -> bool:
	if w0_id.is_empty() or w1_id.is_empty() or w0_id == w1_id:
		return false
	var w0 := ChemistryDataRef.get_weapon_by_id(w0_id)
	var w1 := ChemistryDataRef.get_weapon_by_id(w1_id)
	if w0.is_empty() or w1.is_empty():
		return false
	var st0 := str(w0.get("status_effect", ""))
	var cls0 := str(w0.get("chem_class", ""))
	var st1 := str(w1.get("status_effect", ""))
	var cls1 := str(w1.get("chem_class", ""))
	for rx in ChemistryDataRef.CHAIN_REACTIONS:
		if (rx["primer"] == st0 and rx["incoming"] == cls1) or (rx["primer"] == st1 and rx["incoming"] == cls0):
			return true
	return false

