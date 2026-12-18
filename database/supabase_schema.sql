-- Reactoria: Skema Database Supabase (PostgreSQL)
-- Mencakup:
--   Domain A: Master Data & Game Balancing (Unsur, Status, Senjata, Matchup, Reaksi, Golem, Stage, Achievement, Gelar/Emblem, Stat Utama Player, Live-Ops)
--   Domain B: Akun, Progres Pemain Online, Settings/HUD & Riwayat Pertarungan
--   Domain C: Operasional Web Admin Panel Laravel (Admin Users, Config Releases, Audit Logs)
--   Domain D: Asset Registry Supabase Storage & OTA Delta Update (SHA-256)

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- =========================================================
-- DOMAIN C (Awal): AKUN ADMIN
-- =========================================================

CREATE TABLE IF NOT EXISTS admin_users (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name            VARCHAR(80) NOT NULL,
    email           VARCHAR(120) NOT NULL UNIQUE,
    password        VARCHAR(255) NOT NULL,
    role            VARCHAR(24) NOT NULL DEFAULT 'game_designer'
                    CHECK (role IN ('super_admin', 'game_designer', 'moderator')),
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    remember_token  VARCHAR(100),
    last_login_at   TIMESTAMPTZ,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);  

-- =========================================================
-- DOMAIN D: ASSET REGISTRY (SUPABASE STORAGE + OTA UPDATE)
-- =========================================================

CREATE TABLE IF NOT EXISTS game_assets (
    id                   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    asset_key            VARCHAR(120) NOT NULL UNIQUE,
    asset_kind           VARCHAR(24) NOT NULL
                         CHECK (asset_kind IN ('raw_model_glb', 'raw_icon_svg', 'raw_texture', 'raw_audio', 'godot_pck')),
    category             VARCHAR(32) NOT NULL
                         CHECK (category IN (
                             'element_icon', 'weapon_model', 'weapon_projectile', 'weapon_audio',
                             'golem_model', 'golem_special', 'emblem_icon', 'ui_image', 'bgm_sfx', 'pck_patch'
                         )),
    storage_bucket       VARCHAR(64) NOT NULL DEFAULT 'reactoria-assets',
    storage_path         VARCHAR(255) NOT NULL UNIQUE CHECK (storage_path !~ '(^/|\.\.|\\|:)'),
    mime_type            VARCHAR(80) NOT NULL,
    file_size_bytes      BIGINT NOT NULL CHECK (file_size_bytes > 0),
    sha256_hash          CHAR(64) NOT NULL CHECK (sha256_hash ~ '^[0-9a-f]{64}$'),
    platform_target      VARCHAR(16) NOT NULL DEFAULT 'all'
                         CHECK (platform_target IN ('all', 'mobile', 'desktop', 'web')),
    is_required_on_boot  BOOLEAN NOT NULL DEFAULT TRUE,
    load_order           INTEGER NOT NULL DEFAULT 0,
    version              INTEGER NOT NULL DEFAULT 1 CHECK (version >= 1),
    is_active            BOOLEAN NOT NULL DEFAULT TRUE,
    uploaded_by          BIGINT REFERENCES admin_users(id) ON DELETE SET NULL,
    created_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_game_assets_active_boot
    ON game_assets (platform_target, is_required_on_boot, load_order)
    WHERE is_active = TRUE;

-- =========================================================
-- DOMAIN A: MASTER DATA & GAME BALANCING
-- =========================================================

CREATE TABLE IF NOT EXISTS elements (
    symbol                  VARCHAR(4) PRIMARY KEY,
    name                    VARCHAR(64) NOT NULL,
    description             TEXT NOT NULL,
    is_starter              BOOLEAN NOT NULL DEFAULT FALSE,
    atomic_number           SMALLINT NOT NULL,
    relative_atomic_mass    NUMERIC(8,4) NOT NULL,
    proton                  SMALLINT NOT NULL,
    electron                SMALLINT NOT NULL,
    neutron                 SMALLINT NOT NULL,
    electron_configuration  VARCHAR(64) NOT NULL,
    phase                   VARCHAR(16) NOT NULL,
    melting_point           NUMERIC(8,2) NOT NULL,
    boiling_point           NUMERIC(8,2) NOT NULL,
    density                 NUMERIC(10,6) NOT NULL,
    color_hex               VARCHAR(9) NOT NULL,
    icon_asset_id           UUID REFERENCES game_assets(id) ON DELETE SET NULL,
    fallback_res_path       VARCHAR(160) NOT NULL,
    sort_order              SMALLINT NOT NULL DEFAULT 0,
    is_active               BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS status_effects (
    id          VARCHAR(24) PRIMARY KEY,
    label       VARCHAR(32) NOT NULL,
    color_hex   VARCHAR(9) NOT NULL,
    description TEXT
);

CREATE TABLE IF NOT EXISTS weapons (
    id                    VARCHAR(32) PRIMARY KEY,
    weapon_type           VARCHAR(16) NOT NULL CHECK (weapon_type IN ('sword', 'bow', 'gun', 'hammer', 'spear')),
    name                  VARCHAR(64) NOT NULL,
    formula               VARCHAR(32) NOT NULL,
    description           TEXT NOT NULL,
    chem_class            VARCHAR(24) NOT NULL,
    status_effect_id      VARCHAR(24) REFERENCES status_effects(id),
    status_duration       REAL NOT NULL DEFAULT 0.0 CHECK (status_duration >= 0.0),
    status_dps            REAL NOT NULL DEFAULT 0.0 CHECK (status_dps >= 0.0),
    base_damage_mult      REAL NOT NULL DEFAULT 1.0 CHECK (base_damage_mult > 0.0),
    color_hex             VARCHAR(9) NOT NULL,
    trail_color_hex       VARCHAR(9) NOT NULL,
    particle_color_hex    VARCHAR(9) NOT NULL,
    model_asset_id        UUID REFERENCES game_assets(id) ON DELETE SET NULL,
    projectile_asset_id   UUID REFERENCES game_assets(id) ON DELETE SET NULL,
    fallback_scene_path   VARCHAR(160) NOT NULL,
    bone_attachment       VARCHAR(32),
    sort_order            SMALLINT NOT NULL DEFAULT 0,
    is_active             BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS weapon_elements (
    weapon_id       VARCHAR(32) NOT NULL REFERENCES weapons(id) ON DELETE CASCADE,
    element_symbol  VARCHAR(4) NOT NULL REFERENCES elements(symbol) ON DELETE RESTRICT,
    PRIMARY KEY (weapon_id, element_symbol)
);

CREATE TABLE IF NOT EXISTS weapon_audio_assets (
    weapon_id       VARCHAR(32) NOT NULL REFERENCES weapons(id) ON DELETE CASCADE,
    sound_slot      VARCHAR(24) NOT NULL,
    audio_asset_id  UUID NOT NULL REFERENCES game_assets(id) ON DELETE RESTRICT,
    playback_speed  REAL NOT NULL DEFAULT 1.0 CHECK (playback_speed > 0.0),
    PRIMARY KEY (weapon_id, sound_slot)
);

CREATE TABLE IF NOT EXISTS element_matchups (
    chem_class        VARCHAR(24) NOT NULL,
    golem_element     VARCHAR(16) NOT NULL CHECK (golem_element IN ('EARTH', 'ICE', 'LAVA', 'LIGHTNING', 'WIND')),
    damage_multiplier REAL NOT NULL DEFAULT 1.0 CHECK (damage_multiplier > 0.0),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (chem_class, golem_element)
);

CREATE TABLE IF NOT EXISTS chain_reactions (
    id                  INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    primer_status_id    VARCHAR(24) NOT NULL REFERENCES status_effects(id),
    incoming_chem_class VARCHAR(24) NOT NULL,
    reaction_name       VARCHAR(40) NOT NULL,
    bonus_damage        REAL NOT NULL DEFAULT 0.0 CHECK (bonus_damage >= 0.0),
    damage_multiplier   REAL NOT NULL DEFAULT 1.0 CHECK (damage_multiplier > 0.0),
    aoe_radius          REAL NOT NULL DEFAULT 0.0 CHECK (aoe_radius >= 0.0),
    causes_stagger      BOOLEAN NOT NULL DEFAULT FALSE,
    keep_status_id      VARCHAR(24) REFERENCES status_effects(id),
    color_hex           VARCHAR(9) NOT NULL,
    is_active           BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (primer_status_id, incoming_chem_class)
);

CREATE TABLE IF NOT EXISTS golems (
    id                      VARCHAR(32) PRIMARY KEY,
    element_code            SMALLINT NOT NULL UNIQUE CHECK (element_code BETWEEN 0 AND 4),
    element_name            VARCHAR(16) NOT NULL UNIQUE,
    title                   VARCHAR(64) NOT NULL,
    element_color_hex       VARCHAR(9) NOT NULL,
    max_health              REAL NOT NULL CHECK (max_health > 0.0),
    attack_damage           REAL NOT NULL CHECK (attack_damage >= 0.0),
    attack_cooldown         REAL NOT NULL DEFAULT 0.5,
    attack_range            REAL NOT NULL DEFAULT 1.5,
    detection_range         REAL NOT NULL DEFAULT 10.0,
    patrol_range            REAL NOT NULL DEFAULT 5.0,
    special_attack_damage   REAL NOT NULL CHECK (special_attack_damage >= 0.0),
    special_attack_cooldown REAL NOT NULL DEFAULT 7.0,
    special_attack_range    REAL NOT NULL DEFAULT 4.5,
    walk_speed              REAL NOT NULL DEFAULT 2.4,
    chase_speed             REAL NOT NULL DEFAULT 3.0,
    rotation_speed          REAL NOT NULL DEFAULT 4.5,
    spawn_x                 REAL NOT NULL DEFAULT 0.0,
    spawn_y                 REAL NOT NULL DEFAULT 0.4,
    spawn_z                 REAL NOT NULL DEFAULT 0.0,
    model_asset_id          UUID REFERENCES game_assets(id) ON DELETE SET NULL,
    special_asset_id        UUID REFERENCES game_assets(id) ON DELETE SET NULL,
    fallback_scene_path     VARCHAR(160) NOT NULL,
    is_active               BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS campaign_stages (
    id              VARCHAR(16) PRIMARY KEY,
    stage_number    SMALLINT NOT NULL UNIQUE,
    title           VARCHAR(64) NOT NULL,
    location        VARCHAR(80) NOT NULL,
    map_u           REAL NOT NULL CHECK (map_u BETWEEN 0.0 AND 1.0),
    map_v           REAL NOT NULL CHECK (map_v BETWEEN 0.0 AND 1.0),
    enemy_summary   VARCHAR(120) NOT NULL,
    hp_scale        REAL NOT NULL DEFAULT 1.0 CHECK (hp_scale > 0.0),
    damage_scale    REAL NOT NULL DEFAULT 1.0 CHECK (damage_scale > 0.0),
    reward_label    VARCHAR(120) NOT NULL,
    chemistry_hint  TEXT NOT NULL,
    is_active       BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS stage_enemies (
    stage_id     VARCHAR(16) NOT NULL REFERENCES campaign_stages(id) ON DELETE CASCADE,
    golem_id     VARCHAR(32) NOT NULL REFERENCES golems(id) ON DELETE RESTRICT,
    spawn_order  SMALLINT NOT NULL DEFAULT 1,
    PRIMARY KEY (stage_id, golem_id)
);

CREATE TABLE IF NOT EXISTS stage_element_rewards (
    stage_id        VARCHAR(16) NOT NULL REFERENCES campaign_stages(id) ON DELETE CASCADE,
    element_symbol  VARCHAR(4) NOT NULL REFERENCES elements(symbol) ON DELETE RESTRICT,
    PRIMARY KEY (stage_id, element_symbol)
);

CREATE TABLE IF NOT EXISTS achievements (
    id             VARCHAR(40) PRIMARY KEY,
    title          VARCHAR(64) NOT NULL,
    description    TEXT NOT NULL,
    category       VARCHAR(24) NOT NULL,
    target_value   INTEGER NOT NULL DEFAULT 1 CHECK (target_value >= 1),
    tracking_type  VARCHAR(16) NOT NULL CHECK (tracking_type IN ('manual', 'stat', 'set', 'element_count')),
    tracking_key   VARCHAR(40),
    is_secret      BOOLEAN NOT NULL DEFAULT FALSE,
    color_hex      VARCHAR(9) NOT NULL,
    sort_order     SMALLINT NOT NULL DEFAULT 0,
    is_active      BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS profile_titles (
    id          INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    label       VARCHAR(40) NOT NULL UNIQUE,
    sort_order  SMALLINT NOT NULL DEFAULT 0,
    is_active   BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS profile_emblems (
    id                 VARCHAR(16) PRIMARY KEY,
    label              VARCHAR(40) NOT NULL,
    element_symbol     VARCHAR(4) REFERENCES elements(symbol) ON DELETE SET NULL,
    icon_asset_id      UUID REFERENCES game_assets(id) ON DELETE SET NULL,
    fallback_res_path  VARCHAR(160) NOT NULL,
    color_hex          VARCHAR(9) NOT NULL,
    sort_order         SMALLINT NOT NULL DEFAULT 0,
    is_active          BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE TABLE IF NOT EXISTS player_base_stats (
    id                 SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    max_health         REAL NOT NULL DEFAULT 200.0 CHECK (max_health > 0.0),
    base_attack_power  REAL NOT NULL DEFAULT 45.0 CHECK (base_attack_power > 0.0),
    attack_reach       REAL NOT NULL DEFAULT 2.0 CHECK (attack_reach > 0.0),
    walk_speed         REAL NOT NULL DEFAULT 5.0 CHECK (walk_speed > 0.0),
    sprint_speed       REAL NOT NULL DEFAULT 8.5 CHECK (sprint_speed > 0.0),
    jump_velocity      REAL NOT NULL DEFAULT 7.0 CHECK (jump_velocity > 0.0),
    dodge_speed        REAL NOT NULL DEFAULT 10.0 CHECK (dodge_speed > 0.0),
    dodge_duration     REAL NOT NULL DEFAULT 0.65 CHECK (dodge_duration > 0.0),
    dodge_cooldown     REAL NOT NULL DEFAULT 0.5 CHECK (dodge_cooldown >= 0.0),
    gun_max_ammo       SMALLINT NOT NULL DEFAULT 10 CHECK (gun_max_ammo >= 1),
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS app_settings (
    id                      SMALLINT PRIMARY KEY DEFAULT 1 CHECK (id = 1),
    maintenance_mode        BOOLEAN NOT NULL DEFAULT FALSE,
    maintenance_message     TEXT,
    min_client_version      VARCHAR(24) NOT NULL DEFAULT '1.0.0',
    announcement_text       TEXT,
    admin_access_code_hash  VARCHAR(255),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =========================================================
-- DOMAIN B: AKUN, PROGRES PEMAIN & ANALITIK ONLINE
-- =========================================================

CREATE TABLE IF NOT EXISTS players (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    device_id     VARCHAR(128) UNIQUE,
    display_name  VARCHAR(20) NOT NULL CHECK (char_length(display_name) BETWEEN 2 AND 20),
    emblem_id     VARCHAR(16) NOT NULL DEFAULT 'flask' REFERENCES profile_emblems(id),
    title         VARCHAR(40) NOT NULL DEFAULT 'Alkemis Pemula',
    status        VARCHAR(16) NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'banned')),
    ban_reason    TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_seen_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS player_campaign_progress (
    player_id               UUID PRIMARY KEY REFERENCES players(id) ON DELETE CASCADE,
    highest_unlocked_stage  SMALLINT NOT NULL DEFAULT 0 CHECK (highest_unlocked_stage >= 0),
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS player_stage_progress (
    player_id         UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    stage_id          VARCHAR(16) NOT NULL REFERENCES campaign_stages(id) ON DELETE CASCADE,
    is_cleared        BOOLEAN NOT NULL DEFAULT FALSE,
    best_time_sec     REAL CHECK (best_time_sec IS NULL OR best_time_sec >= 0.1),
    clear_count       INTEGER NOT NULL DEFAULT 0 CHECK (clear_count >= 0),
    first_cleared_at  TIMESTAMPTZ,
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (player_id, stage_id)
);

CREATE INDEX IF NOT EXISTS idx_stage_leaderboard
    ON player_stage_progress (stage_id, best_time_sec ASC)
    WHERE is_cleared = TRUE AND best_time_sec IS NOT NULL;

CREATE TABLE IF NOT EXISTS player_creative_records (
    player_id          UUID PRIMARY KEY REFERENCES players(id) ON DELETE CASCADE,
    best_survival_sec  REAL NOT NULL DEFAULT 0.0 CHECK (best_survival_sec >= 0.0),
    best_kills         INTEGER NOT NULL DEFAULT 0 CHECK (best_kills >= 0),
    highest_tier       SMALLINT NOT NULL DEFAULT 1 CHECK (highest_tier >= 1),
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_creative_leaderboard
    ON player_creative_records (best_survival_sec DESC, best_kills DESC, updated_at ASC)
    WHERE best_survival_sec > 0.0;

CREATE TABLE IF NOT EXISTS player_unlocked_elements (
    player_id       UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    element_symbol  VARCHAR(4) NOT NULL REFERENCES elements(symbol) ON DELETE CASCADE,
    unlocked_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (player_id, element_symbol)
);

CREATE TABLE IF NOT EXISTS player_loadouts (
    player_id         UUID PRIMARY KEY REFERENCES players(id) ON DELETE CASCADE,
    slot_0_weapon_id  VARCHAR(32) NOT NULL DEFAULT 'h2o_sword' REFERENCES weapons(id),
    slot_1_weapon_id  VARCHAR(32) REFERENCES weapons(id),
    active_slot       SMALLINT NOT NULL DEFAULT 0 CHECK (active_slot IN (0, 1)),
    updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS player_achievements (
    player_id       UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    achievement_id  VARCHAR(40) NOT NULL REFERENCES achievements(id) ON DELETE CASCADE,
    unlocked_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (player_id, achievement_id)
);

CREATE TABLE IF NOT EXISTS player_achievement_stats (
    player_id   UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    stat_key    VARCHAR(40) NOT NULL,
    stat_value  INTEGER NOT NULL DEFAULT 0 CHECK (stat_value >= 0),
    updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (player_id, stat_key)
);

CREATE TABLE IF NOT EXISTS player_achievement_sets (
    player_id    UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    set_key      VARCHAR(40) NOT NULL,
    item_value   VARCHAR(64) NOT NULL,
    recorded_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (player_id, set_key, item_value)
);

CREATE TABLE IF NOT EXISTS player_settings (
    player_id            UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    device_profile       VARCHAR(24) NOT NULL DEFAULT 'desktop' CHECK (device_profile IN ('desktop', 'mobile')),
    master_volume        REAL NOT NULL DEFAULT 1.0 CHECK (master_volume BETWEEN 0.0 AND 1.0),
    mouse_sensitivity    REAL NOT NULL DEFAULT 0.003 CHECK (mouse_sensitivity BETWEEN 0.0005 AND 0.02),
    touch_controls_mode  SMALLINT NOT NULL DEFAULT 0 CHECK (touch_controls_mode IN (0, 1, 2)),
    updated_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (player_id, device_profile)
);

CREATE TABLE IF NOT EXISTS player_hud_items (
    player_id       UUID NOT NULL,
    device_profile  VARCHAR(24) NOT NULL DEFAULT 'desktop',
    item_id         VARCHAR(32) NOT NULL,
    pos_x           REAL NOT NULL CHECK (pos_x BETWEEN 0.0 AND 1.0),
    pos_y           REAL NOT NULL CHECK (pos_y BETWEEN 0.0 AND 1.0),
    scale           REAL NOT NULL DEFAULT 1.0 CHECK (scale BETWEEN 0.6 AND 1.6),
    PRIMARY KEY (player_id, device_profile, item_id),
    FOREIGN KEY (player_id, device_profile)
        REFERENCES player_settings(player_id, device_profile) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS battle_runs (
    id                  BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    player_id           UUID NOT NULL REFERENCES players(id) ON DELETE CASCADE,
    mode                VARCHAR(16) NOT NULL CHECK (mode IN ('campaign', 'creative')),
    stage_id            VARCHAR(16) REFERENCES campaign_stages(id),
    result              VARCHAR(16) NOT NULL CHECK (result IN ('victory', 'defeat', 'abandoned')),
    duration_sec        REAL NOT NULL CHECK (duration_sec >= 0.0),
    damage_taken_count  INTEGER NOT NULL DEFAULT 0 CHECK (damage_taken_count >= 0),
    enemies_defeated    SMALLINT NOT NULL DEFAULT 0,
    total_enemies       SMALLINT NOT NULL DEFAULT 0,
    slot_0_weapon_id    VARCHAR(32) REFERENCES weapons(id),
    slot_1_weapon_id    VARCHAR(32) REFERENCES weapons(id),
    played_at           TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_battle_runs_player_time ON battle_runs (player_id, played_at DESC);
CREATE INDEX IF NOT EXISTS idx_battle_runs_stage_analytics ON battle_runs (stage_id, result, played_at DESC);

-- =========================================================
-- DOMAIN C (Lanjutan): PUBLISH RELEASES & AUDIT LOG
-- =========================================================

CREATE TABLE IF NOT EXISTS config_releases (
    version             INTEGER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    changelog           TEXT,
    manifest_hash       CHAR(64) NOT NULL,
    total_assets_count  INTEGER NOT NULL DEFAULT 0,
    total_assets_bytes  BIGINT NOT NULL DEFAULT 0,
    snapshot_json       JSONB NOT NULL,
    published_by        BIGINT REFERENCES admin_users(id) ON DELETE SET NULL,
    published_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS admin_audit_logs (
    id             BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    admin_user_id  BIGINT REFERENCES admin_users(id) ON DELETE SET NULL,
    action         VARCHAR(24) NOT NULL,
    entity_type    VARCHAR(40) NOT NULL,
    entity_id      VARCHAR(64),
    before_json    JSONB,
    after_json     JSONB,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- =========================================================
-- SECURITY HARDENING: RLS, LEAST PRIVILEGE & STORAGE BUCKET
-- =========================================================

-- 1. Aktifkan RLS secara eksplisit di seluruh tabel public (default-deny untuk Data API; akses hanya lewat Laravel backend)
DO $$
DECLARE
    tbl RECORD;
BEGIN
    FOR tbl IN
        SELECT tablename FROM pg_tables WHERE schemaname = 'public'
    LOOP
        EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', tbl.tablename);
    END LOOP;
END $$;

-- 2. Cabut hak akses Data API (anon & authenticated) pada seluruh tabel & sequence public
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
        EXECUTE 'REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon';
        EXECUTE 'REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM anon';
        EXECUTE 'ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM anon';
        EXECUTE 'ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON SEQUENCES FROM anon';
    END IF;
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
        EXECUTE 'REVOKE ALL ON ALL TABLES IN SCHEMA public FROM authenticated';
        EXECUTE 'REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM authenticated';
        EXECUTE 'ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON TABLES FROM authenticated';
        EXECUTE 'ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE ALL ON SEQUENCES FROM authenticated';
    END IF;
    IF EXISTS (
        SELECT 1 FROM pg_proc p
        JOIN pg_namespace n ON n.oid = p.pronamespace
        WHERE n.nspname = 'public' AND p.proname = 'rls_auto_enable'
    ) THEN
        EXECUTE 'REVOKE EXECUTE ON FUNCTION public.rls_auto_enable() FROM PUBLIC, anon, authenticated';
    END IF;
END $$;

-- 3. Index FK prioritas tinggi (performa DELETE CASCADE & analitik admin)
CREATE INDEX IF NOT EXISTS idx_players_emblem_id ON public.players (emblem_id);
CREATE INDEX IF NOT EXISTS idx_battle_runs_slot_0 ON public.battle_runs (slot_0_weapon_id);
CREATE INDEX IF NOT EXISTS idx_battle_runs_slot_1 ON public.battle_runs (slot_1_weapon_id);
CREATE INDEX IF NOT EXISTS idx_player_achievements_ach_id ON public.player_achievements (achievement_id);
CREATE INDEX IF NOT EXISTS idx_player_unlocked_elements_sym ON public.player_unlocked_elements (element_symbol);
CREATE INDEX IF NOT EXISTS idx_player_loadouts_slot_0 ON public.player_loadouts (slot_0_weapon_id);
CREATE INDEX IF NOT EXISTS idx_player_loadouts_slot_1 ON public.player_loadouts (slot_1_weapon_id);
CREATE INDEX IF NOT EXISTS idx_admin_audit_logs_admin_id ON public.admin_audit_logs (admin_user_id);

-- 4. Bucket Storage publik read-only untuk aset OTA Reactoria (tulis hanya via Laravel service_role)
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'reactoria-assets',
    'reactoria-assets',
    true,
    52428800,
    ARRAY[
        'model/gltf-binary',
        'image/svg+xml',
        'image/png',
        'image/webp',
        'audio/mpeg',
        'audio/ogg',
        'audio/wav',
        'application/octet-stream'
    ]
)
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_policies
        WHERE schemaname = 'storage'
          AND tablename = 'objects'
          AND policyname = 'Public read reactoria-assets'
    ) THEN
        CREATE POLICY "Public read reactoria-assets"
        ON storage.objects FOR SELECT
        TO anon, authenticated
        USING (bucket_id = 'reactoria-assets');
    END IF;
END $$;

