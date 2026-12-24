// Лента STRAIN: профили, подписки, посты с тренировкой и фото, лайки, комментарии.
//
// Данные живут в Postgres (бесплатный Neon): диск бесплатного Render стирается
// при каждом засыпании сервера, поэтому на нём ничего не храним. Адрес базы —
// в переменной окружения DATABASE_URL. Нет её — раздел отвечает 503, а старые
// маршруты бро-трекера продолжают работать.

const crypto = require('crypto');
const express = require('express');
const postModeration = require('./post-moderation');
const profileShowcase = require('./profile-showcase');
const circles = require('./circles');

const USERNAME = /^[a-z0-9_.]{3,24}$/;
const RESERVED = new Set(['admin', 'strain', 'support', 'root', 'api', 'me', 'help', 'official']);
const MAX_IMAGE_BYTES = 3 * 1024 * 1024;
// Голосовое — до минуты: AAC 32 кбит/с даёт ~240 КБ, берём с запасом.
const MAX_VOICE_BYTES = 1.5 * 1024 * 1024;
const MAX_VOICE_MS = 62 * 1000;
const PAGE = 20;
// «Тренируется сейчас» гаснет само, если телефон давно не присылал статус.
const LIVE_TTL_MS = 20 * 60 * 1000;
// «Печатает…» держится несколько секунд после последнего сигнала.
const TYPING_TTL_MS = 6000;
// Насколько раньше начинать следующее «что изменилось».
const SINCE_OVERLAP_MS = 2000;
const REACTIONS = new Set(['🔥', '💪', '👍', '❤️', '😂', '😮']);
// Приглашение на совместную тренировку ждёт ответа два часа, а сама
// совместная тренировка длится не дольше шести.
const INVITE_TTL_MS = 2 * 60 * 60 * 1000;
const TOGETHER_TTL_MS = 6 * 60 * 60 * 1000;
// Виды челленджей: больше тренировок, больше тоннаж, недели без пропусков, рост силы.
const CHALLENGE_KINDS = new Set(['workouts', 'volume', 'streak', 'strength']);
const DAY_MS = 24 * 60 * 60 * 1000;
// Счёт ещё сутки после конца: тренировку последнего дня могли отметить без сети.
const CHALLENGE_GRACE_MS = DAY_MS;
const WEEK_KEY = /^\d{4}-W\d{2}$/;
const HOUR_MS = 60 * 60 * 1000;
// «Был в сети» пишем в базу не чаще раза в полминуты: «в сети» у приложений —
// последние две минуты, а опрашивают они сервер каждые несколько секунд.
const LAST_SEEN_STEP_MS = 30 * 1000;
// Короткий профиль для списков и для того, кто делает запрос: без программ,
// рекордов и карты года — они бывают по сотне килобайт, а нужны только на
// странице самого профиля.
const USER_SHORT_COLUMNS = ['id', 'username', 'avatar_id', 'bio', 'stats', 'live', 'live_at', 'last_seen', 'activity_seen_at'];
const userColumns = (alias) => USER_SHORT_COLUMNS.map((column) => (alias ? `${alias}.${column}` : column)).join(', ');
const SHORT = userColumns();

const SCHEMA = `
CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    username TEXT UNIQUE NOT NULL,
    token_hash TEXT UNIQUE NOT NULL,
    bio TEXT NOT NULL DEFAULT '',
    height_cm INT,
    weight_kg REAL,
    show_body BOOLEAN NOT NULL DEFAULT TRUE,
    avatar_id TEXT,
    cover_id TEXT,
    programs JSONB NOT NULL DEFAULT '[]',
    achievements JSONB NOT NULL DEFAULT '[]',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_seen TIMESTAMPTZ NOT NULL DEFAULT now()
);
${postModeration.schema}
${profileShowcase.schema}
CREATE TABLE IF NOT EXISTS ai_usage (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    day DATE NOT NULL DEFAULT CURRENT_DATE,
    requests INTEGER NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, day)
);
CREATE TABLE IF NOT EXISTS follows (
    follower TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    followee TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (follower, followee)
);
CREATE INDEX IF NOT EXISTS follows_followee ON follows(followee);
CREATE TABLE IF NOT EXISTS images (
    id TEXT PRIMARY KEY,
    owner TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    mime TEXT NOT NULL,
    data BYTEA NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Голосовые сообщения: звук AAC (m4a), длительность и «волна» — громкость
-- по кусочкам строкой шестнадцатеричных цифр, чтобы пузырь рисовался сразу.
CREATE TABLE IF NOT EXISTS voices (
    id TEXT PRIMARY KEY,
    owner TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    mime TEXT NOT NULL,
    duration_ms INTEGER NOT NULL,
    waveform TEXT NOT NULL DEFAULT '',
    data BYTEA NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS posts (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    client_id TEXT NOT NULL,
    title TEXT NOT NULL DEFAULT '',
    description TEXT NOT NULL DEFAULT '',
    duration_seconds INT NOT NULL DEFAULT 0,
    volume_kg REAL NOT NULL DEFAULT 0,
    sets INT NOT NULL DEFAULT 0,
    effort INT,
    photos JSONB NOT NULL DEFAULT '[]',
    workout JSONB NOT NULL DEFAULT '{}',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    UNIQUE (user_id, client_id)
);
CREATE INDEX IF NOT EXISTS posts_created ON posts(created_at DESC);
CREATE INDEX IF NOT EXISTS posts_user ON posts(user_id, created_at DESC);
CREATE TABLE IF NOT EXISTS likes (
    post_id TEXT NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (post_id, user_id)
);
CREATE TABLE IF NOT EXISTS saved_posts (
    post_id TEXT NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (post_id, user_id)
);
CREATE INDEX IF NOT EXISTS saved_posts_user ON saved_posts (user_id, created_at DESC, post_id DESC);
ALTER TABLE posts ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;
CREATE TABLE IF NOT EXISTS comments (
    id TEXT PRIMARY KEY,
    post_id TEXT NOT NULL REFERENCES posts(id) ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    text TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS comments_post ON comments(post_id, created_at);
-- Ответ под комментарием: reply_to — корневой комментарий ветки, reply_to_user —
-- кому отвечают (в ветке можно отвечать и на ответы).
ALTER TABLE comments ADD COLUMN IF NOT EXISTS reply_to TEXT REFERENCES comments(id) ON DELETE CASCADE;
ALTER TABLE comments ADD COLUMN IF NOT EXISTS reply_to_user TEXT REFERENCES users(id) ON DELETE SET NULL;
-- Личные сообщения: переписка двух людей — все сообщения между ними.
CREATE TABLE IF NOT EXISTS messages (
    id TEXT PRIMARY KEY,
    sender TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recipient TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    client_id TEXT,
    text TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    read_at TIMESTAMPTZ,
    UNIQUE (sender, client_id)
);
-- Фото в сообщении: id из images, хозяин фото — отправитель.
ALTER TABLE messages ADD COLUMN IF NOT EXISTS image TEXT;
-- Голосовое в сообщении: id из voices, хозяин — отправитель.
ALTER TABLE messages ADD COLUMN IF NOT EXISTS voice TEXT;
${circles.schema}
-- Ответ на сообщение, реакции {userId: emoji} и время последней правки:
-- открытая переписка подтягивает всё, что поменялось после прошлого запроса.
ALTER TABLE messages ADD COLUMN IF NOT EXISTS reply_to TEXT REFERENCES messages(id) ON DELETE SET NULL;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS reactions JSONB NOT NULL DEFAULT '{}';
ALTER TABLE messages ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now();
ALTER TABLE messages ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
CREATE INDEX IF NOT EXISTS messages_updated ON messages (updated_at);
-- «Тренируется сейчас», недельная сводка для рейтинга и когда последний раз
-- открывали «Активность».
ALTER TABLE users ADD COLUMN IF NOT EXISTS live JSONB;
ALTER TABLE users ADD COLUMN IF NOT EXISTS live_at TIMESTAMPTZ;
-- Рекорды из приложения: лучший подход каждого движения за всё время.
ALTER TABLE users ADD COLUMN IF NOT EXISTS records JSONB NOT NULL DEFAULT '[]';
-- Год тренировок клеточками: день последней клеточки и строка тяжести 0–4.
ALTER TABLE users ADD COLUMN IF NOT EXISTS heatmap JSONB;
ALTER TABLE users ADD COLUMN IF NOT EXISTS stats JSONB NOT NULL DEFAULT '{}';
ALTER TABLE users ADD COLUMN IF NOT EXISTS activity_seen_at TIMESTAMPTZ NOT NULL DEFAULT now();
CREATE INDEX IF NOT EXISTS comments_reply_user ON comments (reply_to_user);
CREATE INDEX IF NOT EXISTS messages_pair ON messages (LEAST(sender, recipient), GREATEST(sender, recipient), created_at DESC);
CREATE INDEX IF NOT EXISTS messages_unread ON messages (recipient) WHERE read_at IS NULL;
CREATE INDEX IF NOT EXISTS messages_image_idx ON messages (image) WHERE image IS NOT NULL;
CREATE INDEX IF NOT EXISTS messages_voice_idx ON messages (voice) WHERE voice IS NOT NULL;
CREATE INDEX IF NOT EXISTS users_avatar_idx ON users (avatar_id) WHERE avatar_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS users_cover_idx ON users (cover_id) WHERE cover_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS posts_photos_gin ON posts USING GIN (photos);
-- Совместная тренировка: приглашение, ответ и кто уже закончил.
CREATE TABLE IF NOT EXISTS together (
    id TEXT PRIMARY KEY,
    inviter TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    invitee TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'pending',
    inviter_done BOOLEAN NOT NULL DEFAULT FALSE,
    invitee_done BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    responded_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS together_inviter ON together (inviter, created_at DESC);
CREATE INDEX IF NOT EXISTS together_invitee ON together (invitee, created_at DESC);
-- Приглашение видно в переписке карточкой, а пост — «вместе с @другом».
ALTER TABLE messages ADD COLUMN IF NOT EXISTS together TEXT REFERENCES together(id) ON DELETE SET NULL;
ALTER TABLE posts ADD COLUMN IF NOT EXISTS partner TEXT REFERENCES users(id) ON DELETE SET NULL;
-- Правка текста, пересылка (от кого изначально), «прослушано» у голосового
-- и тренировка карточкой прямо в переписке.
ALTER TABLE messages ADD COLUMN IF NOT EXISTS edited_at TIMESTAMPTZ;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS forwarded BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS forward_from TEXT REFERENCES users(id) ON DELETE SET NULL;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS heard_at TIMESTAMPTZ;
ALTER TABLE messages ADD COLUMN IF NOT EXISTS workout JSONB;
CREATE INDEX IF NOT EXISTS messages_reply ON messages (reply_to) WHERE reply_to IS NOT NULL;
-- Сводки прошлых недель: по ним корона победителю недели и история побед.
CREATE TABLE IF NOT EXISTS weekly_stats (
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    week TEXT NOT NULL,
    workouts INT NOT NULL DEFAULT 0,
    volume_kg REAL NOT NULL DEFAULT 0,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, week)
);
-- Челленджи с друзьями: вид, сроки и участники со счётом, который считают
-- сами приложения — вся история тренировок живёт на телефоне.
CREATE TABLE IF NOT EXISTS challenges (
    id TEXT PRIMARY KEY,
    owner TEXT REFERENCES users(id) ON DELETE SET NULL,
    kind TEXT NOT NULL,
    weeks INT NOT NULL,
    starts_at TIMESTAMPTZ NOT NULL,
    ends_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Создатель удалил аккаунт — челлендж остаётся остальным. Первая версия
-- таблицы удаляла его целиком вместе с создателем.
DO $$ BEGIN
    IF EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'challenges_owner_fkey' AND confdeltype = 'c') THEN
        ALTER TABLE challenges ALTER COLUMN owner DROP NOT NULL;
        ALTER TABLE challenges DROP CONSTRAINT challenges_owner_fkey;
        ALTER TABLE challenges ADD CONSTRAINT challenges_owner_fkey FOREIGN KEY (owner) REFERENCES users(id) ON DELETE SET NULL;
    END IF;
END $$;
CREATE TABLE IF NOT EXISTS challenge_members (
    challenge_id TEXT NOT NULL REFERENCES challenges(id) ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status TEXT NOT NULL DEFAULT 'invited',
    score DOUBLE PRECISION NOT NULL DEFAULT 0,
    detail TEXT NOT NULL DEFAULT '',
    invited_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (challenge_id, user_id)
);
CREATE INDEX IF NOT EXISTS challenge_members_user ON challenge_members (user_id, status);
-- Список переписок ищет сообщения и по получателю; карточка приглашения,
-- фото и голосовое — по ссылке из сообщения. Без индексов это полный обход
-- самой большой таблицы на каждый запрос.
CREATE INDEX IF NOT EXISTS messages_recipient ON messages (recipient, created_at DESC);
CREATE INDEX IF NOT EXISTS messages_together ON messages (together) WHERE together IS NOT NULL;
CREATE INDEX IF NOT EXISTS messages_image ON messages (image) WHERE image IS NOT NULL;
CREATE INDEX IF NOT EXISTS messages_voice ON messages (voice) WHERE voice IS NOT NULL;
CREATE TABLE IF NOT EXISTS user_backups (
    user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    data TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE user_backups ADD COLUMN IF NOT EXISTS revision TEXT NOT NULL
    DEFAULT md5(random()::text || clock_timestamp()::text);
CREATE TABLE IF NOT EXISTS live_cheers (
    id TEXT PRIMARY KEY,
    sender TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recipient TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    preset TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS live_cheers_recipient ON live_cheers (recipient, created_at ASC);
`;

const newId = () => crypto.randomBytes(12).toString('hex');
const hashToken = (token) => crypto.createHash('sha256').update(String(token)).digest('hex');

class HttpError extends Error {
    constructor(status, message) {
        super(message);
        this.status = status;
    }
}

// Ограничитель частоты в памяти: на одном сервере этого хватает, а сброс
// при перезапуске не страшен — он защищает от случайных циклов и спама.
function limiter(limit, windowMs) {
    const hits = new Map();
    let sweepAt = 10_000;
    return (key) => {
        const now = Date.now();
        // Отжившие окна выбрасываем: иначе за месяцы работы в памяти копятся
        // все адреса и профили, что хоть раз заходили.
        if (hits.size >= sweepAt) {
            for (const [old, entry] of hits) if (now - entry.start > windowMs) hits.delete(old);
            sweepAt = Math.max(10_000, hits.size * 2);
        }
        const entry = hits.get(key);
        if (!entry || now - entry.start > windowMs) {
            hits.set(key, { start: now, count: 1 });
            return;
        }
        entry.count += 1;
        if (entry.count > limit) throw new HttpError(429, 'Слишком часто. Попробуй через несколько минут.');
    };
}

function text(value, max) {
    if (value === undefined || value === null) return '';
    return String(value).replace(/\u0000/g, '').trim().slice(0, max);
}

function number(value, min, max) {
    if (value === undefined || value === null || value === '') return null;
    const parsed = Number(value);
    if (!Number.isFinite(parsed)) return null;
    return Math.min(max, Math.max(min, parsed));
}

// Целое для колонки INT: «178.6» база не примет и ответит 500.
function integer(value, min, max) {
    const parsed = number(value, min, max);
    return parsed === null ? null : Math.round(parsed);
}

// Время из адреса — миллисекунды. Мусор и даты за пределами календаря —
// как будто параметра нет, а не 500 от базы.
function timeParam(value) {
    const ms = Number(value);
    return Number.isFinite(ms) && ms > 0 && ms <= 8.64e15 ? new Date(ms) : null;
}

// В курсоре храним время PostgreSQL с микросекундами и ID для равных дат.
function cursorTime(column) {
    return `to_char(${column} AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"')`;
}

function writeCursor(time, id) {
    return Buffer.from(JSON.stringify([time, id])).toString('base64url');
}

function readCursor(value) {
    if (typeof value !== 'string' || value.length > 512 || !/^[\w-]+$/.test(value)) return null;
    try {
        const cursor = JSON.parse(Buffer.from(value, 'base64url').toString());
        if (!Array.isArray(cursor) || cursor.length !== 2) return null;
        const [time, id] = cursor;
        if (typeof time !== 'string' || !/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{6}Z$/.test(time)
            || time.startsWith('0000') || typeof id !== 'string' || !id || id.length > 128 || id.includes('\0')) return null;
        const parsed = new Date(time);
        if (!Number.isFinite(parsed.getTime()) || parsed.toISOString().slice(0, 19) !== time.slice(0, 19)) return null;
        return cursor;
    } catch {
        return null;
    }
}

// Сколько строк отдать: целое в пределах, иначе — по умолчанию.
function limitParam(value, fallback, max) {
    return Math.min(max, Math.max(1, Math.floor(Number(value)) || fallback));
}

function imageIds(value) {
    if (!Array.isArray(value)) return [];
    return [...new Set(value.filter((id) => typeof id === 'string' && /^[a-f0-9]{24}$/.test(id)))].slice(0, 5);
}

// Карта тренировок: «2026-10-28» и до 400 цифр 0–4. Иное — карты нет.
function heatmapOf(value) {
    if (!value || typeof value !== 'object') return null;
    const end = String(value.end || '');
    const days = String(value.days || '');
    return /^\d{4}-\d{2}-\d{2}$/.test(end) && /^[0-4]{1,400}$/.test(days) ? { end, days } : null;
}

function jsonLimited(value, maxBytes, fallback) {
    if (value === undefined || value === null) return fallback;
    const raw = JSON.stringify(value);
    if (Buffer.byteLength(raw, 'utf8') > maxBytes) throw new HttpError(413, 'Слишком много данных');
    return value;
}

// MARK: Данные из приложений, которые читают другие люди
//
// Тренировку, программы, медали, рекорды и сводку недели сервер хранит, как
// прислали, а читают их чужие приложения. Android декодирует строго: одно поле
// не того типа — и не открывается вся лента или весь рейтинг у всех, кто их
// видит. Поэтому известные поля приводим к нужному типу или убираем, а
// незнакомые оставляем как есть — обе платформы их пропускают.

const INT_MAX = 2_147_483_647;
const asText = (value) => (typeof value === 'string' ? value
    : typeof value === 'number' && Number.isFinite(value) ? String(value) : undefined);
const asNumber = (min = -Number.MAX_VALUE, max = Number.MAX_VALUE) => (value) => (
    typeof value === 'number' && Number.isFinite(value) ? Math.min(max, Math.max(min, value)) : undefined);
const asInt = (min = -INT_MAX, max = INT_MAX) => (value) => (
    typeof value === 'number' && Number.isFinite(value) ? Math.round(Math.min(max, Math.max(min, value))) : undefined);
const asBool = (value) => (typeof value === 'boolean' ? value : undefined);
const orNull = (kind) => (value) => (value === null ? null : kind(value));
const listOf = (kind) => (value) => (Array.isArray(value) ? value.map(kind).filter((item) => item !== undefined) : undefined);

// Объект по схеме: поле не того типа убираем, а без обязательного поля
// (его ждут оба приложения) объект выпадает из списка целиком.
function shape(schema, required = []) {
    return (value) => {
        if (!value || typeof value !== 'object' || Array.isArray(value)) return undefined;
        const out = { ...value };
        for (const [key, kind] of Object.entries(schema)) {
            if (!Object.prototype.hasOwnProperty.call(out, key)) continue;
            const cleaned = kind(out[key]);
            if (cleaned === undefined) delete out[key];
            else out[key] = cleaned;
        }
        return required.every((key) => Object.prototype.hasOwnProperty.call(out, key)) ? out : undefined;
    };
}

const WORKOUT = shape({
    program: orNull(asText),
    exercises: listOf(shape({ name: asText, sets: listOf(shape({ reps: asInt(), weight: asNumber(), record: asBool })) }))
});
const CHAT_WORKOUT = shape({
    title: asText, durationSeconds: asInt(), volumeKg: asNumber(), sets: asInt(), effort: orNull(asInt()), workout: WORKOUT
});
const PROGRAMS = listOf(shape({
    title: asText,
    // «template» — своя тренировка из «Мои тренировки», остальное — дни программы.
    kind: asText,
    groups: listOf(asText),
    exercises: listOf(shape({ name: asText, sets: asInt(), reps: asText, load: asText }, ['name', 'sets', 'reps', 'load']))
}));
const BADGES = listOf(shape({ id: asText, level: asInt() }, ['id', 'level']));
const RECORDS = listOf(shape({
    name: asText, weight: asNumber(), reps: asInt(), estimate: asNumber(), date: asNumber(), lift: orNull(asText)
}, ['name', 'weight', 'reps']));
// Пределы — те же, что у истории недель.
const WEEK_STATS = shape({
    week: asText, workouts: asInt(0, 100), volumeKg: asNumber(0, 10_000_000), records: asInt(0, 100_000),
    streakWeeks: asInt(0, 10_000), level: orNull(asInt()), xp: orNull(asInt())
});

const workoutOf = (value) => WORKOUT(value) || {};
const chatWorkoutOf = (value) => CHAT_WORKOUT(value) || null;
const programsOf = (value) => PROGRAMS(value) || [];
const badgesOf = (value) => BADGES(value) || [];
const recordsOf = (value) => (RECORDS(value) || []).slice(0, 40);
const statsOf = (value) => WEEK_STATS(value) || {};

// Тренировка карточкой в сообщении — объект с упражнениями, не больше 32 КБ.
function chatWorkout(value) {
    if (!value || typeof value !== 'object' || Array.isArray(value)) return null;
    return chatWorkoutOf(jsonLimited(value, 32_000, null));
}

function createSocial({ databaseUrl, pool: injectedPool, circlesDir: customCirclesDir } = {}) {
    const circlesDir = circles.resolveDir(customCirclesDir);
    const router = express.Router();
    let pool = injectedPool || null;
    let ready = null;

    if (!pool && databaseUrl) {
        const { Pool } = require('pg');
        // Без connectionTimeoutMillis запрос при недоступной базе висит, пока
        // не оборвётся TCP, и держит телефон с крутилкой.
        pool = new Pool({ connectionString: databaseUrl, max: 5, idleTimeoutMillis: 30_000, connectionTimeoutMillis: 30_000 });
        pool.on('error', (error) => console.error('Postgres pool error:', error.message));
    }

    async function init() {
        if (!pool) return false;
        if (!ready) {
            ready = pool.query(SCHEMA).then(() => true).catch((error) => {
                ready = null;
                throw error;
            });
        }
        return ready;
    }

    const q = async (sql, params) => (await pool.query(sql, params)).rows;

    // Все изменения совместных сессий для общих участников идут по очереди.
    async function withTogetherUsers(users, change) {
        const client = await pool.connect();
        const query = async (sql, params) => (await client.query(sql, params)).rows;
        try {
            await client.query('BEGIN');
            await query('SELECT id FROM users WHERE id = ANY($1) ORDER BY id FOR NO KEY UPDATE', [users]);
            const result = await change(query);
            await client.query('COMMIT');
            return result;
        } catch (error) {
            await client.query('ROLLBACK').catch(() => {});
            throw error;
        } finally {
            client.release();
        }
    }

    const registerLimit = limiter(10, 60 * 60 * 1000);
    const postLimit = limiter(40, 60 * 60 * 1000);
    const commentLimit = limiter(150, 60 * 60 * 1000);
    const messageLimit = limiter(400, 60 * 60 * 1000);
    const imageLimit = limiter(80, 60 * 60 * 1000);
    const voiceLimit = limiter(120, 60 * 60 * 1000);
    const circleLimit = limiter(60, 60 * 60 * 1000);
    // Приложения шлют профиль не чаще раза в три секунды и только с изменениями,
    // а запрос — до сотни килобайт: предел ловит зациклившийся клиент.
    const profileLimit = limiter(600, 60 * 60 * 1000);
    const searchLimit = limiter(60, 60 * 1000);
    const actionLimit = limiter(300, 60 * 60 * 1000);
    const typingLimit = limiter(120, 60 * 1000);
    const cheerLimit = limiter(60, 60 * 60 * 1000);
    const cheerCooldown = limiter(1, 5 * 1000);
    const backupLimit = limiter(30, 60 * 60 * 1000);

    // Все маршруты раздела ждут готовую базу.
    router.use(async (req, res, next) => {
        if (!pool) return res.status(503).json({ error: 'База ленты не подключена (нет DATABASE_URL)' });
        try {
            await init();
            next();
        } catch (error) {
            console.error('Schema init failed:', error.message);
            res.status(503).json({ error: 'База ленты недоступна, попробуй позже' });
        }
    });

    // Кто делает запрос. Раньше каждый запрос переписывал строку профиля
    // (UPDATE … RETURNING *) и тащил из базы программы и рекорды целиком —
    // а приложения опрашивают сервер каждые несколько секунд.
    async function viewer(req, columns = SHORT) {
        const header = req.get('authorization') || '';
        const match = header.match(/^Bearer\s+([a-f0-9]{64})$/i);
        if (!match) return null;
        const me = (await q(`SELECT ${columns} FROM users WHERE token_hash = $1`, [hashToken(match[1].toLowerCase())]))[0];
        if (!me) return null;
        const backgroundPoll = req.get('x-background-poll') === '1';
        if (!backgroundPoll && Date.now() - new Date(me.last_seen).getTime() > LAST_SEEN_STEP_MS) {
            const [fresh] = await q('UPDATE users SET last_seen = now() WHERE id = $1 RETURNING last_seen', [me.id]);
            if (fresh) me.last_seen = fresh.last_seen;
        }
        return me;
    }

    async function requireViewer(req, columns) {
        const me = await viewer(req, columns);
        if (!me) throw new HttpError(401, 'Нужно войти в профиль STRAIN');
        return me;
    }

    const wrap = (handler) => (req, res) => {
        handler(req, res).catch((error) => {
            // Ответ уже ушёл — второй ответ уронил бы процесс необработанной ошибкой.
            if (res.headersSent) return console.error(req.method, req.originalUrl, error);
            if (error instanceof HttpError) return res.status(error.status).json({ error: error.message });
            if (error && error.code === '23505') {
                const msg = String(error.constraint || '').includes('username') ? 'Такой юзернейм уже занят' : 'Запись уже существует';
                return res.status(409).json({ error: msg });
            }
            console.error(req.method, req.originalUrl, error);
            res.status(500).json({ error: 'Ошибка сервера' });
        });
    };

    const authBeforeRaw = (req, res, next) => requireViewer(req)
        .then((me) => { req.viewer = me; next(); })
        .catch((error) => {
            if (Number.isInteger(error?.status)) return res.status(error.status).json({ error: error.message || 'Нужно войти в профиль STRAIN' });
            console.error(req.method, req.originalUrl, error);
            return res.status(500).json({ error: 'Ошибка сервера' });
        });

    require('./ai').registerAI(router, { wrap, requireViewer, q, limiter });

    // MARK: Профиль в ответе

    // Победы в челленджах: законченные, где было хотя бы двое и счёт первый.
    const CHALLENGE_WINS_SQL = `
        SELECT count(*) FROM challenge_members m JOIN challenges c ON c.id = m.challenge_id
        WHERE m.user_id = $1 AND m.status = 'joined' AND m.score > 0 AND c.ends_at < now()
        AND (SELECT count(*) FROM challenge_members o WHERE o.challenge_id = c.id AND o.status = 'joined') >= 2
        AND NOT EXISTS (SELECT 1 FROM challenge_members o WHERE o.challenge_id = c.id AND o.status = 'joined' AND o.score > m.score)`;

    async function userView(row, me) {
        const [counts] = await q(
            `SELECT
                (SELECT count(*) FROM posts WHERE user_id = $1)::int AS workouts,
                (SELECT count(*) FROM follows WHERE followee = $1)::int AS followers,
                (SELECT count(*) FROM follows WHERE follower = $1)::int AS following,
                (${CHALLENGE_WINS_SQL})::int AS challenge_wins,
                EXISTS (SELECT 1 FROM follows WHERE follower = $2 AND followee = $1) AS is_following`,
            [row.id, me ? me.id : '']
        );
        const isMe = !!me && me.id === row.id;
        return {
            id: row.id,
            username: row.username,
            bio: row.bio,
            heightCm: row.show_body || isMe ? row.height_cm : null,
            weightKg: row.show_body || isMe ? row.weight_kg : null,
            showBody: row.show_body,
            avatar: row.avatar_id,
            cover: row.cover_id,
            avatarMotion: row.avatar_motion || null,
            coverMotion: row.cover_motion || null,
            coverPreset: profileShowcase.coverPresets.has(row.cover_preset) ? row.cover_preset : null,
            featuredBadges: (() => {
                const earned = badgesOf(row.achievements);
                return Array.isArray(row.featured_badges) ? row.featured_badges.filter(id => earned.some(b => b.id === id && b.level > 0)).slice(0, 3) : [];
            })(),
            profileAccent: profileShowcase.accents.has(row.profile_accent) ? row.profile_accent : 'orange',
            badgePositions: profileShowcase.badgePositions(
                row.badge_positions,
                Array.isArray(row.featured_badges) ? row.featured_badges.filter(id => badgesOf(row.achievements).some(b => b.id === id && b.level > 0)).slice(0, 3) : []
            ),
            programs: programsOf(row.programs),
            achievements: badgesOf(row.achievements),
            records: recordsOf(row.records),
            heatmap: heatmapOf(row.heatmap),
            level: levelOf(row.stats && row.stats.level),
            xp: xpOf(row.stats && row.stats.xp),
            challengeWins: counts.challenge_wins,
            workouts: counts.workouts,
            followers: counts.followers,
            following: counts.following,
            isFollowing: counts.is_following,
            isMe,
            canModeratePosts: isMe && await postModeration.canModeratePosts(q, row.id),
            live: liveView(row),
            lastSeen: new Date(row.last_seen).getTime(),
            createdAt: new Date(row.created_at).getTime()
        };
    }

    // Статус тренировки — только свежий: приложение могли закрыть, не завершив её.
    const freshLive = (row) => (row.live && row.live_at && Date.now() - new Date(row.live_at).getTime() < LIVE_TTL_MS
        ? { ...row.live, updatedAt: new Date(row.live_at).getTime() }
        : null);
    // «Только напарнику» — когда человек скрыл тренировку, но тренируется вместе с другом.
    const liveView = (row) => {
        const live = freshLive(row);
        if (!live || live.partnerOnly) return null;
        delete live.partnerOnly;
        return live;
    };

    // Уровень присылает само приложение в сводке недели: опыт считается по всей
    // истории тренировок, которая живёт на телефоне.
    const levelOf = (value) => {
        const level = Math.floor(Number(value));
        return Number.isFinite(level) && level >= 1 && level <= 50 ? level : null;
    };
    // Опыт оттуда же — по нему в профиле шкала до следующего уровня.
    const xpOf = (value) => {
        if (value === null || value === undefined || value === '') return null;
        const xp = Math.floor(Number(value));
        return Number.isFinite(xp) && xp >= 0 && xp <= 10_000_000 ? xp : null;
    };

    const shortUser = (row) => ({
        id: row.id,
        username: row.username,
        avatar: row.avatar_id,
        bio: row.bio,
        level: levelOf(row.stats && row.stats.level)
    });

    async function userByName(username, columns = '*') {
        const rows = await q(`SELECT ${columns} FROM users WHERE username = $1`, [String(username || '').toLowerCase()]);
        if (!rows[0]) throw new HttpError(404, 'Пользователь не найден');
        return rows[0];
    }

    // MARK: Пост в ответе

    const POST_SELECT = `
        SELECT p.*, ${cursorTime('p.created_at')} AS page_time, u.username, u.avatar_id, u.stats->'level' AS author_level,
            (SELECT count(*) FROM likes l WHERE l.post_id = p.id)::int AS like_count,
            (SELECT count(*) FROM comments c WHERE c.post_id = p.id)::int AS comment_count,
            EXISTS (SELECT 1 FROM likes l WHERE l.post_id = p.id AND l.user_id = $1) AS liked,
            EXISTS (SELECT 1 FROM saved_posts sp WHERE sp.post_id = p.id AND sp.user_id = $1) AS saved
        , pu.username AS partner_username, pu.avatar_id AS partner_avatar
        FROM posts p JOIN users u ON u.id = p.user_id LEFT JOIN users pu ON pu.id = p.partner`;

    const postView = (row) => ({
        id: row.id,
        author: { id: row.user_id, username: row.username, avatar: row.avatar_id, level: levelOf(row.author_level) },
        createdAt: new Date(row.created_at).getTime(),
        title: row.title,
        description: row.description,
        durationSeconds: row.duration_seconds,
        volumeKg: row.volume_kg,
        sets: row.sets,
        effort: row.effort,
        photos: row.photos,
        workout: workoutOf(row.workout),
        partner: row.partner && row.partner_username
            ? { id: row.partner, username: row.partner_username, avatar: row.partner_avatar }
            : null,
        likes: row.like_count,
        comments: row.comment_count,
        liked: row.liked,
        saved: Boolean(row.saved),
        edited: Boolean(row.edited_at)
    });

    async function postPage(req, params, filter) {
        const limit = limitParam(req.query.limit, PAGE, 50);
        const cursor = readCursor(req.query.before);
        let range;
        if (cursor) {
            params.push(...cursor);
            range = `(p.created_at, p.id) < ($${params.length - 1}::timestamptz, $${params.length})`;
        } else {
            params.push(timeParam(req.query.before) || new Date(Date.now() + 60_000));
            range = `p.created_at < $${params.length}`;
        }
        params.push(limit);
        const rows = await q(
            `${POST_SELECT} WHERE ${filter} AND ${range}
             ORDER BY p.created_at DESC, p.id DESC LIMIT $${params.length}`, params
        );
        return pageResult(rows, limit);
    }

    function pageResult(rows, limit) {
        const posts = rows.map(postView);
        const last = rows.length === limit ? rows[rows.length - 1] : null;
        return {
            posts,
            next: last ? posts[posts.length - 1].createdAt : null,
            nextCursor: last ? writeCursor(last.page_time, last.id) : null
        };
    }

    // MARK: Регистрация и вход

    router.post('/register', wrap(async (req, res) => {
        registerLimit(req.ip);
        const username = text(req.body && req.body.username, 24).toLowerCase();
        if (!USERNAME.test(username)) {
            throw new HttpError(400, 'Юзернейм: 3–24 символа — латиница, цифры, точка и подчёркивание');
        }
        if (RESERVED.has(username)) throw new HttpError(409, 'Такой юзернейм уже занят');
        const token = crypto.randomBytes(32).toString('hex');
        const rows = await q(
            'INSERT INTO users (id, username, token_hash) VALUES ($1, $2, $3) RETURNING *',
            [newId(), username, hashToken(token)]
        );
        res.status(201).json({ token, user: await userView(rows[0], rows[0]) });
    }));

    router.get('/me', wrap(async (req, res) => {
        const me = await requireViewer(req, '*');
        res.json(await userView(me, me));
    }));

    router.patch('/me', wrap(async (req, res) => {
        const me = await requireViewer(req, '*');
        profileLimit(me.id);
        const body = req.body || {};
        const assignments = new Map();
        const stats = body.stats !== undefined ? statsOf(jsonLimited(body.stats, 4_000, {})) : undefined;
        const rawStats = body.stats && typeof body.stats === 'object' ? body.stats : null;
        const blankProgress = Boolean(stats) && (stats.xp === 0 || (rawStats && rawStats.level === undefined && rawStats.xp === undefined && (stats.volumeKg ?? 0) === 0)) && (stats.level ?? 1) <= 1 && (stats.workouts ?? 0) === 0;
        const set = (column, value, protectProgress = false) => {
            // Старый клиент может прислать пустую сводку после потери журнала.
            // Проверяем накопленный опыт в той же строке, которую обновляем.
            assignments.set(column, { column, value, protectProgress: Boolean(blankProgress && protectProgress) });
        };
        if (body.username !== undefined) {
            const username = text(body.username, 24).toLowerCase();
            if (!USERNAME.test(username)) throw new HttpError(400, 'Юзернейм: 3–24 символа — латиница, цифры, точка и подчёркивание');
            if (RESERVED.has(username)) throw new HttpError(409, 'Такой юзернейм уже занят');
            set('username', username);
        }
        if (body.bio !== undefined) set('bio', text(body.bio, 160));
        if (body.heightCm !== undefined) set('height_cm', integer(body.heightCm, 100, 250));
        if (body.weightKg !== undefined) set('weight_kg', number(body.weightKg, 20, 400));
        if (body.showBody !== undefined) set('show_body', !!body.showBody);
        // Аватарка и обложка — только свои фото: чужое (например, присланное в
        // переписке) не должно жить в профиле после того, как автор его удалил.
        const ownImage = async (value) => {
            const id = imageIds([value])[0];
            return id && (await q('SELECT 1 FROM images WHERE id = $1 AND owner = $2', [id, me.id]))[0] ? id : null;
        };
        const ownMotion = async (value) => {
            if (value === '' || value === null) return null;
            if (typeof value !== 'string' || !/^(gif|video)-[a-f0-9]{24}$/.test(value) ||
                !(await q('SELECT 1 FROM profile_media WHERE id = $1 AND owner = $2', [value, me.id]))[0])
                throw new HttpError(400, 'Анимация профиля не найдена');
            return value;
        };
        if (body.avatar !== undefined) {
            set('avatar_id', await ownImage(body.avatar));
            if (body.avatarMotion === undefined) set('avatar_motion', null);
        }
        let resolvedCover = undefined;
        if (body.cover !== undefined) {
            resolvedCover = await ownImage(body.cover);
            set('cover_id', resolvedCover);
            if (body.coverMotion === undefined) set('cover_motion', null);
            if (resolvedCover && body.coverPreset === undefined) set('cover_preset', null);
        }
        if (body.coverPreset !== undefined) {
            if (body.coverPreset === null || body.coverPreset === '') {
                set('cover_preset', null);
            } else {
                if (typeof body.coverPreset !== 'string' || !profileShowcase.coverPresets.has(body.coverPreset)) {
                    throw new HttpError(400, 'Неизвестная тема обложки');
                }
                resolvedCover = null;
                set('cover_preset', body.coverPreset);
                set('cover_id', null);
                set('cover_motion', null);
            }
        }
        if (body.avatarMotion !== undefined) {
            const motion = await ownMotion(body.avatarMotion);
            if (motion && !(body.avatar !== undefined ? await ownImage(body.avatar) : me.avatar_id)) throw new HttpError(400, 'Для анимации нужен кадр аватарки');
            set('avatar_motion', motion);
        }
        if (body.coverMotion !== undefined) {
            const motion = await ownMotion(body.coverMotion);
            if (motion && !(resolvedCover !== undefined ? resolvedCover : me.cover_id)) throw new HttpError(400, 'Для анимации нужен кадр обложки');
            if (!resolvedCover && motion === null) {
                set('cover_motion', null);
            } else {
                set('cover_motion', motion);
            }
        }
        if (body.profileAccent !== undefined) {
            if (!profileShowcase.accents.has(body.profileAccent)) throw new HttpError(400, 'Неизвестный цвет профиля');
            set('profile_accent', body.profileAccent);
        }
        const nextAchievements = body.achievements !== undefined ? badgesOf(jsonLimited(body.achievements, 16_000, [])) : badgesOf(me.achievements);
        if (body.featuredBadges !== undefined) {
            if (!Array.isArray(body.featuredBadges) || body.featuredBadges.length > 3) throw new HttpError(400, 'Можно выбрать до трёх наград');
            const earned = new Set(nextAchievements.filter(b => b.level > 0).map(b => b.id));
            const chosen = [...new Set(body.featuredBadges)];
            if (chosen.some(id => typeof id !== 'string' || !earned.has(id))) throw new HttpError(400, 'Выбери награды из своих достижений');
            set('featured_badges', JSON.stringify(chosen));
        }
        if (body.badgePositions !== undefined) {
            try {
                const selected = body.featuredBadges === undefined ? me.featured_badges : body.featuredBadges;
                set('badge_positions', JSON.stringify(profileShowcase.badgePositions(body.badgePositions, selected, true)));
            } catch (error) { throw new HttpError(400, error.message); }
        }
        if (body.programs !== undefined) set('programs', JSON.stringify(programsOf(jsonLimited(body.programs, 64_000, []))));
        if (body.achievements !== undefined) set('achievements', JSON.stringify(nextAchievements), true);
        if (body.heatmap !== undefined) set('heatmap', JSON.stringify(heatmapOf(body.heatmap)), true);
        if (body.records !== undefined) set('records', JSON.stringify(recordsOf(jsonLimited(body.records, 16_000, []))), true);
        if (stats !== undefined) set('stats', JSON.stringify(stats), true);
        if (assignments.size === 0) return res.json(await userView(me, me));
        const sets = [];
        const params = [];
        for (const item of assignments.values()) {
            params.push(item.value);
            const incoming = `$${params.length}`;
            if (item.protectProgress) {
                sets.push(`${item.column} = CASE WHEN (CASE WHEN jsonb_typeof(stats->'xp') = 'number'
                    THEN (stats->>'xp')::numeric ELSE 0 END) > 0 THEN ${item.column} ELSE ${incoming} END`);
            } else {
                sets.push(`${item.column} = ${incoming}`);
            }
        }
        params.push(me.id);
        const [updated] = await q(`UPDATE users SET ${sets.join(', ')} WHERE id = $${params.length} RETURNING *`, params);
        if (!updated) throw new HttpError(404, 'Профиль не найден');
        if (stats !== undefined) await rememberWeek(updated, updated.stats);
        if (me.avatar_id && me.avatar_id !== updated.avatar_id) await dropImageIfUnused(me.avatar_id).catch(() => {});
        if (me.cover_id && me.cover_id !== updated.cover_id) await dropImageIfUnused(me.cover_id).catch(() => {});
        const oldMotion = [me.avatar_motion, me.cover_motion].filter(Boolean);
        if (oldMotion.length) await q(`DELETE FROM profile_media m WHERE m.id = ANY($1)
            AND NOT EXISTS (SELECT 1 FROM users u WHERE u.avatar_motion = m.id OR u.cover_motion = m.id)`, [oldMotion]);
        res.json(await userView(updated, updated));
    }));

    // Удаление профиля целиком: посты, фото, лайки и комментарии уходят каскадом.
    // Пересланные другим людям медиа (включая превью пересланных кружков) не удаляем,
    // пока живы их переписки. Всё идёт в одной транзакции.
    router.delete('/me', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const client = await pool.connect();
        let ownedCircles = [];
        try {
            await client.query('BEGIN');
            await client.query(
                `UPDATE images i SET owner = m.sender
                 FROM (
                     SELECT DISTINCT ON (image) image, sender
                     FROM messages
                     WHERE image IS NOT NULL AND deleted_at IS NULL AND sender <> $1 AND recipient <> $1
                     ORDER BY image, created_at ASC
                 ) m
                 WHERE i.id = m.image AND i.owner = $1`,
                [me.id]
            );
            await client.query(
                `UPDATE voices v SET owner = m.sender
                 FROM (
                     SELECT DISTINCT ON (voice) voice, sender
                     FROM messages
                     WHERE voice IS NOT NULL AND deleted_at IS NULL AND sender <> $1 AND recipient <> $1
                     ORDER BY voice, created_at ASC
                 ) m
                 WHERE v.id = m.voice AND v.owner = $1`,
                [me.id]
            );
            await client.query(
                `UPDATE circles c SET owner = m.sender
                 FROM (
                     SELECT DISTINCT ON (circle) circle, sender
                     FROM messages
                     WHERE circle IS NOT NULL AND deleted_at IS NULL AND sender <> $1 AND recipient <> $1
                     ORDER BY circle, created_at ASC
                 ) m
                 WHERE c.id = m.circle AND c.owner = $1`,
                [me.id]
            );
            // Превью пересланных кружков тоже передаём новому владельцу кружка,
            // иначе каскад удалит постер у живого кружка.
            await client.query(
                `UPDATE images i SET owner = c.owner
                 FROM circles c
                 WHERE c.poster = i.id AND i.owner = $1 AND c.owner <> $1`,
                [me.id]
            );
            ownedCircles = (await client.query('SELECT id FROM circles WHERE owner = $1', [me.id])).rows;
            await client.query('DELETE FROM users WHERE id = $1', [me.id]);
            await client.query('COMMIT');
        } catch (error) {
            await client.query('ROLLBACK').catch(() => {});
            throw error;
        } finally {
            client.release();
        }
        for (const circle of ownedCircles) await circles.unlinkQuiet(circlesDir, circle.id);
        res.json({ success: true });
    }));

    // Облачная резервная копия тренировок: хранится отдельно от локальных устройств.
    router.put('/me/backup', authBeforeRaw, express.json({ limit: '2mb' }), wrap(async (req, res) => {
        const me = req.viewer || await requireViewer(req);
        backupLimit(me.id);
        const match = req.get('if-match');
        const createOnly = req.get('if-none-match') === '*';
        if ((!match && !createOnly) || (match && createOnly)) {
            throw new HttpError(428, 'Для безопасного сохранения копии обнови приложение STRAIN.');
        }
        const expected = match?.match(/^"([a-f0-9]{32})"$/)?.[1];
        if (match && !expected) throw new HttpError(400, 'Неверная версия облачной копии');
        if (!req.body || typeof req.body !== 'object' || Array.isArray(req.body) || !Array.isArray(req.body.profiles)) {
            throw new HttpError(400, 'Неверный формат резервной копии');
        }
        const copy = { ...req.body, socialToken: null };
        const raw = JSON.stringify(copy);
        const bytes = Buffer.byteLength(raw, 'utf8');
        if (bytes > 2 * 1024 * 1024) throw new HttpError(413, 'Файл слишком большой');
        const revision = crypto.randomBytes(16).toString('hex');
        // Условие проверяется самой БД под блокировкой строки: два телефона,
        // прочитавшие одну версию, не смогут оба заменить её.
        const [row] = createOnly
            ? await q(`INSERT INTO user_backups (user_id, data, revision) VALUES ($1, $2, $3)
                ON CONFLICT (user_id) DO NOTHING RETURNING updated_at, revision`, [me.id, raw, revision])
            : await q(`UPDATE user_backups SET data = $2, revision = $3, updated_at = now()
                WHERE user_id = $1 AND revision = $4 RETURNING updated_at, revision`, [me.id, raw, revision, expected]);
        if (!row) throw new HttpError(412, 'Облачная копия изменилась на другом устройстве. Восстанови её или подтверди замену в настройках.');
        res.json({ updatedAt: new Date(row.updated_at).getTime(), bytes, revision: row.revision });
    }));

    router.get('/me/backup', wrap(async (req, res) => {
        const me = await requireViewer(req);
        if (req.query.meta === '1') {
            const row = (await q('SELECT updated_at, revision, octet_length(data) AS bytes FROM user_backups WHERE user_id = $1', [me.id]))[0];
            return res.json({
                exists: Boolean(row),
                conditionalWrites: true,
                revision: row?.revision ?? null,
                updatedAt: row ? new Date(row.updated_at).getTime() : null,
                bytes: row ? Number(row.bytes) : 0
            });
        }
        const row = (await q('SELECT data, updated_at, revision, octet_length(data) AS bytes FROM user_backups WHERE user_id = $1', [me.id]))[0];
        if (!row) throw new HttpError(404, 'Облачной копии пока нет');
        res.json({
            updatedAt: new Date(row.updated_at).getTime(),
            bytes: Number(row.bytes),
            revision: row.revision,
            data: row.data
        });
    }));

    router.delete('/me/backup', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        await q('DELETE FROM user_backups WHERE user_id = $1', [me.id]);
        res.json({ success: true });
    }));

    // MARK: Люди

    router.get('/users', wrap(async (req, res) => {
        const me = await viewer(req);
        searchLimit(me ? me.id : req.ip);
        const query = text(req.query.q, 24).toLowerCase().replace(/^@/, '');
        const rows = query
            ? await q(
                `SELECT ${SHORT} FROM users WHERE username LIKE $1 ESCAPE '\\'
                 ORDER BY (username LIKE $2 ESCAPE '\\') DESC, last_seen DESC LIMIT 30`,
                ['%' + query.replace(/[\\%_]/g, '\\$&') + '%', query.replace(/[\\%_]/g, '\\$&') + '%']
            )
            : await q(`SELECT ${SHORT} FROM users WHERE id <> $1 ORDER BY last_seen DESC LIMIT 30`, [me ? me.id : '']);
        const following = me
            ? new Set((await q('SELECT followee FROM follows WHERE follower = $1', [me.id])).map((r) => r.followee))
            : new Set();
        res.json(rows.map((row) => ({ ...shortUser(row), isFollowing: following.has(row.id), isMe: !!me && me.id === row.id })));
    }));

    router.get('/users/:username', wrap(async (req, res) => {
        const me = await viewer(req);
        res.json(await userView(await userByName(req.params.username), me));
    }));

    router.get('/users/:username/posts', wrap(async (req, res) => {
        const me = await viewer(req);
        const user = await userByName(req.params.username, 'id');
        res.json(await postPage(req, [me ? me.id : '', user.id], 'p.user_id = $2'));
    }));

    // MARK: Программы сообщества

    // Вкладка «Сообщество» в «Моих тренировках»: свои тренировки, которые люди
    // показали в профиле, и дни их программ. Сначала свои тренировки, внутри —
    // кто заходил недавно. Себя не показываем: свои и так во вкладке «Мои».
    router.get('/programs', wrap(async (req, res) => {
        const me = await viewer(req);
        searchLimit(me ? me.id : req.ip);
        const query = text(req.query.q, 40).toLowerCase();
        const rows = await q(
            `SELECT ${SHORT}, programs FROM users
             WHERE id <> $1 AND CASE WHEN jsonb_typeof(programs) = 'array' THEN jsonb_array_length(programs) ELSE 0 END > 0
             ORDER BY last_seen DESC LIMIT 200`,
            [me ? me.id : '']
        );
        const items = [];
        for (const row of rows) {
            for (const program of programsOf(row.programs)) {
                if (!program.title || !Array.isArray(program.exercises) || program.exercises.length === 0) continue;
                if (query && !program.title.toLowerCase().includes(query)) continue;
                items.push({
                    author: shortUser(row),
                    title: program.title,
                    kind: program.kind === 'template' ? 'template' : 'program',
                    groups: program.groups || [],
                    exercises: program.exercises
                });
            }
        }
        items.sort((a, b) => (a.kind === b.kind ? 0 : a.kind === 'template' ? -1 : 1));
        res.json(items.slice(0, 100));
    }));

    async function people(req, res, sql) {
        const me = await viewer(req);
        const user = await userByName(req.params.username, 'id');
        const rows = await q(sql, [user.id]);
        const following = me
            ? new Set((await q('SELECT followee FROM follows WHERE follower = $1', [me.id])).map((r) => r.followee))
            : new Set();
        res.json(rows.map((row) => ({ ...shortUser(row), isFollowing: following.has(row.id), isMe: !!me && me.id === row.id })));
    }

    router.get('/users/:username/followers', wrap((req, res) => people(req, res,
        `SELECT ${userColumns('u')} FROM follows f JOIN users u ON u.id = f.follower WHERE f.followee = $1 ORDER BY f.created_at DESC LIMIT 200`)));

    router.get('/users/:username/following', wrap((req, res) => people(req, res,
        `SELECT ${userColumns('u')} FROM follows f JOIN users u ON u.id = f.followee WHERE f.follower = $1 ORDER BY f.created_at DESC LIMIT 200`)));

    router.post('/users/:username/follow', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const user = await userByName(req.params.username);
        if (user.id === me.id) throw new HttpError(400, 'Нельзя подписаться на себя');
        await q('INSERT INTO follows (follower, followee) VALUES ($1, $2) ON CONFLICT DO NOTHING', [me.id, user.id]);
        res.json(await userView(user, me));
    }));

    router.delete('/users/:username/follow', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const user = await userByName(req.params.username);
        await q('DELETE FROM follows WHERE follower = $1 AND followee = $2', [me.id, user.id]);
        res.json(await userView(user, me));
    }));

    // MARK: Фото

    // Тип файла без параметров из заголовка: в базу и обратно — только сам тип.
    const mediaType = (req) => String(req.get('content-type') || '').split(';')[0].trim().toLowerCase();

    // Файлы отдаются как есть всем, кто знает адрес: браузер не должен
    // угадывать в них страницу со скриптом.
    function sendMedia(res, row) {
        // Файл по одному адресу никогда не меняется — телефон кэширует его локально.
        res.set('Cache-Control', 'private, max-age=31536000, immutable');
        res.set('X-Content-Type-Options', 'nosniff');
        res.type(row.mime).send(row.data);
    }

    function validVoiceBytes(data, mime) {
        if (!Buffer.isBuffer(data) || data.length < 4) return false;
        if (mime === 'audio/mp4' || mime === 'audio/m4a' || mime === 'audio/x-m4a') {
            return data.length >= 8 && data.toString('ascii', 4, 8) === 'ftyp';
        }
        if (mime === 'audio/aac') {
            return (data[0] === 0xff && (data[1] & 0xf0) === 0xf0) || (data.length >= 8 && data.toString('ascii', 4, 8) === 'ftyp');
        }
        return false;
    }

    function validImageBytes(data, mime) {
        if (!Buffer.isBuffer(data) || data.length === 0) return false;
        if (mime === 'image/jpeg') return data.length >= 2 && data[0] === 0xff && data[1] === 0xd8;
        if (mime === 'image/png') return data.length >= 8 && data[0] === 0x89 && data[1] === 0x50 && data[2] === 0x4e && data[3] === 0x47;
        if (mime === 'image/webp') return data.length >= 12 && data.toString('ascii', 0, 4) === 'RIFF' && data.toString('ascii', 8, 12) === 'WEBP';
        if (mime === 'image/heic') return data.length >= 12 && data.toString('ascii', 4, 8) === 'ftyp';
        return false;
    }

    router.post('/images', authBeforeRaw, express.raw({ type: ['image/jpeg', 'image/png', 'image/heic', 'image/webp'], limit: MAX_IMAGE_BYTES }), wrap(async (req, res) => {
        const me = req.viewer || await requireViewer(req);
        imageLimit(me.id);
        if (!Buffer.isBuffer(req.body) || req.body.length === 0) throw new HttpError(400, 'Пустое фото');
        const mime = mediaType(req);
        if (!validImageBytes(req.body, mime)) throw new HttpError(400, 'Неподдерживаемый формат фото');
        const id = newId();
        await q('INSERT INTO images (id, owner, mime, data) VALUES ($1, $2, $3, $4)', [id, me.id, mime, req.body]);
        await q(`DELETE FROM images i WHERE i.owner = $1 AND i.created_at < now() - interval '1 hour'
            AND NOT EXISTS (SELECT 1 FROM messages m WHERE m.image = i.id)
            AND NOT EXISTS (SELECT 1 FROM users u WHERE u.avatar_id = i.id OR u.cover_id = i.id)
            AND NOT EXISTS (SELECT 1 FROM posts p WHERE p.photos ? i.id)
            AND NOT EXISTS (SELECT 1 FROM circles c WHERE c.poster = i.id)`, [me.id]);
        res.status(201).json({ id });
    }));

    // Публичные фото (аватар, обложка, пост) доступны всем; приватные фото из
    // переписок и превью кружков — только владельцу и участникам переписки.
    router.get('/images/:id', wrap(async (req, res) => {
        if (!/^[a-f0-9]{24}$/.test(req.params.id)) throw new HttpError(404, 'Нет такого фото');
        const me = await viewer(req);
        const rows = await q(
            `SELECT i.mime, i.data,
                    (EXISTS (SELECT 1 FROM users u WHERE u.avatar_id = i.id OR u.cover_id = i.id)
                     OR EXISTS (SELECT 1 FROM posts p WHERE p.photos ? i.id)) AS is_public,
                    (i.owner = $2
                     OR EXISTS (SELECT 1 FROM messages m WHERE m.image = i.id AND (m.sender = $2 OR m.recipient = $2) AND m.deleted_at IS NULL)
                     OR EXISTS (SELECT 1 FROM circles c WHERE c.poster = i.id AND c.owner = $2)
                     OR EXISTS (SELECT 1 FROM circles c JOIN messages m ON m.circle = c.id
                                WHERE c.poster = i.id AND (m.sender = $2 OR m.recipient = $2) AND m.deleted_at IS NULL)) AS is_allowed
             FROM images i
             WHERE i.id = $1`,
            [req.params.id, me ? me.id : '']
        );
        if (!rows[0] || (!rows[0].is_public && !rows[0].is_allowed)) {
            throw new HttpError(404, 'Нет такого фото');
        }
        if (!rows[0].is_public) res.set('Vary', 'Authorization');
        sendMedia(res, rows[0]);
    }));

    // Анимации доступны только для профиля; в ленту отправляется статичный постер.
    router.post('/profile-media', authBeforeRaw, express.raw({ type: ['image/gif', 'video/mp4'], limit: profileShowcase.MAX_BYTES }), wrap(async (req, res) => {
        const me = req.viewer || await requireViewer(req);
        imageLimit(me.id);
        const mime = mediaType(req);
        try { profileShowcase.validateMedia(req.body, mime, Number(req.query.durationMs)); }
        catch (error) { throw new HttpError(400, error.message); }
        const id = (mime === 'image/gif' ? 'gif-' : 'video-') + newId();
        await q('INSERT INTO profile_media (id, owner, mime, data) VALUES ($1, $2, $3, $4)', [id, me.id, mime, req.body]);
        await q(`DELETE FROM profile_media m WHERE m.owner = $1 AND m.created_at < now() - interval '1 hour'
            AND NOT EXISTS (SELECT 1 FROM users u WHERE u.avatar_motion = m.id OR u.cover_motion = m.id)`, [me.id]);
        res.status(201).json({ id });
    }));
    router.get('/profile-media/:id', wrap(async (req, res) => {
        if (!/^(gif|video)-[a-f0-9]{24}$/.test(req.params.id)) throw new HttpError(404, 'Анимация не найдена');
        const [media] = await q('SELECT mime, data FROM profile_media WHERE id = $1', [req.params.id]);
        if (!media) throw new HttpError(404, 'Анимация не найдена');
        profileShowcase.sendMedia(req, res, media);
    }));

    // MARK: Голосовые

    // Длительность и волна — в адресе: тело запроса целиком занято звуком.
    router.post('/voices', authBeforeRaw, express.raw({ type: ['audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac'], limit: MAX_VOICE_BYTES }), wrap(async (req, res) => {
        const me = req.viewer || await requireViewer(req);
        voiceLimit(me.id);
        if (!Buffer.isBuffer(req.body) || req.body.length === 0) throw new HttpError(400, 'Пустое голосовое');
        const voiceMime = mediaType(req);
        if (!validVoiceBytes(req.body, voiceMime)) throw new HttpError(400, 'Неподдерживаемый формат голосового');
        const durationMs = Math.round(Number(req.query.durationMs));
        if (!Number.isFinite(durationMs) || durationMs < 300) throw new HttpError(400, 'Слишком короткое голосовое');
        if (durationMs > MAX_VOICE_MS) throw new HttpError(400, 'Голосовое — не длиннее минуты');
        const waveform = /^[0-9a-f]{0,64}$/.test(String(req.query.waveform || '')) ? String(req.query.waveform || '') : '';
        const id = newId();
        await q(
            'INSERT INTO voices (id, owner, mime, duration_ms, waveform, data) VALUES ($1, $2, $3, $4, $5, $6)',
            [id, me.id, voiceMime, durationMs, waveform, req.body]
        );
        await q(`DELETE FROM voices v WHERE v.owner = $1 AND v.created_at < now() - interval '1 hour'
            AND NOT EXISTS (SELECT 1 FROM messages m WHERE m.voice = v.id)`, [me.id]);
        res.status(201).json({ id, durationMs, waveform });
    }));

    router.get('/voices/:id', wrap(async (req, res) => {
        const me = await requireViewer(req);
        if (!/^[a-f0-9]{24}$/.test(req.params.id)) throw new HttpError(404, 'Нет такого голосового');
        const rows = await q(
            `SELECT v.mime, v.data FROM voices v
             WHERE v.id = $1
               AND (v.owner = $2 OR EXISTS (
                   SELECT 1 FROM messages m
                   WHERE m.voice = v.id AND (m.sender = $2 OR m.recipient = $2) AND m.deleted_at IS NULL
               ))`,
            [req.params.id, me.id]
        );
        if (!rows[0]) throw new HttpError(404, 'Нет такого голосового');
        sendMedia(res, rows[0]);
    }));

    // MARK: Видеосообщения-кружки

    async function cleanupOrphanCircles() {
        const orphans = await q(
            `DELETE FROM circles WHERE id IN (
                 SELECT c.id FROM circles c
                 WHERE c.created_at < now() - interval '1 hour'
                   AND NOT EXISTS (SELECT 1 FROM messages m WHERE m.circle = c.id)
                 LIMIT 50
             ) RETURNING id, poster`
        );
        for (const orphan of orphans) {
            await circles.unlinkQuiet(circlesDir, orphan.id);
            if (orphan.poster) await dropImageIfUnused(orphan.poster);
        }
        await circles.cleanupTempFiles(circlesDir);
    }

    // Периодическая уборка осиротевших кружков, .tmp-файлов и протухших подбадриваний.
    if (pool) {
        const sweepTimer = setInterval(() => {
            if (!ready) return;
            cleanupOrphanCircles().catch(() => {});
            q("DELETE FROM live_cheers WHERE created_at < now() - interval '10 minutes'").catch(() => {});
        }, 30 * 60 * 1000);
        if (typeof sweepTimer.unref === 'function') sweepTimer.unref();
    }

    // Потоковая запись прямо на диск: сервер с 1 ГБ ОЗУ не держит многомегабайтный MP4 в памяти.
    router.post('/circles', authBeforeRaw, wrap(async (req, res) => {
        const me = req.viewer || await requireViewer(req);
        circleLimit(me.id);
        const circleMime = mediaType(req);
        if (circleMime !== 'video/mp4') throw new HttpError(400, 'Неподдерживаемый формат кружка');
        const durationMs = Math.round(Number(req.query.durationMs));
        if (!Number.isFinite(durationMs) || durationMs < circles.MIN_CIRCLE_MS) throw new HttpError(400, 'Слишком короткий кружок');
        if (durationMs > circles.MAX_CIRCLE_MS) throw new HttpError(400, 'Кружок — не длиннее минуты');
        const poster = req.query.poster ? imageIds([req.query.poster])[0] || null : null;
        if (req.query.poster && !poster) throw new HttpError(400, 'Превью не найдено');
        if (poster && !(await q('SELECT 1 FROM images WHERE id = $1 AND owner = $2', [poster, me.id]))[0]) {
            throw new HttpError(400, 'Превью не найдено');
        }
        const [{ total_bytes: usedBytes }] = await q('SELECT COALESCE(SUM(size_bytes), 0)::bigint AS total_bytes FROM circles');
        if (Number(usedBytes) >= circles.MAX_TOTAL_BYTES) {
            await cleanupOrphanCircles().catch(() => {});
            const [{ total_bytes: afterBytes }] = await q('SELECT COALESCE(SUM(size_bytes), 0)::bigint AS total_bytes FROM circles');
            if (Number(afterBytes) >= circles.MAX_TOTAL_BYTES) {
                throw new HttpError(507, 'Хранилище видеосообщений заполнено');
            }
        }
        const id = newId();
        let sizeBytes = 0;
        try {
            ({ sizeBytes } = await circles.saveStream(req, circlesDir, id));
        } catch (err) {
            if (err && err.status) throw new HttpError(err.status, err.message);
            throw err;
        }
        try {
            await q(
                'INSERT INTO circles (id, owner, mime, duration_ms, size_bytes, poster) VALUES ($1, $2, $3, $4, $5, $6)',
                [id, me.id, circleMime, durationMs, sizeBytes, poster]
            );
        } catch (err) {
            await circles.unlinkQuiet(circlesDir, id);
            throw err;
        }
        await cleanupOrphanCircles().catch(() => {});
        res.status(201).json({ id, durationMs, poster });
    }));

    router.get('/circles/:id', wrap(async (req, res) => {
        const me = await requireViewer(req);
        if (!circles.ID_RE.test(req.params.id)) throw new HttpError(404, 'Нет такого кружка');
        const rows = await q(
            `SELECT c.id, c.mime FROM circles c
             WHERE c.id = $1
               AND (c.owner = $2 OR EXISTS (
                   SELECT 1 FROM messages m
                   WHERE m.circle = c.id AND (m.sender = $2 OR m.recipient = $2) AND m.deleted_at IS NULL
               ))`,
            [req.params.id, me.id]
        );
        if (!rows[0]) throw new HttpError(404, 'Нет такого кружка');
        try {
            await circles.sendStream(req, res, circlesDir, rows[0].id, rows[0].mime);
        } catch (err) {
            if (err && err.status) throw new HttpError(err.status, err.message);
            throw err;
        }
    }));

    // MARK: Посты

    router.post('/posts', wrap(async (req, res) => {
        const me = await requireViewer(req);
        postLimit(me.id);
        const body = req.body || {};
        const clientId = text(body.clientId, 64) || newId();
        const photos = imageIds(body.photos);
        if (photos.length > 0) {
            const owned = await q('SELECT id FROM images WHERE owner = $1 AND id = ANY($2)', [me.id, photos]);
            if (owned.length !== photos.length) throw new HttpError(400, 'Фото не найдено');
        }
        const effort = number(body.effort, 1, 10);
        const workout = workoutOf(jsonLimited(body.workout, 64_000, {}));
        // Совместная тренировка — пост «вместе с»; напарник отмечается закончившим.
        let partner = null;
        let togetherSession = null;
        if (body.together) {
            togetherSession = (await q(
                `SELECT * FROM together WHERE id = $1 AND (inviter = $2 OR invitee = $2)
                 AND status IN ('accepted', 'ended') AND responded_at > $3`,
                [String(body.together), me.id, new Date(Date.now() - 2 * TOGETHER_TTL_MS)]
            ))[0] || null;
            if (togetherSession) {
                partner = togetherSession.inviter === me.id ? togetherSession.invitee : togetherSession.inviter;
            }
        }
        const inserted = await q(
            `INSERT INTO posts (id, user_id, client_id, title, description, duration_seconds, volume_kg, sets, effort, photos, workout, partner)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
             ON CONFLICT (user_id, client_id) DO NOTHING RETURNING id`,
            [
                newId(), me.id, clientId,
                text(body.title, 80) || 'Тренировка',
                text(body.description, 1000),
                Math.round(number(body.durationSeconds, 0, 86_400) || 0),
                number(body.volumeKg, 0, 1_000_000) || 0,
                Math.round(number(body.sets, 0, 1000) || 0),
                effort === null ? null : Math.round(effort),
                JSON.stringify(photos),
                JSON.stringify(workout),
                partner
            ]
        );
        if (inserted[0] && togetherSession) await markDone(togetherSession, me);
        // Повтор той же публикации (обрыв связи после отправки) возвращает уже созданный пост.
        const existing = inserted[0]
            ? inserted[0]
            : (await q('SELECT id FROM posts WHERE user_id = $1 AND client_id = $2', [me.id, clientId]))[0];
        if (!existing) throw new HttpError(409, 'Публикация уже удалена');
        const rows = await q(`${POST_SELECT} WHERE p.id = $2`, [me.id, existing.id]);
        if (!rows[0]) throw new HttpError(409, 'Публикация уже удалена');
        res.status(inserted[0] ? 201 : 200).json(postView(rows[0]));
    }));

    router.get('/posts/saved', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const limit = limitParam(req.query.limit, PAGE, 50);
        const cursor = readCursor(req.query.before);
        const params = [me.id];
        let range;
        if (cursor) {
            params.push(...cursor);
            range = `(sp.created_at, p.id) < ($${params.length - 1}::timestamptz, $${params.length})`;
        } else {
            params.push(timeParam(req.query.before) || new Date(Date.now() + 60_000));
            range = `sp.created_at < $${params.length}`;
        }
        params.push(limit);
        const rows = await q(
            `SELECT p.*, ${cursorTime('sp.created_at')} AS page_time, u.username, u.avatar_id, u.stats->'level' AS author_level,
                (SELECT count(*) FROM likes l WHERE l.post_id = p.id)::int AS like_count,
                (SELECT count(*) FROM comments c WHERE c.post_id = p.id)::int AS comment_count,
                EXISTS (SELECT 1 FROM likes l WHERE l.post_id = p.id AND l.user_id = $1) AS liked,
                TRUE AS saved,
                pu.username AS partner_username, pu.avatar_id AS partner_avatar
             FROM saved_posts sp
             JOIN posts p ON p.id = sp.post_id
             JOIN users u ON u.id = p.user_id
             LEFT JOIN users pu ON pu.id = p.partner
             WHERE sp.user_id = $1 AND ${range}
             ORDER BY sp.created_at DESC, p.id DESC LIMIT $${params.length}`,
            params
        );
        res.json(pageResult(rows, limit));
    }));

    router.get('/posts/:id', wrap(async (req, res) => {
        const me = await viewer(req);
        const rows = await q(`${POST_SELECT} WHERE p.id = $2`, [me ? me.id : '', req.params.id]);
        if (!rows[0]) throw new HttpError(404, 'Пост удалён');
        res.json(postView(rows[0]));
    }));

    router.patch('/posts/:id', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const current = (await q('SELECT id, title, description, effort, photos FROM posts WHERE id = $1 AND user_id = $2', [req.params.id, me.id]))[0];
        if (!current) throw new HttpError(404, 'Пост не найден');
        const body = req.body || {};
        const nextTitle = body.title !== undefined ? (text(body.title, 80) || 'Тренировка') : current.title;
        const nextDescription = body.description !== undefined ? text(body.description, 1000) : current.description;
        let nextEffort = current.effort;
        if (body.effort !== undefined) {
            if (body.effort === null) {
                nextEffort = null;
            } else {
                const parsed = number(body.effort, 1, 10);
                nextEffort = parsed === null ? null : Math.round(parsed);
            }
        }
        const existingPhotos = imageIds(current.photos);
        let nextPhotos = existingPhotos;
        let removedPhotos = [];
        if (body.photos !== undefined) {
            nextPhotos = imageIds(body.photos);
            const existingSet = new Set(existingPhotos);
            const added = nextPhotos.filter((id) => !existingSet.has(id));
            if (added.length > 0) {
                const owned = await q('SELECT id FROM images WHERE owner = $1 AND id = ANY($2)', [me.id, added]);
                if (owned.length !== added.length) throw new HttpError(400, 'Фото не найдено');
            }
            const nextSet = new Set(nextPhotos);
            removedPhotos = existingPhotos.filter((id) => !nextSet.has(id));
        }
        await q(
            `UPDATE posts
             SET title = $1, description = $2, effort = $3, photos = $4, edited_at = now()
             WHERE id = $5 AND user_id = $6`,
            [nextTitle, nextDescription, nextEffort, JSON.stringify(nextPhotos), current.id, me.id]
        );
        for (const photo of removedPhotos) await dropImageIfUnused(photo);
        const rows = await q(`${POST_SELECT} WHERE p.id = $2`, [me.id, current.id]);
        if (!rows[0]) throw new HttpError(404, 'Пост удалён');
        res.json(postView(rows[0]));
    }));

    router.delete('/posts/:id', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const deleted = await postModeration.deletePost(pool, req.params.id, me.id);
        if (!deleted) throw new HttpError(404, 'Пост не найден');
        // Фото поста могло стоять и на аватарке или уйти в переписку — такое остаётся.
        for (const photo of imageIds(deleted.photos)) await dropImageIfUnused(photo);
        res.json({ success: true });
    }));

    router.get('/feed', wrap(async (req, res) => {
        const me = await viewer(req);
        const following = req.query.scope === 'following';
        if (following && !me) throw new HttpError(401, 'Нужно войти в профиль STRAIN');
        const filter = following
            ? '(p.user_id = $1 OR p.user_id IN (SELECT followee FROM follows WHERE follower = $1))'
            : 'TRUE';
        res.json(await postPage(req, [me ? me.id : ''], filter));
    }));

    router.post('/posts/:id/like', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        await q('INSERT INTO likes (post_id, user_id) SELECT id, $2 FROM posts WHERE id = $1 ON CONFLICT DO NOTHING', [req.params.id, me.id]);
        const rows = await q(`${POST_SELECT} WHERE p.id = $2`, [me.id, req.params.id]);
        if (!rows[0]) throw new HttpError(404, 'Пост удалён');
        res.json(postView(rows[0]));
    }));

    router.delete('/posts/:id/like', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        await q('DELETE FROM likes WHERE post_id = $1 AND user_id = $2', [req.params.id, me.id]);
        const rows = await q(`${POST_SELECT} WHERE p.id = $2`, [me.id, req.params.id]);
        if (!rows[0]) throw new HttpError(404, 'Пост удалён');
        res.json(postView(rows[0]));
    }));

    router.post('/posts/:id/save', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        await q('INSERT INTO saved_posts (post_id, user_id) SELECT id, $2 FROM posts WHERE id = $1 ON CONFLICT DO NOTHING', [req.params.id, me.id]);
        const rows = await q(`${POST_SELECT} WHERE p.id = $2`, [me.id, req.params.id]);
        if (!rows[0]) throw new HttpError(404, 'Пост удалён');
        res.json(postView(rows[0]));
    }));

    router.delete('/posts/:id/save', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        await q('DELETE FROM saved_posts WHERE post_id = $1 AND user_id = $2', [req.params.id, me.id]);
        const rows = await q(`${POST_SELECT} WHERE p.id = $2`, [me.id, req.params.id]);
        if (!rows[0]) throw new HttpError(404, 'Пост удалён');
        res.json(postView(rows[0]));
    }));

    // MARK: Комментарии

    const commentView = (row) => ({
        id: row.id,
        postId: row.post_id,
        author: { id: row.user_id, username: row.username, avatar: row.avatar_id },
        text: row.text,
        replyTo: row.reply_to || null,
        replyToUsername: row.reply_to_username || null,
        createdAt: new Date(row.created_at).getTime()
    });

    const COMMENT_SELECT = `
        SELECT c.*, u.username, u.avatar_id, r.username AS reply_to_username
        FROM comments c JOIN users u ON u.id = c.user_id LEFT JOIN users r ON r.id = c.reply_to_user`;

    router.get('/posts/:id/comments', wrap(async (req, res) => {
        const rows = await q(`${COMMENT_SELECT} WHERE c.post_id = $1 ORDER BY c.created_at ASC LIMIT 500`, [req.params.id]);
        res.json(rows.map(commentView));
    }));

    // replyTo — комментарий, на который отвечают. Ответ встаёт в ветку его
    // корневого комментария: ветки в одну глубину, как в Instagram.
    router.post('/posts/:id/comments', wrap(async (req, res) => {
        const me = await requireViewer(req);
        commentLimit(me.id);
        const body = text(req.body && req.body.text, 500);
        if (!body) throw new HttpError(400, 'Пустой комментарий');
        let root = null;
        let replyUser = null;
        const replyTo = req.body && req.body.replyTo;
        if (replyTo) {
            const target = (await q('SELECT id, reply_to, user_id FROM comments WHERE id = $1 AND post_id = $2', [String(replyTo), req.params.id]))[0];
            if (!target) throw new HttpError(404, 'Комментарий удалён');
            root = target.reply_to || target.id;
            replyUser = target.user_id;
        }
        let rows;
        try {
            rows = await q(
                `INSERT INTO comments (id, post_id, user_id, text, reply_to, reply_to_user)
                 SELECT $1, id, $3, $4, $5, $6 FROM posts WHERE id = $2 RETURNING id`,
                [newId(), req.params.id, me.id, body, root, replyUser]
            );
        } catch (error) {
            if (error && error.code === '23503') throw new HttpError(404, 'Комментарий удалён');
            throw error;
        }
        if (!rows[0]) throw new HttpError(404, 'Пост удалён');
        const created = await q(`${COMMENT_SELECT} WHERE c.id = $1`, [rows[0].id]);
        if (!created[0]) throw new HttpError(404, 'Комментарий не найден');
        res.status(201).json(commentView(created[0]));
    }));

    // Комментарий удаляет его автор или хозяин поста.
    router.delete('/comments/:id', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const rows = await q(
            `DELETE FROM comments c USING posts p WHERE c.id = $1 AND p.id = c.post_id
             AND (c.user_id = $2 OR p.user_id = $2) RETURNING c.id`,
            [req.params.id, me.id]
        );
        if (!rows[0]) throw new HttpError(404, 'Комментарий не найден');
        res.json({ success: true });
    }));

    // MARK: Личные сообщения

    // Реакции в ответе: какие, сколько и стоит ли среди них своя.
    function reactionsView(reactions, me) {
        const counts = new Map();
        for (const [user, emoji] of Object.entries(reactions || {})) {
            const entry = counts.get(emoji) || { emoji, count: 0, mine: false };
            entry.count += 1;
            if (user === me.id) entry.mine = true;
            counts.set(emoji, entry);
        }
        return [...counts.values()];
    }

    const messageView = (row, me) => (row.deleted_at
        ? { id: row.id, deleted: true, fromMe: row.sender === me.id, createdAt: new Date(row.created_at).getTime(), updatedAt: new Date(row.updated_at || row.created_at).getTime(), text: '' }
        : {
            id: row.id,
            // Свой clientId — чтобы приложение узнало сообщение из своей очереди
            // неотправленных, даже если ответ на отправку потерялся.
            clientId: row.sender === me.id ? row.client_id || null : null,
            text: row.text,
            image: row.image || null,
            voice: row.voice
                ? { id: row.voice, durationMs: Number(row.v_duration) || 0, waveform: row.v_waveform || '' }
                : null,
            circle: row.circle
                ? { id: row.circle, durationMs: Number(row.c_duration) || 0, poster: row.c_poster || null }
                : null,
            workout: chatWorkoutOf(row.workout),
            fromMe: row.sender === me.id,
            createdAt: new Date(row.created_at).getTime(),
            updatedAt: new Date(row.updated_at || row.created_at).getTime(),
            read: row.read_at !== null,
            heard: !!row.heard_at,
            edited: !!row.edited_at,
            forwarded: row.forwarded ? { username: row.forward_username || null } : null,
            reactions: reactionsView(row.reactions, me),
            invite: row.together && row.t_status
                ? {
                    id: row.together,
                    status: togetherStatus({
                        status: row.t_status, created_at: row.t_created, responded_at: row.t_responded,
                        inviter_done: row.t_inviter_done, invitee_done: row.t_invitee_done
                    }),
                    fromMe: row.sender === me.id
                }
                : null,
            replyTo: row.reply_id
                ? {
                    id: row.reply_id,
                    text: row.reply_deleted ? '' : row.reply_text,
                    image: row.reply_deleted ? null : row.reply_image,
                    voice: !row.reply_deleted && !!row.reply_voice,
                    circle: !row.reply_deleted && !!row.reply_circle,
                    fromMe: row.reply_sender === me.id
                }
                : null
        });

    const MESSAGE_SELECT = `
        SELECT m.*, ${cursorTime('m.created_at')} AS page_time, ${cursorTime('m.updated_at')} AS change_time,
               r.id AS reply_id, r.text AS reply_text, r.image AS reply_image, r.voice AS reply_voice, r.circle AS reply_circle,
               r.sender AS reply_sender, r.deleted_at IS NOT NULL AS reply_deleted,
               t.status AS t_status, t.created_at AS t_created, t.responded_at AS t_responded,
               t.inviter_done AS t_inviter_done, t.invitee_done AS t_invitee_done,
               v.duration_ms AS v_duration, v.waveform AS v_waveform,
               c.duration_ms AS c_duration, c.poster AS c_poster,
               f.username AS forward_username
        FROM messages m LEFT JOIN messages r ON r.id = m.reply_to LEFT JOIN together t ON t.id = m.together
        LEFT JOIN voices v ON v.id = m.voice LEFT JOIN circles c ON c.id = m.circle LEFT JOIN users f ON f.id = m.forward_from`;

    // Фото и звук сообщения могли переслать дальше — удаляем их, только когда
    // на них больше не ссылается ни одно сообщение, профиль или пост.
    const dropImageIfUnused = (id) => q(
        `DELETE FROM images WHERE id = $1
         AND NOT EXISTS (SELECT 1 FROM messages WHERE image = $1)
         AND NOT EXISTS (SELECT 1 FROM users WHERE avatar_id = $1 OR cover_id = $1)
         AND NOT EXISTS (SELECT 1 FROM posts WHERE photos ? $1)
         AND NOT EXISTS (SELECT 1 FROM circles WHERE poster = $1)`,
        [id]
    );
    const dropVoiceIfUnused = (id) => q('DELETE FROM voices WHERE id = $1 AND NOT EXISTS (SELECT 1 FROM messages WHERE voice = $1)', [id]);
    async function dropCircleIfUnused(id) {
        const removed = await q(
            'DELETE FROM circles WHERE id = $1 AND NOT EXISTS (SELECT 1 FROM messages WHERE circle = $1) RETURNING id, poster',
            [id]
        );
        for (const row of removed) {
            await circles.unlinkQuiet(circlesDir, row.id);
            if (row.poster) await dropImageIfUnused(row.poster);
        }
    }
    // Ответы на изменённое или удалённое сообщение: их цитата обновится у обоих.
    const touchReplies = (id) => q('UPDATE messages SET updated_at = now() WHERE reply_to = $1', [id]);

    const UNREAD_SQL = 'SELECT count(*) FROM messages WHERE recipient = $1 AND read_at IS NULL AND deleted_at IS NULL';

    async function unreadCount(me) {
        const [row] = await q(`SELECT (${UNREAD_SQL})::int AS count`, [me.id]);
        return row.count;
    }

    // Переписка двоих — в том же виде, что индекс messages_pair: иначе база
    // не может им воспользоваться и перебирает все сообщения обоих.
    const PAIR_SQL = `LEAST(m.sender, m.recipient) = LEAST($1::text, $2::text)
        AND GREATEST(m.sender, m.recipient) = GREATEST($1::text, $2::text)`;

    // Переписки: с кем, последнее сообщение и сколько не прочитано.
    router.get('/chats', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const rows = await q(
            `SELECT DISTINCT ON (other) other, m.*,
                    r.id AS reply_id, r.text AS reply_text, r.image AS reply_image, r.voice AS reply_voice, r.circle AS reply_circle,
                    r.sender AS reply_sender, r.deleted_at IS NOT NULL AS reply_deleted,
                    t.status AS t_status, t.created_at AS t_created, t.responded_at AS t_responded,
                    t.inviter_done AS t_inviter_done, t.invitee_done AS t_invitee_done,
                    v.duration_ms AS v_duration, v.waveform AS v_waveform,
                    c.duration_ms AS c_duration, c.poster AS c_poster,
                    f.username AS forward_username
             FROM (SELECT *, CASE WHEN sender = $1 THEN recipient ELSE sender END AS other
                   FROM messages WHERE (sender = $1 OR recipient = $1) AND deleted_at IS NULL) m
             LEFT JOIN messages r ON r.id = m.reply_to
             LEFT JOIN together t ON t.id = m.together
             LEFT JOIN voices v ON v.id = m.voice
             LEFT JOIN circles c ON c.id = m.circle
             LEFT JOIN users f ON f.id = m.forward_from
             ORDER BY other, m.created_at DESC, m.id DESC`,
            [me.id]
        );
        if (rows.length === 0) return res.json({ chats: [], unread: 0 });
        const others = rows.map((row) => row.other);
        const users = new Map((await q(`SELECT ${SHORT} FROM users WHERE id = ANY($1)`, [others])).map((u) => [u.id, u]));
        const unread = new Map((await q(
            `SELECT sender, count(*)::int AS count FROM messages
             WHERE recipient = $1 AND read_at IS NULL AND deleted_at IS NULL GROUP BY sender`,
            [me.id]
        )).map((row) => [row.sender, row.count]));
        const chats = rows
            .filter((row) => users.has(row.other))
            .sort((a, b) => b.created_at - a.created_at)
            .map((row) => ({
                user: shortUser(users.get(row.other)),
                last: messageView(row, me),
                unread: unread.get(row.other) || 0,
                live: liveView(users.get(row.other))
            }));
        res.json({ chats, unread: chats.reduce((sum, chat) => sum + chat.unread, 0) });
    }));

    router.get('/chats/unread', wrap(async (req, res) => {
        const me = await requireViewer(req);
        res.json({ unread: await unreadCount(me) });
    }));

    // Кто сейчас печатает кому: в памяти сервера, этого хватает на несколько секунд.
    const typing = new Map();

    router.post('/chats/:username/typing', wrap(async (req, res) => {
        const me = await requireViewer(req);
        typingLimit(me.id);
        const other = await userByName(req.params.username, 'id');
        typing.set(`${me.id}:${other.id}`, Date.now());
        if (typing.size > 5000) {
            const now = Date.now();
            for (const [key, at] of typing) if (now - at > TYPING_TTL_MS) typing.delete(key);
            if (typing.size > 5000) typing.clear();
        }
        res.json({ success: true });
    }));

    // Поиск сообщений в конкретной переписке по всей истории (не отмечая прочитанным).
    router.get('/chats/:username/search', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const other = await userByName(req.params.username, SHORT);
        const queryText = text(req.query.q, 120);
        if (!queryText) return res.json({ messages: [], next: null, nextCursor: null });
        const limit = limitParam(req.query.limit, 30, 50);
        const before = timeParam(req.query.before);
        const olderCursor = readCursor(req.query.before);
        const pattern = `%${queryText.replace(/[\\%_]/g, '\\$&')}%`;
        const params = [me.id, other.id, limit, pattern];
        let range = '';
        if (olderCursor) {
            params.push(...olderCursor);
            range = `AND (m.created_at, m.id) < ($${params.length - 1}::timestamptz, $${params.length})`;
        } else if (before) {
            params.push(before);
            range = `AND date_trunc('milliseconds', m.created_at) < $${params.length}`;
        }
        const rows = await q(
            `${MESSAGE_SELECT}
             WHERE ${PAIR_SQL} AND m.deleted_at IS NULL AND m.text ILIKE $4 ESCAPE '\\' ${range}
             ORDER BY m.created_at DESC, m.id DESC LIMIT $3`,
            params
        );
        const last = rows[rows.length - 1];
        const messages = rows.map((row) => messageView(row, me));
        res.json({
            messages,
            next: rows.length === limit ? messages[messages.length - 1].createdAt : null,
            nextCursor: rows.length === limit ? writeCursor(last.page_time, last.id) : null
        });
    }));

    // Вложения переписки: фото, кружки, голосовые или всё сразу.
    router.get('/chats/:username/media', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const other = await userByName(req.params.username, SHORT);
        const kind = String(req.query.kind || 'all').toLowerCase();
        const filterSql = kind === 'photo' ? 'AND m.image IS NOT NULL'
            : kind === 'circle' ? 'AND m.circle IS NOT NULL'
                : kind === 'voice' ? 'AND m.voice IS NOT NULL'
                    : 'AND (m.image IS NOT NULL OR m.circle IS NOT NULL OR m.voice IS NOT NULL)';
        const limit = limitParam(req.query.limit, 30, 60);
        const before = timeParam(req.query.before);
        const olderCursor = readCursor(req.query.before);
        const params = [me.id, other.id, limit];
        let range = '';
        if (olderCursor) {
            params.push(...olderCursor);
            range = `AND (m.created_at, m.id) < ($${params.length - 1}::timestamptz, $${params.length})`;
        } else if (before) {
            params.push(before);
            range = `AND date_trunc('milliseconds', m.created_at) < $${params.length}`;
        }
        const rows = await q(
            `${MESSAGE_SELECT}
             WHERE ${PAIR_SQL} AND m.deleted_at IS NULL ${filterSql} ${range}
             ORDER BY m.created_at DESC, m.id DESC LIMIT $3`,
            params
        );
        const last = rows[rows.length - 1];
        const messages = rows.map((row) => messageView(row, me));
        res.json({
            messages,
            next: rows.length === limit ? messages[messages.length - 1].createdAt : null,
            nextCursor: rows.length === limit ? writeCursor(last.page_time, last.id) : null
        });
    }));

    // Сообщения переписки, новые первыми; открытая переписка помечается прочитанной.
    // `since` — всё, что появилось или поменялось (реакции, прочтение, удаление)
    // начиная с `serverTime` прошлого ответа.
    router.get('/chats/:username/messages', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const other = await userByName(req.params.username, SHORT);
        const serverTime = Date.now();
        const before = timeParam(req.query.before);
        const olderCursor = readCursor(req.query.before);
        const after = timeParam(req.query.after);
        const since = timeParam(req.query.since);
        const limit = limitParam(req.query.limit, 50, 100);
        const pagedChanges = Boolean(since && req.query.changes === '1');
        const changeCursor = pagedChanges ? readCursor(req.query.changeCursor) : null;
        const params = [me.id, other.id, pagedChanges ? limit + 1 : limit];
        // Время в ответе — в миллисекундах, а в базе — в микросекундах: сравниваем
        // по миллисекундам, иначе «новее, чем последнее» вернуло бы его же.
        let range = 'AND m.deleted_at IS NULL';
        if (since) {
            params.push(since);
            range = `AND m.updated_at >= $${params.length}`;
            if (changeCursor) {
                params.push(...changeCursor);
                range += ` AND (m.updated_at, m.id) > ($${params.length - 1}::timestamptz, $${params.length})`;
            }
        } else if (after) {
            params.push(after);
            range = `AND m.deleted_at IS NULL AND date_trunc('milliseconds', m.created_at) > $${params.length}`;
        } else if (olderCursor) {
            params.push(...olderCursor);
            range = `AND m.deleted_at IS NULL AND (m.created_at, m.id) < ($${params.length - 1}::timestamptz, $${params.length})`;
        } else if (before) {
            params.push(before);
            range = `AND m.deleted_at IS NULL AND date_trunc('milliseconds', m.created_at) < $${params.length}`;
        }
        const order = pagedChanges ? 'm.updated_at, m.id' : 'm.created_at DESC, m.id DESC';
        const [{ db_now: dbNow }] = await q('SELECT (extract(epoch from now()) * 1000)::bigint AS db_now');
        const dbNowMs = Number(dbNow) || Date.now();
        const rows = await q(
            `${MESSAGE_SELECT}
             WHERE ${PAIR_SQL} ${range}
             ORDER BY ${order} LIMIT $3`,
            params
        );
        const responseTime = Date.now();
        const moreChanges = pagedChanges && rows.length > limit;
        if (moreChanges) rows.pop();
        if (!before && !olderCursor && !moreChanges) {
            await q(
                `UPDATE messages SET read_at = now(), updated_at = now()
                 WHERE sender = $1 AND recipient = $2 AND read_at IS NULL AND deleted_at IS NULL
                 AND created_at <= to_timestamp($3 / 1000.0)`,
                [other.id, me.id, dbNowMs]
            );
        }
        const last = rows[rows.length - 1];
        const messages = rows.map((row) => messageView(row, me));
        const typedAt = typing.get(`${other.id}:${me.id}`) || 0;
        res.json({
            user: shortUser(other),
            messages,
            next: !since && rows.length === limit ? messages[messages.length - 1].createdAt : null,
            nextCursor: !since && rows.length === limit ? writeCursor(last.page_time, last.id) : null,
            changeCursor: moreChanges ? writeCursor(last.change_time, last.id) : null,
            // С запасом от времени БД до SELECT: часы базы и сервера могут чуть расходиться,
            // а повтор уже полученного приложение просто заменит тем же.
            serverTime: Math.max(0, dbNowMs - SINCE_OVERLAP_MS),
            typing: responseTime - typedAt < TYPING_TTL_MS,
            lastSeen: new Date(other.last_seen).getTime(),
            live: liveView(other)
        });
    }));

    router.post('/chats/:username/messages', wrap(async (req, res) => {
        const me = await requireViewer(req);
        messageLimit(me.id);
        const other = await userByName(req.params.username, 'id');
        if (other.id === me.id) throw new HttpError(400, 'Нельзя написать самому себе');
        let body = text(req.body && req.body.text, 2000);
        // Фото, голосовое и кружок — только свои, загруженные через /images, /voices и /circles.
        let image = imageIds([req.body && req.body.image])[0] || null;
        let voice = imageIds([req.body && req.body.voice])[0] || null;
        let circle = imageIds([req.body && req.body.circle])[0] || null;
        let workout = chatWorkout(req.body && req.body.workout);
        // Пересылка: содержимое берём из сообщения, которое видно отправителю,
        // а «от кого» — от автора самого первого сообщения цепочки.
        let forwardFrom = null;
        const forward = req.body && req.body.forward ? String(req.body.forward) : null;
        if (forward) {
            const source = (await q(
                'SELECT * FROM messages WHERE id = $1 AND deleted_at IS NULL AND (sender = $2 OR recipient = $2)',
                [forward, me.id]
            ))[0];
            if (!source) throw new HttpError(404, 'Сообщение удалено');
            if (source.together) throw new HttpError(400, 'Приглашение нельзя переслать');
            ({ text: body, image, voice, circle, workout } = source);
            forwardFrom = source.forwarded ? source.forward_from : source.sender;
        }
        if (!body && !image && !voice && !circle && !workout) throw new HttpError(400, 'Пустое сообщение');
        if (!forward && image && !(await q('SELECT 1 FROM images WHERE id = $1 AND owner = $2', [image, me.id]))[0]) {
            throw new HttpError(400, 'Фото не найдено');
        }
        if (!forward && voice && !(await q('SELECT 1 FROM voices WHERE id = $1 AND owner = $2', [voice, me.id]))[0]) {
            throw new HttpError(400, 'Голосовое не найдено');
        }
        if (!forward && circle && !(await q('SELECT 1 FROM circles WHERE id = $1 AND owner = $2', [circle, me.id]))[0]) {
            throw new HttpError(400, 'Кружок не найден');
        }
        // Ответить можно только на сообщение из этой же переписки.
        let replyTo = null;
        if (!forward && req.body && req.body.replyTo) {
            const target = (await q(
                `SELECT id FROM messages WHERE id = $1 AND deleted_at IS NULL
                 AND ((sender = $2 AND recipient = $3) OR (sender = $3 AND recipient = $2))`,
                [String(req.body.replyTo), me.id, other.id]
            ))[0];
            if (!target) throw new HttpError(404, 'Сообщение удалено');
            replyTo = target.id;
        }
        const clientId = text(req.body && req.body.clientId, 64) || null;
        const inserted = await q(
            `INSERT INTO messages (id, sender, recipient, client_id, text, image, voice, circle, reply_to, workout, forwarded, forward_from)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
             ON CONFLICT (sender, client_id) DO NOTHING RETURNING id`,
            [
                newId(), me.id, other.id, clientId, body, image, voice, circle, replyTo,
                workout ? JSON.stringify(workout) : null, !!forward, forwardFrom
            ]
        );
        typing.delete(`${me.id}:${other.id}`);
        // Повтор отправки после обрыва связи возвращает уже созданное сообщение.
        const existing = inserted[0]
            ? inserted[0]
            : (await q('SELECT id, deleted_at FROM messages WHERE sender = $1 AND recipient = $2 AND client_id = $3', [me.id, other.id, clientId]))[0];
        if (!existing || existing.deleted_at) throw new HttpError(409, 'Сообщение уже удалено');
        const row = (await q(`${MESSAGE_SELECT} WHERE m.id = $1`, [existing.id]))[0];
        if (!row) throw new HttpError(409, 'Сообщение уже удалено');
        res.status(inserted[0] ? 201 : 200).json(messageView(row, me));
    }));

    // Реакция на сообщение: одна от человека, повтор той же — снимает её.
    router.post('/messages/:id/react', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const emoji = req.body && req.body.emoji ? String(req.body.emoji) : null;
        if (emoji && !REACTIONS.has(emoji)) throw new HttpError(400, 'Такой реакции нет');
        // Одним UPDATE: прочитать, поменять и записать целиком — значит потерять
        // реакцию собеседника, поставленную в ту же секунду.
        const row = (await q(
            `UPDATE messages SET updated_at = now(), reactions = CASE
                 WHEN $3::text IS NULL OR reactions->>($2::text) = $3::text THEN reactions - $2::text
                 ELSE reactions || jsonb_build_object($2::text, $3::text) END
             WHERE id = $1 AND (sender = $2 OR recipient = $2) AND deleted_at IS NULL RETURNING id`,
            [req.params.id, me.id, emoji]
        ))[0];
        if (!row) throw new HttpError(404, 'Сообщение не найдено');
        const updated = (await q(`${MESSAGE_SELECT} WHERE m.id = $1`, [row.id]))[0];
        if (!updated) throw new HttpError(404, 'Сообщение не найдено');
        res.json(messageView(updated, me));
    }));

    // Правка своего сообщения: текст или подпись к фото. Голосовое, приглашение,
    // тренировку и пересланное не правят — там нечего или нельзя менять.
    router.patch('/messages/:id', wrap(async (req, res) => {
        const me = await requireViewer(req);
        messageLimit(me.id);
        const own = (await q('SELECT * FROM messages WHERE id = $1 AND sender = $2 AND deleted_at IS NULL', [req.params.id, me.id]))[0];
        if (!own) throw new HttpError(404, 'Сообщение не найдено');
        if (own.voice || own.circle || own.together || own.workout || own.forwarded) throw new HttpError(400, 'Это сообщение нельзя изменить');
        const body = text(req.body && req.body.text, 2000);
        if (!body && !own.image) throw new HttpError(400, 'Пустое сообщение — лучше удали его');
        if (body !== own.text) {
            const editedRows = await q(
                'UPDATE messages SET text = $2, edited_at = now(), updated_at = now() WHERE id = $1 AND deleted_at IS NULL RETURNING id',
                [own.id, body]
            );
            if (!editedRows[0]) throw new HttpError(404, 'Сообщение не найдено');
            await touchReplies(own.id);
        }
        const row = (await q(`${MESSAGE_SELECT} WHERE m.id = $1`, [own.id]))[0];
        if (!row) throw new HttpError(404, 'Сообщение не найдено');
        res.json(messageView(row, me));
    }));

    // Голосовое прослушано получателем — гаснет точка у обоих.
    router.post('/messages/:id/heard', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        await q(
            `UPDATE messages SET heard_at = now(), updated_at = now()
             WHERE id = $1 AND recipient = $2 AND (voice IS NOT NULL OR circle IS NOT NULL) AND heard_at IS NULL AND deleted_at IS NULL`,
            [req.params.id, me.id]
        );
        res.json({ success: true });
    }));

    // Удаление своего сообщения: у собеседника оно тоже пропадёт при следующем обновлении.
    router.delete('/messages/:id', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const own = (await q('SELECT id, image, voice, circle FROM messages WHERE id = $1 AND sender = $2 AND deleted_at IS NULL', [req.params.id, me.id]))[0];
        if (!own) throw new HttpError(404, 'Сообщение не найдено');
        await q(
            `UPDATE messages SET deleted_at = now(), updated_at = now(), text = '', image = NULL, voice = NULL, circle = NULL,
             workout = NULL, reactions = '{}' WHERE id = $1`,
            [own.id]
        );
        await touchReplies(own.id);
        if (own.image) await dropImageIfUnused(own.image);
        if (own.voice) await dropVoiceIfUnused(own.voice);
        if (own.circle) await dropCircleIfUnused(own.circle);
        res.json({ success: true });
    }));

    // MARK: Тренируется сейчас

    // Статус идущей тренировки: что за тренировка, какое упражнение и сколько подходов.
    router.put('/me/live', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const body = req.body || {};
        const live = {
            title: text(body.title, 80),
            exercise: text(body.exercise, 80),
            done: Math.round(number(body.done, 0, 100) || 0),
            total: Math.round(number(body.total, 0, 100) || 0),
            setsDone: Math.round(number(body.setsDone, 0, 500) || 0),
            setsTotal: Math.round(number(body.setsTotal, 0, 500) || 0),
            startedAt: number(body.startedAt, 0, 9e15) || Date.now(),
            partnerOnly: !!body.partnerOnly
        };
        await q('UPDATE users SET live = $2, live_at = now() WHERE id = $1', [me.id, JSON.stringify(live)]);
        res.json({ success: true });
    }));

    router.delete('/me/live', wrap(async (req, res) => {
        const me = await requireViewer(req);
        await q('UPDATE users SET live = NULL, live_at = NULL WHERE id = $1', [me.id]);
        await q('DELETE FROM live_cheers WHERE recipient = $1', [me.id]);
        res.json({ success: true });
    }));

    const CHEER_PRESETS = new Set(['fire', 'push', 'lightweight', 'beast']);

    // Живое подбадривание другу, который прямо сейчас на тренировке.
    router.post('/users/:username/cheer', wrap(async (req, res) => {
        const me = await requireViewer(req);
        cheerLimit(me.id);
        const target = await userByName(req.params.username, SHORT);
        if (target.id === me.id) throw new HttpError(400, 'Себя подбадривать не нужно');
        let canCheer = Boolean(liveView(target));
        if (!canCheer && freshLive(target)) {
            const [activeTogether] = await q(
                `SELECT 1 FROM together
                 WHERE status = 'accepted' AND responded_at > $3
                   AND ((inviter = $1 AND invitee = $2) OR (inviter = $2 AND invitee = $1))
                 LIMIT 1`,
                [me.id, target.id, new Date(Date.now() - TOGETHER_TTL_MS)]
            );
            canCheer = Boolean(activeTogether);
        }
        if (!canCheer) throw new HttpError(400, 'Друг сейчас не на тренировке');
        const raw = req.body && req.body.preset;
        const preset = raw == null || raw === '' ? 'fire' : String(raw);
        if (!CHEER_PRESETS.has(preset)) throw new HttpError(400, 'Неизвестная реакция');
        cheerCooldown(`${me.id}:${target.id}`);
        const id = newId();
        const [row] = await q(
            'INSERT INTO live_cheers (id, sender, recipient, preset) VALUES ($1, $2, $3, $4) RETURNING created_at',
            [id, me.id, target.id, preset]
        );
        res.status(201).json({ id, preset, createdAt: new Date(row.created_at).getTime() });
    }));

    // Забрать и отметить прочитанными свежие подбадривания для моей тренировки.
    router.get('/me/cheers', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const rows = await q(
            `WITH consumed AS (
                 DELETE FROM live_cheers
                 WHERE recipient = $1
                 RETURNING id, sender, preset, created_at
             )
             SELECT c.id, c.preset, c.created_at, u.id AS user_id, u.username, u.avatar_id, u.stats
             FROM consumed c
             JOIN users u ON u.id = c.sender
             WHERE c.created_at > now() - interval '2 minutes'
             ORDER BY c.created_at ASC
             LIMIT 20`,
            [me.id]
        );
        res.json({
            cheers: rows.map((row) => ({
                id: row.id,
                preset: row.preset,
                sender: shortUser({ id: row.user_id, username: row.username, avatar_id: row.avatar_id, bio: '', stats: row.stats }),
                createdAt: new Date(row.created_at).getTime()
            }))
        });
    }));

    // Кто из подписок тренируется прямо сейчас.
    router.get('/live', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const rows = await q(
            `SELECT ${userColumns('u')} FROM follows f JOIN users u ON u.id = f.followee
             WHERE f.follower = $1 AND u.live IS NOT NULL AND u.live_at > $2
             ORDER BY u.live_at DESC LIMIT 50`,
            [me.id, new Date(Date.now() - LIVE_TTL_MS)]
        );
        res.json(rows.map((row) => ({ user: shortUser(row), live: liveView(row) })).filter((item) => item.live));
    }));

    // MARK: Рейтинг недели

    // Свой профиль и подписки со сводкой недели, которую присылают сами приложения:
    // в ней все тренировки, а не только выложенные в ленту.
    router.get('/leaderboard', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const rows = await q(
            `SELECT ${userColumns('u')} FROM users u
             WHERE u.id = $1 OR u.id IN (SELECT followee FROM follows WHERE follower = $1)`,
            [me.id]
        );
        // Корона — победителю прошлой недели, рядом — сколько недель выигрывал.
        const winners = await weekWinners(rows.map((row) => row.id), isoWeek(new Date()), 52);
        const lastWeek = isoWeek(new Date(Date.now() - 7 * DAY_MS));
        const wins = new Map();
        for (const w of winners) wins.set(w.user_id, (wins.get(w.user_id) || 0) + 1);
        res.json(rows.map((row) => ({
            user: { ...shortUser(row), isMe: row.id === me.id },
            stats: statsOf(row.stats),
            wins: wins.get(row.id) || 0,
            crown: winners.some((w) => w.week === lastWeek && w.user_id === row.id)
        })));
    }));

    // MARK: Активность

    const ACTIVITY_SQL = `
        SELECT 'like' AS kind, l.created_at, l.user_id AS actor, p.id AS post_id, p.title AS post_title, NULL AS text
        FROM likes l JOIN posts p ON p.id = l.post_id WHERE p.user_id = $1 AND l.user_id <> $1
        UNION ALL
        SELECT 'comment', c.created_at, c.user_id, p.id, p.title, c.text
        FROM comments c JOIN posts p ON p.id = c.post_id
        WHERE p.user_id = $1 AND c.user_id <> $1 AND (c.reply_to_user IS NULL OR c.reply_to_user <> $1)
        UNION ALL
        SELECT 'reply', c.created_at, c.user_id, p.id, p.title, c.text
        FROM comments c JOIN posts p ON p.id = c.post_id WHERE c.reply_to_user = $1 AND c.user_id <> $1
        UNION ALL
        SELECT 'follow', f.created_at, f.follower, NULL, NULL, NULL FROM follows f WHERE f.followee = $1`;

    const UNSEEN_SQL = `SELECT count(*) FROM (${ACTIVITY_SQL}) a WHERE a.created_at > $2`;

    async function unseenActivity(me) {
        const [row] = await q(`SELECT (${UNSEEN_SQL})::int AS count`, [me.id, me.activity_seen_at]);
        return row.count;
    }

    // Лайки, комментарии, ответы и новые подписчики — новые первыми.
    router.get('/activity', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const rows = await q(`SELECT * FROM (${ACTIVITY_SQL}) a ORDER BY a.created_at DESC LIMIT 80`, [me.id]);
        const actors = new Map((await q(`SELECT ${SHORT} FROM users WHERE id = ANY($1)`, [[...new Set(rows.map((r) => r.actor))]])).map((u) => [u.id, u]));
        const seen = new Date(me.activity_seen_at).getTime();
        res.json({
            items: rows.filter((row) => actors.has(row.actor)).map((row) => ({
                kind: row.kind,
                actor: shortUser(actors.get(row.actor)),
                postId: row.post_id,
                postTitle: row.post_title,
                text: row.text,
                createdAt: new Date(row.created_at).getTime(),
                unseen: new Date(row.created_at).getTime() > seen
            })),
            unseen: await unseenActivity(me)
        });
    }));

    router.post('/activity/seen', wrap(async (req, res) => {
        const me = await requireViewer(req);
        await q('UPDATE users SET activity_seen_at = now() WHERE id = $1', [me.id]);
        res.json({ success: true });
    }));

    // Точки на вкладках: непрочитанные сообщения и новая активность одним запросом.
    // Его опрашивают постоянно, поэтому все четыре счётчика — за одно обращение к базе.
    router.get('/badges', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const [row] = await q(
            `SELECT (${UNREAD_SQL})::int AS messages, (${UNSEEN_SQL})::int AS activity,
                    (${INVITES_SQL})::int AS invites, (${CHALLENGE_INVITES_SQL})::int AS challenges`,
            [me.id, me.activity_seen_at]
        );
        res.json({ messages: row.messages, activity: row.activity, invites: row.invites, challenges: row.challenges });
    }));

    // MARK: Совместная тренировка

    // Статус с учётом времени: неотвеченное приглашение протухает, совместная
    // тренировка заканчивается, когда оба закончили или прошло шесть часов.
    function togetherStatus(row) {
        const now = Date.now();
        if (row.status === 'pending' && now - new Date(row.created_at).getTime() > INVITE_TTL_MS) return 'expired';
        if (row.status === 'accepted'
            && ((row.inviter_done && row.invitee_done) || now - new Date(row.responded_at).getTime() > TOGETHER_TTL_MS)) return 'ended';
        return row.status;
    }

    const togetherView = (row, me, partner) => ({
        id: row.id,
        status: togetherStatus(row),
        fromMe: row.inviter === me.id,
        partner: shortUser(partner),
        createdAt: new Date(row.created_at).getTime(),
        meDone: row.inviter === me.id ? row.inviter_done : row.invitee_done,
        partnerDone: row.inviter === me.id ? row.invitee_done : row.inviter_done
    });

    const INVITES_SQL = `SELECT count(*) FROM together WHERE invitee = $1 AND status = 'pending'
        AND created_at > now() - interval '${INVITE_TTL_MS / 1000} seconds'`;

    // Карточка приглашения в переписке подтянет новый статус при обновлении.
    const touchInvite = (id) => q('UPDATE messages SET updated_at = now() WHERE together = $1', [id]);

    async function markDone(session, me) {
        const column = session.inviter === me.id ? 'inviter_done' : 'invitee_done';
        await q(`UPDATE together SET ${column} = TRUE WHERE id = $1`, [session.id]);
        await touchInvite(session.id);
    }

    async function sessionFor(req, me) {
        const row = (await q('SELECT * FROM together WHERE id = $1 AND (inviter = $2 OR invitee = $2)', [req.params.id, me.id]))[0];
        if (!row) throw new HttpError(404, 'Приглашение не найдено');
        return row;
    }

    // Позвать друга: приглашение уходит и карточкой в переписку.
    router.post('/users/:username/together', wrap(async (req, res) => {
        const me = await requireViewer(req);
        messageLimit(me.id);
        const other = await userByName(req.params.username, SHORT);
        if (other.id === me.id) throw new HttpError(400, 'Нельзя позвать самого себя');
        // Уже звали друг друга и ответа ещё нет — второе приглашение не нужно.
        const { row, created } = await withTogetherUsers([me.id, other.id], async (query) => {
            const [existing] = await query(
                `SELECT * FROM together WHERE status = 'pending' AND created_at > $3
                 AND ((inviter = $1 AND invitee = $2) OR (inviter = $2 AND invitee = $1))
                 ORDER BY created_at DESC LIMIT 1`,
                [me.id, other.id, new Date(Date.now() - INVITE_TTL_MS)]
            );
            if (existing) return { row: existing, created: false };
            const id = newId();
            const [row] = await query('INSERT INTO together (id, inviter, invitee) VALUES ($1, $2, $3) RETURNING *', [id, me.id, other.id]);
            await query(
                'INSERT INTO messages (id, sender, recipient, text, together) VALUES ($1, $2, $3, $4, $5)',
                [newId(), me.id, other.id, 'Го тренироваться вместе 💪', id]
            );
            return { row, created: true };
        });
        res.status(created ? 201 : 200).json(togetherView(row, me, other));
    }));

    // Входящие приглашения, свои ждущие ответа и идущая совместная тренировка
    // с тем, что сейчас делает напарник.
    router.get('/together', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const rows = await q(
            `SELECT * FROM together WHERE (inviter = $1 OR invitee = $1)
             AND ((status = 'pending' AND created_at > $2) OR (status = 'accepted' AND responded_at > $3))
             ORDER BY created_at DESC LIMIT 20`,
            [me.id, new Date(Date.now() - INVITE_TTL_MS), new Date(Date.now() - TOGETHER_TTL_MS)]
        );
        const ids = [...new Set(rows.map((row) => (row.inviter === me.id ? row.invitee : row.inviter)))];
        const users = new Map((await q(`SELECT ${SHORT} FROM users WHERE id = ANY($1)`, [ids])).map((u) => [u.id, u]));
        const views = rows
            .filter((row) => users.has(row.inviter === me.id ? row.invitee : row.inviter))
            .map((row) => ({ row, view: togetherView(row, me, users.get(row.inviter === me.id ? row.invitee : row.inviter)) }));
        const activeEntry = views.find(({ view }) => view.status === 'accepted' && !view.meDone);
        let active = null;
        if (activeEntry) {
            const partner = users.get(activeEntry.row.inviter === me.id ? activeEntry.row.invitee : activeEntry.row.inviter);
            const live = freshLive(partner);
            if (live) delete live.partnerOnly;
            active = { ...activeEntry.view, partnerLive: live };
        }
        res.json({
            incoming: views.filter(({ view }) => view.status === 'pending' && !view.fromMe).map(({ view }) => view),
            outgoing: views.filter(({ view }) => view.status === 'pending' && view.fromMe).map(({ view }) => view),
            active
        });
    }));

    router.post('/together/:id/accept', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const row = await sessionFor(req, me);
        if (row.invitee !== me.id) throw new HttpError(403, 'Принять может только приглашённый');
        const users = [row.inviter, row.invitee];
        const updated = await withTogetherUsers(users, async (query) => {
            const [accepted] = await query(
                `UPDATE together SET status = 'accepted', responded_at = now()
                 WHERE id = $1 AND status = 'pending' AND created_at > $2 RETURNING *`,
                [row.id, new Date(Date.now() - INVITE_TTL_MS)]
            );
            if (!accepted) throw new HttpError(409, 'Приглашение уже неактуально');
            // Одна совместная тренировка за раз: прошлые у обоих заканчиваются.
            const ended = await query(
                `UPDATE together SET status = 'ended' WHERE status = 'accepted' AND id <> $2
                 AND (inviter = ANY($1) OR invitee = ANY($1)) RETURNING id`,
                [users, row.id]
            );
            await query('UPDATE messages SET updated_at = now() WHERE together = ANY($1)', [[row.id, ...ended.map(({id}) => id)]]);
            return accepted;
        });
        const inviter = (await q(`SELECT ${SHORT} FROM users WHERE id = $1`, [row.inviter]))[0];
        if (!inviter) throw new HttpError(404, 'Пользователь не найден');
        res.json(togetherView(updated, me, inviter));
    }));

    // Отказ, отмена своего приглашения или выход из совместной тренировки.
    router.post('/together/:id/:action(decline|cancel|leave|done)', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const row = await sessionFor(req, me);
        const status = togetherStatus(row);
        const action = req.params.action;
        let touched = false;
        if (action === 'decline' || action === 'cancel') {
            const actor = action === 'decline' ? row.invitee : row.inviter;
            if (actor !== me.id) throw new HttpError(409, 'Приглашение уже неактуально');
            const result = action === 'decline' ? 'declined' : 'cancelled';
            const [updated] = await q(
                `UPDATE together SET status = $2, responded_at = now()
                 WHERE id = $1 AND status = 'pending' AND created_at > $3 RETURNING id`,
                [row.id, result, new Date(Date.now() - INVITE_TTL_MS)]
            );
            if (!updated) throw new HttpError(409, 'Приглашение уже неактуально');
            touched = true;
        } else if (action === 'leave') {
            if (status === 'accepted') {
                await q("UPDATE together SET status = 'ended' WHERE id = $1", [row.id]);
                touched = true;
            }
        } else if (status === 'accepted') {
            await markDone(row, me);
        }
        if (touched) await touchInvite(row.id);
        res.json({ success: true });
    }));

    // MARK: Корона недели

    // Сводка недели из приложения ложится и в историю: по ней видно,
    // кто выиграл прошлые недели. Писать можно только в идущую неделю — с
    // запасом на часовые пояса телефонов (от −12 до +14 часов): приложения
    // шлют сводку только за неё, а иначе прошлые недели и уже выданную корону
    // можно было бы переписать задним числом.
    function currentWeeks(now = Date.now()) {
        return new Set([-14, 0, 14].map((hours) => isoWeek(new Date(now + hours * HOUR_MS))));
    }

    async function rememberWeek(me, stats) {
        if (!stats || typeof stats !== 'object' || !WEEK_KEY.test(String(stats.week || ''))) return;
        if (!currentWeeks().has(stats.week)) return;
        await q(
            `INSERT INTO weekly_stats (user_id, week, workouts, volume_kg) VALUES ($1, $2, $3, $4)
             ON CONFLICT (user_id, week) DO UPDATE SET workouts = $3, volume_kg = $4, updated_at = now()`,
            [me.id, String(stats.week), integer(stats.workouts, 0, 100) || 0, number(stats.volumeKg, 0, 10_000_000) || 0]
        );
    }

    // Победитель каждой прошлой недели среди своих: больше тренировок,
    // при равенстве — больше тоннаж.
    async function weekWinners(ids, before, limit) {
        return q(
            `SELECT week, user_id, workouts, volume_kg FROM (
                SELECT *, row_number() OVER (PARTITION BY week ORDER BY workouts DESC, volume_kg DESC, user_id) AS place
                FROM weekly_stats WHERE user_id = ANY($1) AND week < $2 AND workouts > 0
             ) ranked WHERE place = 1 ORDER BY week DESC LIMIT $3`,
            [ids, before, limit]
        );
    }

    // Неделя по ISO, как её считают приложения: «2026-W43».
    function isoWeek(date) {
        const day = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
        const weekday = day.getUTCDay() || 7;
        day.setUTCDate(day.getUTCDate() + 4 - weekday);
        const yearStart = new Date(Date.UTC(day.getUTCFullYear(), 0, 1));
        const week = Math.ceil(((day - yearStart) / DAY_MS + 1) / 7);
        return `${day.getUTCFullYear()}-W${String(week).padStart(2, '0')}`;
    }

    async function circle(me) {
        return [me.id, ...(await q('SELECT followee FROM follows WHERE follower = $1', [me.id])).map((r) => r.followee)];
    }

    // Кто выигрывал недели среди своих — новые первыми.
    router.get('/leaderboard/history', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const winners = await weekWinners(await circle(me), isoWeek(new Date()), 26);
        const users = new Map((await q(`SELECT ${SHORT} FROM users WHERE id = ANY($1)`, [[...new Set(winners.map((w) => w.user_id))]])).map((u) => [u.id, u]));
        res.json(winners.filter((w) => users.has(w.user_id)).map((w) => ({
            week: w.week,
            user: { ...shortUser(users.get(w.user_id)), isMe: w.user_id === me.id },
            workouts: w.workouts,
            volumeKg: w.volume_kg
        })));
    }));

    // MARK: Челленджи

    function challengeStatus(row, now = Date.now()) {
        if (now < new Date(row.starts_at).getTime()) return 'upcoming';
        return now < new Date(row.ends_at).getTime() ? 'active' : 'finished';
    }

    // Места по счёту: равный счёт — одно место.
    function ranked(members) {
        const joined = members.filter((m) => m.status === 'joined').sort((a, b) => b.score - a.score || a.username.localeCompare(b.username));
        let place = 0;
        let previous = null;
        joined.forEach((m, index) => {
            if (previous === null || m.score < previous) place = index + 1;
            previous = m.score;
            m.place = place;
        });
        return joined.concat(members.filter((m) => m.status === 'invited'));
    }

    async function challengeViews(rows, me) {
        if (rows.length === 0) return [];
        const members = await q(
            `SELECT m.*, u.id, u.username, u.avatar_id, u.bio, u.stats FROM challenge_members m JOIN users u ON u.id = m.user_id
             WHERE m.challenge_id = ANY($1) AND m.status IN ('joined', 'invited')`,
            [rows.map((r) => r.id)]
        );
        const owners = new Map((await q(`SELECT ${SHORT} FROM users WHERE id = ANY($1)`, [[...new Set(rows.map((r) => r.owner))]])).map((u) => [u.id, u]));
        const mine = new Map((await q('SELECT challenge_id, status FROM challenge_members WHERE user_id = $1 AND challenge_id = ANY($2)', [me.id, rows.map((r) => r.id)])).map((m) => [m.challenge_id, m.status]));
        return rows.map((row) => {
            const list = ranked(members.filter((m) => m.challenge_id === row.id).map((m) => ({
                user: { ...shortUser(m), isMe: m.user_id === me.id },
                username: m.username,
                status: m.status,
                score: m.score,
                detail: m.detail,
                place: null
            })));
            const status = challengeStatus(row);
            return {
                id: row.id,
                kind: row.kind,
                weeks: row.weeks,
                startsAt: new Date(row.starts_at).getTime(),
                endsAt: new Date(row.ends_at).getTime(),
                status,
                owner: owners.has(row.owner) ? shortUser(owners.get(row.owner)) : null,
                myStatus: mine.get(row.id) || null,
                members: list.map(({ username, ...member }) => member)
            };
        });
    }

    async function challengeFor(req, me) {
        const row = (await q(
            `SELECT c.* FROM challenges c JOIN challenge_members m ON m.challenge_id = c.id
             WHERE c.id = $1 AND m.user_id = $2 AND m.status IN ('invited', 'joined')`,
            [req.params.id, me.id]
        ))[0];
        if (!row) throw new HttpError(404, 'Челлендж не найден');
        return row;
    }

    const CHALLENGE_INVITES_SQL = `SELECT count(*) FROM challenge_members m JOIN challenges c ON c.id = m.challenge_id
        WHERE m.user_id = $1 AND m.status = 'invited' AND c.ends_at > now()`;

    // Новый челлендж: вид, на сколько недель и кого позвать. Начало присылает
    // приложение — полночь сегодняшнего дня по времени телефона.
    router.post('/challenges', wrap(async (req, res) => {
        const me = await requireViewer(req);
        messageLimit(me.id);
        const body = req.body || {};
        const kind = String(body.kind || '');
        if (!CHALLENGE_KINDS.has(kind)) throw new HttpError(400, 'Неизвестный вид челленджа');
        const weeks = Number(body.weeks);
        if (!Number.isInteger(weeks) || weeks < 1 || weeks > 4) throw new HttpError(400, 'Челлендж — от одной до четырёх недель');
        const names = [...new Set((Array.isArray(body.invite) ? body.invite : []).map((n) => text(n, 24).toLowerCase()).filter(Boolean))].slice(0, 20);
        // Звать можно только своих: на кого подписан или кто подписан на тебя.
        const invited = names.length ? await q(
            `SELECT id FROM users WHERE username = ANY($1) AND id <> $2
             AND (id IN (SELECT followee FROM follows WHERE follower = $2) OR id IN (SELECT follower FROM follows WHERE followee = $2))`,
            [names, me.id]
        ) : [];
        if (invited.length === 0) throw new HttpError(400, 'Позови хотя бы одного друга');
        const requested = Number(body.startsAt);
        const now = Date.now();
        const start = Number.isFinite(requested) && requested > now - 2 * DAY_MS && requested < now + 7 * DAY_MS ? requested : now;
        const id = newId();
        const client = await pool.connect();
        let row;
        try {
            await client.query('BEGIN');
            row = (await client.query(
                'INSERT INTO challenges (id, owner, kind, weeks, starts_at, ends_at) VALUES ($1, $2, $3, $4, $5, $6) RETURNING *',
                [id, me.id, kind, weeks, new Date(start), new Date(start + weeks * 7 * DAY_MS)]
            )).rows[0];
            // Создатель и приглашённые — одним запросом, а не по запросу на человека.
            await client.query(
                `INSERT INTO challenge_members (challenge_id, user_id, status)
                 SELECT $1, member, CASE WHEN member = $2 THEN 'joined' ELSE 'invited' END FROM unnest($3::text[]) AS member
                 ON CONFLICT DO NOTHING`,
                [id, me.id, [me.id, ...invited.map((user) => user.id)]]
            );
            await client.query('COMMIT');
        } catch (error) {
            await client.query('ROLLBACK').catch(() => {});
            throw error;
        } finally {
            client.release();
        }
        res.status(201).json((await challengeViews([row], me))[0]);
    }));

    // Свои челленджи: идущие, приглашения и последние законченные.
    router.get('/challenges', wrap(async (req, res) => {
        const me = await requireViewer(req);
        const rows = await q(
            `SELECT c.* FROM challenges c JOIN challenge_members m ON m.challenge_id = c.id
             WHERE m.user_id = $1 AND (m.status = 'joined' OR (m.status = 'invited' AND c.ends_at > now()))
             AND c.ends_at > now() - interval '120 days'
             ORDER BY c.ends_at DESC LIMIT 40`,
            [me.id]
        );
        res.json(await challengeViews(rows, me));
    }));

    router.post('/challenges/:id/:action(join|decline|leave)', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const row = await challengeFor(req, me);
        const action = req.params.action;
        if (action === 'join') {
            if (challengeStatus(row) === 'finished') throw new HttpError(409, 'Челлендж уже закончился');
            await q("UPDATE challenge_members SET status = 'joined', updated_at = now() WHERE challenge_id = $1 AND user_id = $2 AND status = 'invited'", [row.id, me.id]);
        } else if (action === 'decline') {
            await q("UPDATE challenge_members SET status = 'declined', updated_at = now() WHERE challenge_id = $1 AND user_id = $2 AND status = 'invited'", [row.id, me.id]);
        } else {
            if (challengeStatus(row) === 'finished') throw new HttpError(409, 'Челлендж уже закончился');
            await q("UPDATE challenge_members SET status = 'left', updated_at = now() WHERE challenge_id = $1 AND user_id = $2 AND status = 'joined'", [row.id, me.id]);
        }
        const fresh = (await q('SELECT * FROM challenges WHERE id = $1', [row.id]))[0];
        if (!fresh) throw new HttpError(404, 'Челлендж не найден');
        res.json((await challengeViews([fresh], me))[0]);
    }));

    // Счёт после тренировки: приложение присылает его сразу по всем своим
    // идущим челленджам. Закончившийся принимает счёт ещё сутки.
    router.put('/challenges/scores', wrap(async (req, res) => {
        const me = await requireViewer(req);
        actionLimit(me.id);
        const scores = Array.isArray(req.body && req.body.scores) ? req.body.scores.slice(0, 40) : [];
        // Все счета одним UPDATE; один челлендж дважды — побеждает последний, как раньше.
        const latest = new Map();
        for (const item of scores) {
            const score = number(item && item.score, 0, 1e9);
            if (score === null || !item.id) continue;
            latest.set(String(item.id), { score, detail: text(item.detail, 60) });
        }
        if (latest.size === 0) return res.json({ updated: 0 });
        const rows = await q(
            `UPDATE challenge_members m SET score = s.score, detail = s.detail, updated_at = now()
             FROM challenges c, unnest($2::text[], $3::float8[], $4::text[]) AS s(id, score, detail)
             WHERE m.challenge_id = s.id AND c.id = m.challenge_id AND m.user_id = $1
             AND m.status = 'joined' AND c.starts_at <= now() AND c.ends_at > $5 RETURNING m.challenge_id`,
            [
                me.id, [...latest.keys()], [...latest.values()].map((v) => v.score), [...latest.values()].map((v) => v.detail),
                new Date(Date.now() - CHALLENGE_GRACE_MS)
            ]
        );
        res.json({ updated: rows.length });
    }));

    router.use((error, req, res, next) => {
        if (error && error.type === 'entity.too.large') return res.status(413).json({ error: 'Файл слишком большой' });
        next(error);
    });

    return { router, init, pool: () => pool };
}

module.exports = { createSocial, USERNAME };
