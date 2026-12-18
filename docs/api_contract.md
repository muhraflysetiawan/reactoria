# Kontrak REST API Reactoria (Godot Client <-> Laravel Backend + Supabase Storage)

Base URL default di [backend.cfg](../config/backend.cfg): `http://127.0.0.1:8000/api/v1` (dapat di-override tanpa rebuild melalui `user://backend_override.cfg`).

Semua request JSON memakai header:
- `Accept: application/json`
- `Content-Type: application/json`
- `Authorization: Bearer <access_token>` (untuk endpoint player setelah `POST /players`)

---

## 1. Bootstrap & OTA Asset Manifest

### `GET /bootstrap?platform={mobile|desktop}&client_version={ver}`
Dipanggil saat game dibuka di `boot_updater.tscn`.

Response `200 OK`:
```json
{
  "config_version": 2,
  "manifest_hash": "8f3a...e92b",
  "app": {
    "maintenance_mode": false,
    "maintenance_message": "",
    "min_client_version": "1.0.0",
    "announcement_text": ""
  },
  "storage_base_url": "https://<project-ref>.supabase.co/storage/v1/object/public/reactoria-assets/",
  "assets": [
    {
      "asset_key": "element/H/icon",
      "asset_kind": "raw_icon_svg",
      "category": "element_icon",
      "storage_path": "elements/H/icon.svg",
      "sha256_hash": "<64-char-hex-lowercase>",
      "file_size_bytes": 4120,
      "is_required_on_boot": true,
      "load_order": 0,
      "version": 1
    }
  ],
  "config": {
    "player_base_stats": {
      "max_health": 200.0,
      "base_attack_power": 45.0,
      "attack_reach": 2.0,
      "walk_speed": 5.0,
      "sprint_speed": 8.5,
      "jump_velocity": 7.0,
      "dodge_speed": 10.0,
      "dodge_duration": 0.65,
      "dodge_cooldown": 0.5,
      "gun_max_ammo": 10
    },
    "golems": [
      {
        "id": "GolemEarth",
        "element_code": 0,
        "title": "Mossback Colossus [Earth]",
        "element_color_hex": "#73d959",
        "max_health": 300.0,
        "attack_damage": 35.0,
        "attack_cooldown": 0.5,
        "attack_range": 1.5,
        "detection_range": 10.0,
        "patrol_range": 5.0,
        "special_attack_damage": 35.0,
        "special_attack_cooldown": 7.0,
        "special_attack_range": 4.5,
        "walk_speed": 2.4,
        "chase_speed": 3.0,
        "rotation_speed": 4.5,
        "spawn_x": 18.0,
        "spawn_y": 0.4,
        "spawn_z": 12.0,
        "model_asset_key": "",
        "special_asset_key": ""
      }
    ],
    "elements": [],
    "weapons": [],
    "element_matchups": {},
    "chain_reactions": [],
    "campaign_stages": [],
    "achievements": [],
    "profile_titles": [],
    "profile_emblems": []
  }
}
```
Catatan:
- Godot mengunduh setiap item pada `assets` langsung dari `url` (jika diberikan) atau `storage_base_url + storage_path`.
- Hanya file baru atau yang `sha256_hash`-nya berbeda dari `user://ota_cache/manifest_local.json` yang diunduh.
- File lokal yang tidak lagi terdaftar di `assets` otomatis dihapus (*prune*).

---

## 2. CRUD Data Player (Auto-Session)

### `POST /players` (Create / Auto-Session Register)
Dipanggil saat pemain pertama kali membuat profil di `ProfilePanel`.

Request:
```json
{
  "device_id": "a1b2c3d4...",
  "display_name": "Aria",
  "emblem_id": "H",
  "title": "Alkemis Pemula"
}
```
Response `201 Created` (atau `200 OK` jika `device_id` sudah terdaftar):
```json
{
  "access_token": "1|sanctum_token_here...",
  "player": {
    "id": "550e8400-e29b-41d4-a716-446655440000",
    "display_name": "Aria",
    "emblem_id": "H",
    "title": "Alkemis Pemula",
    "status": "active",
    "created_at": 1766060000,
    "updated_at": 1766060000
  }
}
```

### `GET /players/{id}` (Read Full State)
Dipanggil saat startup (jika `user://session.cfg` sudah memiliki `player_id` + `access_token`).

Response `200 OK`:
```json
{
  "player": {
    "id": "550e8400-e29b-41d4-a716-446655440000",
    "display_name": "Aria",
    "emblem_id": "H",
    "title": "Penempa Unsur",
    "status": "active",
    "created_at": 1766060000,
    "updated_at": 1766061234
  },
  "campaign": {
    "highest_unlocked_stage": 2,
    "cleared_stages": { "stage_1": true, "stage_2": true },
    "stage_best_times": { "stage_1": 42.5, "stage_2": 58.1 },
    "unlocked_elements": ["H", "O", "Mg", "C", "Na", "Cl"]
  },
  "creative": {
    "best_survival_sec": 245.8,
    "best_kills": 12,
    "highest_tier": 4
  },
  "loadout": {
    "slot_0_weapon_id": "hcl_gun",
    "slot_1_weapon_id": "naoh_spear",
    "active_slot": 0
  },
  "achievements": {
    "unlocked": { "first_spark": 1766061000 },
    "stats": { "reactions": 4, "parries": 2 },
    "sets": { "crafted_weapons": ["h2o_sword", "hcl_gun"] }
  },
  "settings": {
    "device_profile": "desktop",
    "master_volume": 0.9,
    "mouse_sensitivity": 0.003,
    "touch_controls_mode": 0,
    "hud_layout": {}
  }
}
```

### `PATCH /players/{id}` (Edit Profil)
Dipanggil saat pemain mengubah nama, emblem, atau gelar.

Request:
```json
{
  "display_name": "Aria Nova",
  "emblem_id": "Cl",
  "title": "Peracik Reaksi"
}
```
Response `200 OK`: `{ "player": { ... } }`

### `PUT /players/{id}/progress` (Edit / Sync Progres, Loadout, Achievement & Settings)
Dipanggil otomatis (debounced) setelah simpan lokal di `GameData.save_campaign_progress()`.

Request:
```json
{
  "campaign": {
    "highest_unlocked_stage": 2,
    "cleared_stages": { "stage_1": true },
    "stage_best_times": { "stage_1": 42.5 },
    "unlocked_elements": ["H", "O", "Mg", "C", "Na"]
  },
  "creative": {
    "best_survival_sec": 245.8,
    "best_kills": 12,
    "highest_tier": 4
  },
  "loadout": {
    "slot_0_weapon_id": "h2o_sword",
    "slot_1_weapon_id": "mgo_hammer",
    "active_slot": 0
  },
  "achievements": {
    "unlocked": { "first_spark": 1766061000 },
    "stats": { "reactions": 4 },
    "sets": { "crafted_weapons": ["h2o_sword"] }
  },
  "settings": {
    "device_profile": "desktop",
    "master_volume": 1.0,
    "mouse_sensitivity": 0.003,
    "touch_controls_mode": 0,
    "hud_layout": {}
  }
}
```
Response `200 OK`: `{ "synced": true }`

### `POST /players/{id}/battle-runs` (Catat Riwayat Pertarungan)
Dipanggil saat Arena berakhir (**Victory** atau **Defeat**).

Request:
```json
{
  "mode": "campaign",
  "stage_id": "stage_1",
  "result": "victory",
  "duration_sec": 42.5,
  "damage_taken_count": 0,
  "enemies_defeated": 1,
  "total_enemies": 1,
  "slot_0_weapon_id": "h2o_sword",
  "slot_1_weapon_id": "mgo_hammer"
}
```
Response `201 Created`: `{ "id": 101 }`

### `DELETE /players/{id}/progress` (Reset Progres Campaign)
Dipanggil saat pemain menekan **Reset Progres** di Peta Campaign.
Response `200 OK`: `{ "reset": true }`

### `DELETE /players/{id}` (Hapus Akun / Profil Pemain)
Dipanggil saat pemain menekan **Hapus Profil** (konfirmasi 2 klik) di `ProfilePanel`.
Response `200 OK` atau `204 No Content`.

---

## 3. Global Leaderboard

### `GET /leaderboards/{scope}?limit=50`
Dipanggil saat pemain membuka **Papan Peringkat** untuk melihat rekor:
- **`scope = stage_1` .. `stage_6`** (Campaign): waktu penyelesaian **tercepat** (`best_time_sec ASC, updated_at ASC`, memakai `player_stage_progress` + `idx_stage_leaderboard`).
- **`scope = creative`** (Creative Endless Survival): waktu bertahan **paling lama** (`best_survival_sec DESC, best_kills DESC, updated_at ASC`, memakai `player_creative_records` + `idx_creative_leaderboard`).

Header `Authorization: Bearer <token>` bersifat opsional (jika dikirim, server mengisi `my_entry`).

Aturan keamanan server-side (Laravel):
- Selalu filter `players.status = 'active'` dan **jangan pernah** menyertakan kolom `device_id` di respons JSON leaderboard.
- Campaign: pertahankan `LEAST(best_time_sec, new_time)` dan tolak waktu di bawah batas wajar stage.
- Creative: pertahankan `GREATEST(best_survival_sec, new_sec)`, `GREATEST(best_kills, new_kills)`, dan `GREATEST(highest_tier, new_tier)`.

Response `200 OK` (Campaign `stage_1`):
```json
{
  "stage_id": "stage_1",
  "updated_at": 1766062000,
  "entries": [
    {
      "rank": 1,
      "player_id": "550e8400-e29b-41d4-a716-446655440000",
      "display_name": "Aria",
      "emblem_id": "Cl",
      "title": "Pemburu Golem",
      "best_time_sec": 31.4
    }
  ],
  "my_entry": {
    "rank": 12,
    "best_time_sec": 42.5
  }
}
```

Response `200 OK` (Creative Survival `creative`):
```json
{
  "stage_id": "creative",
  "updated_at": 1766062000,
  "entries": [
    {
      "rank": 1,
      "player_id": "550e8400-e29b-41d4-a716-446655440000",
      "display_name": "Aria",
      "emblem_id": "Cl",
      "title": "Pemburu Golem",
      "best_survival_sec": 412.6,
      "best_kills": 19,
      "highest_tier": 5
    }
  ],
  "my_entry": {
    "rank": 3,
    "best_survival_sec": 245.8,
    "best_kills": 12,
    "highest_tier": 4
  }
}
```

