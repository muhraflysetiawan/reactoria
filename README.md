# Reactoria

Game **3D Action-Alchemy Arena** yang dibuat dengan **Godot Engine 4.7** (Mobile renderer + Jolt Physics). Pemain meracik unsur kimia untuk menempa senjata berelemen dan bertarung melawan 5 Golem elemen melalui mode **Campaign (6 Stage)** maupun **Creative (Arena Bebas)**.

## Struktur Project

- `scenes/` — Scene utama (`main_menu.tscn`, `campaign_map.tscn`, `combine_element.tscn`, `main.tscn`), arena, Golem, HUD, dan prefab senjata (`scenes/weapons/`).
- `scripts/` — Logika gameplay: `player.gd`, `golem_enemy.gd`, `weapon_data.gd` (`GameData` autoload), `combine_element.gd`, `campaign_map.gd`, `battle_overlay.gd`, `sword.gd`, `arrow_projectile.gd`, dan `element_data.gd`.
- `shaders/` — Shader transisi scene, bingkai tombol menu, dan HP bar miring.
- `assets/` — Model 3D (`.glb`/`.obj`), UI, font `Cinzel`, serta audio SFX/BGM.
- `config/`, `database/`, `docs/` — Konfigurasi backend (`backend.cfg`), skema PostgreSQL Supabase (`supabase_schema.sql`), kontrak REST API (`api_contract.md`), dan panduan integrasi Website Admin Panel Laravel (`web_integration_guide.md`).
- `tests/` — Pemeriksaan otomatis logika inti (`verify_core.gd`).

## Kontrol Arena

| Aksi | Input |
| --- | --- |
| Gerak | `W A S D` / Panah |
| Lari Cepat | `Shift` |
| Lompat | `Space` |
| Serang / Tembak | `LMB` / `F` |
| Parry (Melee) / Zoom (Busur) / Charged Shot (Senapan) | `RMB` |
| Reload (Senapan `HCl`) | `R` |
| Dodge | `C` / `Ctrl` |
| Lock-On Target | `MMB` / `X` |
| Tukar Slot Senjata | `Q` / `1` / `2` |
| Jeda | `Esc` |

## Menjalankan & Verifikasi

- Buka project di **Godot 4.7.2** lalu jalankan scene utama (`res://scenes/main_menu.tscn`).
- Jalankan cek otomatis logika inti secara headless:

```powershell
Godot_v4.7.2-stable_mono_win64_console.exe --headless --path . --script res://tests/verify_core.gd
```
