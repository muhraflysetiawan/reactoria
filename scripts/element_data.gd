class_name ElementData
extends RefCounted

const DEFAULT_ICON := "res://assets/ui/campaign/elements/hydrogen.svg"

# Metadata mapping unsur/senyawa ke icon SVG dan warna representatif
const ELEMENT_INFO: Dictionary = {
	"H": {
		"name": "Hidrogen (H)",
		"icon": "res://assets/ui/campaign/elements/hydrogen.svg",
		"color": Color(0.35, 0.75, 1.0),
		"desc": "Hidrogen adalah unsur kimia paling ringan dengan nomor atom 1 dan simbol H. Merupakan unsur paling melimpah di alam semesta, penyusun utama bintang termasuk Matahari, serta berperan penting dalam pembentukan air dan berbagai senyawa kimia.",
		"atomic_number": 1,
		"relative_atomic_mass": 1.008,
		"proton": 1,
		"electron": 1,
		"neutron": 0,
		"electron configuration": "1s1",
		"phase": "Gas",
		"melting_point": -259.2,
		"boiling_point": -252.9,
		"density": 0.00008988,
	},
	"O": {
		"name": "Oksigen (O)",
		"icon": "res://assets/ui/campaign/elements/oxygen.svg",
		"color": Color(0.45, 0.85, 0.95),
		"desc": "Oksigen adalah unsur kimia dengan simbol O dan nomor atom 8. Merupakan nonlogam yang sangat reaktif serta oksidator kuat yang mudah membentuk oksida dengan berbagai unsur, dan sangat vital bagi respirasi aerobik.",
		"atomic_number": 8,
		"relative_atomic_mass": 15.999,
		"proton": 8,
		"electron": 8,
		"neutron": 8,
		"electron configuration": "[He] 2s2 2p4",
		"phase": "Gas",
		"melting_point": -218.79,
		"boiling_point": -182.96,
		"density": 0.001429,
	},
	"K": {
		"name": "Kalium (K)",
		"icon": "res://assets/ui/campaign/elements/kalium.svg",
		"color": Color(0.85, 0.6, 1.0),
		"desc": "Kalium adalah unsur kimia dengan simbol K dan nomor atom 19. Berupa logam alkali lunak berwarna putih keperakan yang bereaksi sangat hebat dengan air, serta berperan penting dalam keseimbangan elektrolit dan transmisi saraf.",
		"atomic_number": 19,
		"relative_atomic_mass": 39.098,
		"proton": 19,
		"electron": 19,
		"neutron": 20,
		"electron configuration": "[Ar] 4s1",
		"phase": "Padat",
		"melting_point": 63.5,
		"boiling_point": 759.0,
		"density": 0.862,
	},
	"Cl": {
		"name": "Klorin (Cl)",
		"icon": "res://assets/ui/campaign/elements/chlorine.svg",
		"color": Color(0.4, 0.9, 0.35),
		"desc": "Klorin adalah unsur kimia dengan simbol Cl dan nomor atom 17. Merupakan halogen berwujud gas kuning kehijauan pucat yang bersifat disinfektan serta oksidator kuat untuk pemurnian air dan sintesis kimia.",
		"atomic_number": 17,
		"relative_atomic_mass": 35.45,
		"proton": 17,
		"electron": 17,
		"neutron": 18,
		"electron configuration": "[Ne] 3s2 3p5",
		"phase": "Gas",
		"melting_point": -101.5,
		"boiling_point": -34.04,
		"density": 0.0032,
	},
	"Mg": {
		"name": "Magnesium (Mg)",
		"icon": "res://assets/ui/campaign/elements/magnesium.svg",
		"color": Color(0.9, 0.7, 0.35),
		"desc": "Magnesium adalah unsur kimia dengan simbol Mg dan nomor atom 12. Berupa logam alkali tanah abu-abu mengilap dengan densitas rendah dan reaktivitas tinggi; terbakar dengan nyala putih terang serta menjadi komponen inti klorofil.",
		"atomic_number": 12,
		"relative_atomic_mass": 24.305,
		"proton": 12,
		"electron": 12,
		"neutron": 12,
		"electron configuration": "[Ne] 3s2",
		"phase": "Padat",
		"melting_point": 650.0,
		"boiling_point": 1090.0,
		"density": 1.738,
	},
	"Na": {
		"name": "Natrium (Na)",
		"icon": "res://assets/ui/campaign/elements/natrium.svg",
		"color": Color(0.95, 0.82, 0.45),
		"desc": "Natrium adalah unsur kimia dengan simbol Na dan nomor atom 11. Merupakan logam alkali lunak berwarna putih keperakan yang bereaksi eksplosif dengan air dan esensial bagi keseimbangan cairan serta sinyal saraf tubuh.",
		"atomic_number": 11,
		"relative_atomic_mass": 22.990,
		"proton": 11,
		"electron": 11,
		"neutron": 12,
		"electron configuration": "[Ne] 3s1",
		"phase": "Padat",
		"melting_point": 97.79,
		"boiling_point": 883.0,
		"density": 0.968,
	},
	"C": {
		"name": "Karbon (C)",
		"icon": "res://assets/ui/campaign/elements/carbon.svg",
		"color": Color(1.0, 0.45, 0.2),
		"desc": "Karbon adalah unsur kimia dengan simbol C dan nomor atom 6. Unsur nonlogam bervalensi empat ini mampu membentuk ikatan kovalen stabil dan menjadi kerangka utama seluruh senyawa organik kehidupan.",
		"atomic_number": 6,
		"relative_atomic_mass": 12.011,
		"proton": 6,
		"electron": 6,
		"neutron": 6,
		"electron configuration": "[He] 2s2 2p2",
		"phase": "Padat",
		"melting_point": 3550.0,
		"boiling_point": 4027.0,
		"density": 2.267,
	},
	"F": {
		"name": "Fluorin (F)",
		"icon": "res://assets/ui/campaign/elements/fluoin.svg",
		"color": Color(0.3, 0.95, 0.85),
		"desc": "Fluorin adalah unsur kimia dengan simbol F dan nomor atom 9. Berwujud gas halogen kuning pucat yang sangat beracun dan merupakan unsur paling elektronegatif serta paling reaktif dalam tabel periodik.",
		"atomic_number": 9,
		"relative_atomic_mass": 18.998,
		"proton": 9,
		"electron": 9,
		"neutron": 10,
		"electron configuration": "[He] 2s2 2p5",
		"phase": "Gas",
		"melting_point": -219.67,
		"boiling_point": -188.11,
		"density": 0.001696,
	},
}

static var _overrides: Dictionary = {}


static func apply_overrides(elements_list: Array) -> void:
	_overrides.clear()
	for raw in elements_list:
		if not (raw is Dictionary):
			continue
		var sym := str(raw.get("symbol", "")).strip_edges()
		if sym.is_empty():
			continue
		var base: Dictionary = ELEMENT_INFO.get(sym, {}).duplicate(true)
		if raw.has("name"):
			base["name"] = str(raw["name"])
		if raw.has("description"):
			base["desc"] = str(raw["description"])
		elif raw.has("desc"):
			base["desc"] = str(raw["desc"])
		if raw.has("color_hex") and not str(raw["color_hex"]).is_empty():
			base["color"] = Color.html(str(raw["color_hex"]))
		if raw.has("fallback_res_path") and not str(raw["fallback_res_path"]).is_empty():
			base["icon"] = str(raw["fallback_res_path"])
		if raw.has("icon_asset_key") and not str(raw["icon_asset_key"]).is_empty():
			base["icon_asset_key"] = str(raw["icon_asset_key"])
		for num_k: String in ["atomic_number", "proton", "electron", "neutron"]:
			if raw.has(num_k):
				base[num_k] = int(raw[num_k])
		for flt_k: String in ["relative_atomic_mass", "melting_point", "boiling_point", "density"]:
			if raw.has(flt_k):
				base[flt_k] = float(raw[flt_k])
		if raw.has("electron_configuration"):
			base["electron configuration"] = str(raw["electron_configuration"])
		if raw.has("phase"):
			base["phase"] = str(raw["phase"])
		if not base.has("icon"):
			base["icon"] = DEFAULT_ICON
		if not base.has("color"):
			base["color"] = Color(0.8, 0.85, 0.9)
		_overrides[sym] = base


static func clear_overrides() -> void:
	_overrides.clear()


static func get_info(el: String) -> Dictionary:
	if _overrides.has(el):
		return _overrides[el]
	if ELEMENT_INFO.has(el):
		return ELEMENT_INFO[el]
	return {
		"name": el,
		"icon": DEFAULT_ICON,
		"color": Color(0.8, 0.85, 0.9),
	}
