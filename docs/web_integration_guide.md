# Panduan Integrasi Web Admin Panel (Laravel + Supabase) — Reactoria

Dokumen ini ditujukan bagi developer **Website Admin Panel & Backend API (Laravel)** yang akan mengintegrasikan website dengan game **Reactoria (Godot 4.7)**. Seluruh mekanisme sisi game (HTTP CRUD player, Auto-Session, OTA auto-download/auto-update aset, remote balancing config, dan Global Leaderboard) **sudah siap pakai** dan tinggal disambungkan ke endpoint Laravel.

---

## 1. Gambaran Arsitektur

```mermaid
flowchart LR
    Admin["Web Admin Panel (Laravel)"] -->|"CRUD Master, Moderasi Player, Publish"| PG[("Supabase PostgreSQL")]
    Admin -->|"Upload / Hapus Aset (service_role)"| Storage[("Supabase Storage: reactoria-assets")]
    Godot["Game Reactoria (Godot 4.7)"] -->|"JSON API (/api/v1/*) + Sanctum Bearer"| Laravel["Laravel REST API"]
    Laravel <--> PG
    Godot -->|"Auto-Download Aset Baru/Berubah (HTTPS CDN)"| Storage
```

**Prinsip Utama:**
1. **Godot hanya berbicara ke Laravel API** untuk seluruh data JSON (`bootstrap`, CRUD player, progress, battle runs, leaderboard). Game **tidak pernah** menyimpan `SUPABASE_SERVICE_ROLE_KEY` maupun kredensial PostgreSQL.
2. **Godot mengunduh file aset langsung dari Supabase Storage CDN** (`https://<project-ref>.supabase.co/storage/v1/object/public/reactoria-assets/<storage_path>`) berdasarkan manifest yang dikirim Laravel pada `/api/v1/bootstrap`, sehingga bandwidth server Laravel tetap ringan.
3. **Offline-First**: Jika server mati atau pemain tidak punya internet, game tetap berjalan menggunakan cache lokal (`user://campaign_save.cfg`, `user://ota_cache/`, `user://leaderboard_cache.json`) dan menyinkronkan ulang otomatis begitu online.

---

## 2. File Acuan di Repositori Ini

| File | Fungsi |
| :--- | :--- |
| [database/supabase_schema.sql](../database/supabase_schema.sql) | Skema lengkap 32 tabel PostgreSQL + constraint keamanan + hardening RLS/grants + bucket Storage `reactoria-assets` + covering index FK & Leaderboard Creative. |
| [docs/api_contract.md](./api_contract.md) | Spesifikasi persis JSON Request & Response seluruh endpoint `/api/v1/*`. |
| [config/backend.cfg](../config/backend.cfg) | Konfigurasi URL API & timeout yang dibaca Godot saat startup. |
| [scripts/api_client.gd](../scripts/api_client.gd) | Klien HTTP Godot, manajemen Auto-Session (`user://session.cfg`), & antrean offline (`user://sync_queue.json`). |
| [scripts/ota_updater.gd](../scripts/ota_updater.gd) | Engine auto-download, delta update berbasis SHA-256, prune cache usang, & runtime loader `.pck`/`.glb`/`.svg`/`.png`/`.mp3`/`.wav`. |
| [scripts/weapon_data.gd](../scripts/weapon_data.gd) | `GameData`: penerapan remote config, CRUD player, sinkronisasi profil offline, & cache leaderboard. |
| [scripts/leaderboard_panel.gd](../scripts/leaderboard_panel.gd) | Modal Papan Peringkat Global Stage 1 sampai Stage 6 + tombol **Sinkronkan**. |

---

## 3. Setup Koneksi Laravel ke Supabase

### A. Variabel Environment (`.env` Laravel)
Hubungkan Laravel ke database PostgreSQL Supabase (gunakan **Session Pooler** atau Direct Connection dari dashboard Supabase) dan simpan `service_role` key khusus di sisi server untuk upload/delete aset Storage:

```env
DB_CONNECTION=pgsql
DB_HOST=aws-0-<region>.pooler.supabase.com
DB_PORT=5432
DB_DATABASE=postgres
DB_USERNAME=postgres.<project-ref>
DB_PASSWORD=<db-password>
DB_SSLMODE=require

SUPABASE_URL=https://<project-ref>.supabase.co
SUPABASE_SERVICE_ROLE_KEY=<service-role-key-server-only>
SUPABASE_STORAGE_BUCKET=reactoria-assets
```

### B. Status Keamanan Database Supabase Saat Ini
Database `reactoria` sudah di-hardening dengan aturan berikut:
- Seluruh 31 tabel di schema `public` memiliki **RLS aktif tanpa policy** dan **seluruh grant untuk `anon` & `authenticated` telah dicabut** (`ALTER DEFAULT PRIVILEGES` juga sudah diset). Artinya, tidak ada akses langsung melalui Supabase Data API (PostgREST); hanya koneksi backend Laravel yang dapat membaca/menulis tabel.
- Bucket Storage **`reactoria-assets`** sudah dibuat dengan konfigurasi:
  - `public = true` (read-only publik via CDN)
  - `file_size_limit = 52428800` (50 MB)
  - `allowed_mime_types`: `model/gltf-binary`, `image/svg+xml`, `image/png`, `image/webp`, `audio/mpeg`, `audio/ogg`, `audio/wav`, `application/octet-stream` (untuk `.pck`)
  - Hanya policy `SELECT` publik di `storage.objects`; operasi upload/update/delete **wajib** melalui server Laravel menggunakan `SUPABASE_SERVICE_ROLE_KEY`.
- Saat menjalankan migrasi bawaan Laravel (`personal_access_tokens`, `sessions`, `jobs`, dll.), pastikan tabel baru tersebut juga tetap mengaktifkan RLS dan tidak diberi grant ke `anon`/`authenticated`.

---

## 4. Checklist Endpoint Laravel API (`/api/v1`)

Lihat detail payload lengkap pada [docs/api_contract.md](./api_contract.md). Berikut daftar route yang dipanggil oleh game Godot:

| Method & Route | Auth | Perilaku Backend yang Diharapkan |
| :--- | :--- | :--- |
| `GET /api/v1/bootstrap?platform=&client_version=` | Publik | Ambil baris terbaru `config_releases` (atau susun dari tabel master), `app_settings`, `storage_base_url`, dan daftar `game_assets` aktif (`platform_target IN ('all', :platform)`). |
| `POST /api/v1/players` | Publik | **Auto-Session**: terima `device_id`, `display_name` (2-20 karakter), `emblem_id`, `title`. Simpan `device_id` sebagai hash (mis. `hash_hmac('sha256', $deviceId, config('app.key'))`). Cari/buat baris di `players`, lalu terbitkan Bearer token via **Laravel Sanctum** (`$player->createToken('godot-client')->plainTextToken`). |
| `GET /api/v1/players/{id}` | Sanctum | Verifikasi `$request->user()->id === $id` dan `status === 'active'`. Kembalikan state lengkap: `player`, `campaign`, `loadout`, `achievements`, `settings`. **Jangan kembalikan `device_id`**. |
| `PATCH /api/v1/players/{id}` | Sanctum | Verifikasi kepemilikan. Validasi `display_name` (2-20 karakter), `emblem_id` (ada di `profile_emblems`), `title` (ada di `profile_titles`). Update `players`. |
| `PUT /api/v1/players/{id}/progress` | Sanctum | Verifikasi kepemilikan. Dalam satu `DB::transaction`, upsert `player_campaign_progress`, `player_stage_progress` (`LEAST(best_time_sec, :new_time)`), `player_creative_records` (`GREATEST(best_survival_sec, :new_sec)`, `GREATEST(best_kills, ...)`, `GREATEST(highest_tier, ...)`), `player_unlocked_elements`, `player_loadouts`, `player_achievements`, `player_achievement_stats`, `player_achievement_sets`, `player_settings`, dan `player_hud_items`. |
| `POST /api/v1/players/{id}/battle-runs` | Sanctum | Verifikasi kepemilikan. Insert ke `battle_runs`. Jika `result === 'victory'` dan `mode === 'campaign'`, validasi `duration_sec` wajar lalu perbarui `player_stage_progress.best_time_sec` bila lebih cepat. |
| `DELETE /api/v1/players/{id}/progress` | Sanctum | Reset progres campaign pemain (`highest_unlocked_stage = 0`, hapus `player_stage_progress`, reset `player_unlocked_elements` ke starter `H, O, Mg, C`). Pertahankan `players` dan `player_achievements`. |
| `DELETE /api/v1/players/{id}` | Sanctum | Verifikasi kepemilikan. **Cabut seluruh token Sanctum terlebih dahulu** (`$player->tokens()->delete()`), lalu hapus baris di `players` (tabel anak otomatis terhapus via `ON DELETE CASCADE`). |
| `GET /api/v1/leaderboards/{scope}?limit=50` | Publik (opsional Sanctum) | Untuk `stage_1`..`stage_6`: query `player_stage_progress` JOIN `players` (`best_time_sec ASC`). Untuk `creative`: query `player_creative_records` JOIN `players` (`best_survival_sec DESC, best_kills DESC`). Filter `players.status = 'active'`, isi `my_entry` jika ada Bearer token, **jangan sertakan `device_id`**. |

### Catatan Keamanan Penting di Controller Laravel
1. **Ownership Check (BOLA/IDOR)**: Di semua route `/players/{id}/*`, selalu pastikan ID pada URL cocok dengan `$request->user()->id`.
2. **Blokir Pemain Banned**: Jika `$player->status === 'banned'`, tolak request dengan `403 Forbidden` (dan otomatis kecualikan dari query leaderboard).
3. **Validasi Skor Leaderboard**: Jangan izinkan `best_time_sec` lebih kecil dari batas wajar stage (mis. `< 2.0` detik) atau lebih lambat menimpa rekor lama.

---

## 5. Integrasi Upload Aset Supabase Storage & OTA Auto-Update

Ketika admin mengunggah atau mengganti aset di Website Admin Panel:

### A. Upload ke Supabase Storage dari Laravel
Kirim file melalui HTTP client Laravel (`Illuminate\Support\Facades\Http`):
```php
$sha256 = hash_file('sha256', $uploadedFile->getRealPath()); // WAJIB 64 char lowercase hex
$sizeBytes = $uploadedFile->getSize();
$storagePath = "elements/{$symbol}/icon.svg"; // Tanpa leading '/' dan tanpa '..'

Http::withHeaders([
    'Authorization' => 'Bearer ' . config('services.supabase.service_role_key'),
    'apikey'        => config('services.supabase.service_role_key'),
    'Content-Type'  => $uploadedFile->getMimeType(),
    'x-upsert'      => 'true',
])->withBody(
    file_get_contents($uploadedFile->getRealPath()),
    $uploadedFile->getMimeType()
)->post(
    config('services.supabase.url') . '/storage/v1/object/' . config('services.supabase.bucket') . '/' . $storagePath
)->throw();
```

### B. Simpan Metadata ke Tabel `game_assets`
Database memiliki constraint ketat pada `game_assets`:
- `storage_path`: tidak boleh diawali `/`, tidak boleh mengandung `..`, `\`, atau `:`.
- `sha256_hash`: wajib tepat 64 karakter hex huruf kecil (`^[0-9a-f]{64}$`).
- Jika admin mengganti file pada `asset_key` yang sama, naikkan kolom `version` dan perbarui `sha256_hash` + `file_size_bytes`. Godot akan otomatis mendeteksi perubahan hash dan hanya men-download file yang berubah tersebut!
- Jika admin menonaktifkan/menghapus aset (`is_active = false`), jangan sertakan lagi pada array `assets` di `/bootstrap`; Godot akan otomatis menghapus file usang itu dari cache lokal perangkat pemain (*prune*).

### C. Konvensi `asset_key` yang Dibaca Otomatis oleh Game Godot

| `asset_key` | `asset_kind` | Dipakai Oleh |
| :--- | :--- | :--- |
| `element/{symbol}/icon` (mis. `element/H/icon`) | `raw_icon_svg` / `raw_texture` | Ikon unsur di Combine Screen & Emblem unsur. |
| `emblem/flask/icon` | `raw_icon_svg` / `raw_texture` | Ikon emblem default Labu Alkimia di Main Menu & Profile Panel. |
| `weapon/{weapon_id}/model` | `raw_model_glb` | Model 3D senjata (opsional). |
| `weapon/{weapon_id}/audio/{slot}` | `raw_audio` | SFX senjata `.mp3` / `.ogg` / `.wav`. |
| `golem/{golem_id}/model` | `raw_model_glb` | Model 3D Golem (opsional). |
| `pack/{nama_patch}` | `godot_pck` | Paket update penuh `.pck` Godot (di-mount otomatis via `ProjectSettings.load_resource_pack()` saat boot sesuai `load_order`). |

### D. Mekanisme Tombol "Publish Config" (`config_releases`)
Setiap kali admin selesai mengedit angka balancing atau mengunggah aset baru lalu menekan **Publish**:
1. Kumpulkan seluruh data aktif dari Domain A + daftar `game_assets` aktif ke dalam JSON sesuai format `/api/v1/bootstrap`.
2. Hitung `manifest_hash` (SHA-256 dari JSON array `assets`).
3. Simpan 1 baris baru di `config_releases` (`version` otomatis bertambah).
4. Endpoint `GET /api/v1/bootstrap` cukup membaca baris terbaru dari `config_releases` (cepat & dapat di-cache Laravel).

---

## 6. Parameter Balancing yang Langsung Aktif di Game

Data di dalam objek `config` pada respons `/api/v1/bootstrap` langsung diterapkan oleh `GameData.apply_remote_config()` tanpa perlu rebuild game:

- **`player_base_stats`** (diterapkan di [player.gd](../scripts/player.gd)): `max_health`, `base_attack_power`, `attack_reach`, `walk_speed`, `sprint_speed`, `jump_velocity`, `dodge_speed`, `dodge_duration`, `dodge_cooldown`, `gun_max_ammo`.
- **`golems`** (diterapkan di [main.gd](../scripts/main.gd) untuk `GolemEarth`, `GolemIce`, `GolemLava`, `GolemLightning`, `GolemWind`): `title`, `element_color_hex`, `max_health`, `attack_damage`, `attack_cooldown`, `attack_range`, `detection_range`, `patrol_range`, `special_attack_damage`, `special_attack_cooldown`, `special_attack_range`, `walk_speed`, `chase_speed`, `rotation_speed`, `spawn_x`, `spawn_y`, `spawn_z`.
- **`elements`**, **`weapons`**, **`element_matchups`**, **`chain_reactions`**, **`campaign_stages`**, **`achievements`**, **`profile_titles`**, **`profile_emblems`**: mengikuti struktur kunci pada [docs/api_contract.md](./api_contract.md).

---

## 7. Cara Menghubungkan & Menguji Game dengan Laravel

### A. Mengatur URL Server
1. **Untuk development**: ubah `api_base_url` di [config/backend.cfg](../config/backend.cfg):
   ```ini
   [backend]
   online_enabled=true
   api_base_url="http://127.0.0.1:8000/api/v1"
   client_version="1.0.0"
   request_timeout_sec=6.0
   asset_download_timeout_sec=30.0
   ```
2. **Override tanpa rebuild build APK/EXE**: buat file `backend_override.cfg` di folder user data Godot (`%APPDATA%\Godot\app_userdata\Reactoria\backend_override.cfg` di Windows) dengan format yang sama.

### B. Checklist Uji Integrasi End-to-End (Laravel ↔ Godot)
1. **Jalankan Laravel**: `php artisan serve --host=127.0.0.1 --port=8000`.
2. **Test Boot & Auto-Download OTA**:
   - Upload 1 ikon unsur (mis. `elements/H/icon.svg`) via Admin Panel → klik **Publish** (`config_version = 1`).
   - Jalankan game di Godot (`scenes/boot_updater.tscn`). Pastikan progress bar mengunduh file ke `user://ota_cache/elements/H/icon.svg` dan lanjut ke Main Menu.
3. **Test Auto-Update (Delta)**:
   - Ganti file `elements/H/icon.svg` dengan gambar baru + ubah `golems[GolemEarth].max_health` → klik **Publish** (`config_version = 2`).
   - Buka ulang game → pastikan hanya 1 file tersebut yang diunduh ulang dan HP baru Golem Tanah langsung tampil di arena.
4. **Test CRUD Player & Leaderboard**:
   - Buat profil baru di Main Menu → cek baris baru masuk di tabel `players` Supabase (`POST /players`).
   - Ubah nama/emblem/gelar di Profil → cek kolom ter-update (`PATCH /players/{id}`).
   - Menangkan Stage 1 → cek entri masuk di `battle_runs` & `player_stage_progress`, lalu buka tombol **Peringkat** di Main Menu untuk melihat skor tampil di Leaderboard Global (`GET /leaderboards/stage_1`).
   - Uji **Reset Progres** di Peta Campaign (`DELETE /players/{id}/progress`) dan **Hapus Profil** di panel Profil (`DELETE /players/{id}`).
5. **Test Mode Offline**:
   - Matikan server Laravel → buka game → pastikan game tetap masuk Main Menu memakai cache lokal, dan saat membuka **Peringkat**, cache leaderboard terakhir tetap ditampilkan dengan status Mode Offline.

### C. Verifikasi Headless Otomatis (Sisi Godot)
Untuk memastikan perubahan sisi Godot tidak merusak logika inti:
```powershell
Godot_v4.7.2-stable_mono_win64_console.exe --headless --path . --script res://tests/verify_core.gd
```
Target output: `VERIFY_API_OTA_OK` dan `VERIFY_CORE_OK` (exit code `0`).

