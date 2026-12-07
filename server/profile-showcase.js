// Profile-only animated media. Feed avatars continue to use lightweight JPEG posters.
const MAX_BYTES = 8 * 1024 * 1024;
const accents = new Set(['orange', 'violet', 'blue', 'mint', 'gold']);
const coverPresets = new Set(['ember', 'midnight', 'steel', 'aurora', 'gold']);
const schema = `
ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_motion TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS cover_motion TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS cover_preset TEXT;
ALTER TABLE users ADD COLUMN IF NOT EXISTS featured_badges JSONB NOT NULL DEFAULT '[]';
ALTER TABLE users ADD COLUMN IF NOT EXISTS profile_accent TEXT NOT NULL DEFAULT 'orange';
ALTER TABLE users ADD COLUMN IF NOT EXISTS badge_positions JSONB NOT NULL DEFAULT '{}';
CREATE TABLE IF NOT EXISTS profile_media (
    id TEXT PRIMARY KEY,
    owner TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    mime TEXT NOT NULL,
    data BYTEA NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS profile_media_owner ON profile_media(owner);
`;

function gifDuration(data) {
    if (data.length < 14 || !['GIF87a', 'GIF89a'].includes(data.toString('ascii', 0, 6))) throw new Error('Неверный GIF');
    const width = data.readUInt16LE(6), height = data.readUInt16LE(8);
    if (!width || !height || width > 1280 || height > 1280 || width * height > 1280 * 720) throw new Error('GIF — не больше 1280 × 720 пикселей');
    let at = 13 + ((data[10] & 128) ? 3 * (1 << ((data[10] & 7) + 1)) : 0);
    let frames = 0, duration = 0, delay = 100;
    function skipBlocks() {
        while (at < data.length) {
            const length = data[at++];
            if (!length) return;
            at += length;
            if (at > data.length) throw new Error('Повреждённый GIF');
        }
        throw new Error('Повреждённый GIF');
    }
    while (at < data.length) {
        const block = data[at++];
        if (block === 0x3b) {
            if (!frames) throw new Error('В GIF нет кадров');
            return duration;
        }
        if (block === 0x21) {
            const label = data[at++];
            if (label === 0xf9) {
                if (at + 6 > data.length || data[at] !== 4 || data[at + 5] !== 0) throw new Error('Повреждённый GIF');
                delay = Math.max(20, data.readUInt16LE(at + 2) * 10 || 100);
                at += 6;
            } else skipBlocks();
        } else if (block === 0x2c) {
            if (at + 9 > data.length) throw new Error('Повреждённый GIF');
            const frameWidth = data.readUInt16LE(at + 4), frameHeight = data.readUInt16LE(at + 6);
            if (!frameWidth || !frameHeight || frameWidth > 1280 || frameHeight > 1280 || frameWidth * frameHeight > 1280 * 720) throw new Error('Слишком большой кадр GIF');
            const flags = data[at + 8];
            at += 9 + ((flags & 128) ? 3 * (1 << ((flags & 7) + 1)) : 0);
            at++; // LZW minimum code size
            skipBlocks();
            frames++;
            duration += delay;
            delay = 100;
            if (frames > 120 || duration > 10000) throw new Error('GIF — до 10 секунд и 120 кадров');
        } else throw new Error('Повреждённый GIF');
    }
    throw new Error('Повреждённый GIF');
}

function validateMedia(data, mime, durationMs) {
    if (!Buffer.isBuffer(data) || !data.length || data.length > MAX_BYTES) throw new Error('Анимация — до 8 МБ');
    if (mime === 'image/gif') return gifDuration(data);
    if (mime !== 'video/mp4' || data.length < 24 || data.toString('ascii', 4, 8) !== 'ftyp') throw new Error('Выбери GIF или видео MP4');
    if (!Number.isFinite(durationMs) || durationMs <= 0 || durationMs > 6500) throw new Error('Видео — до 6 секунд');
    return durationMs;
}

function sendMedia(req, res, row) {
    const bytes = row.data;
    res.set('X-Content-Type-Options', 'nosniff');
    res.set('Accept-Ranges', 'bytes');
    res.type(row.mime);
    const range = req.get('range');
    if (!range) {
        res.set('Cache-Control', 'public, max-age=31536000, immutable');
        return res.send(bytes);
    }
    const match = /^bytes=(\d*)-(\d*)$/.exec(range);
    if (!match || (!match[1] && !match[2])) return res.status(416).set('Content-Range', `bytes */${bytes.length}`).end();
    const suffix = !match[1];
    const start = suffix ? Math.max(0, bytes.length - Number(match[2])) : Number(match[1]);
    const end = suffix || !match[2] ? bytes.length - 1 : Math.min(Number(match[2]), bytes.length - 1);
    if (!Number.isSafeInteger(start) || !Number.isSafeInteger(end) || start < 0 || start >= bytes.length || end < start)
        return res.status(416).set('Content-Range', `bytes */${bytes.length}`).end();
    res.set('Cache-Control', 'public, max-age=31536000, immutable');
    res.status(206).set('Content-Range', `bytes ${start}-${end}/${bytes.length}`).send(bytes.subarray(start, end + 1));
}
function badgePositions(value, selected, strict = false) {
    const result = Object.create(null);
    const invalid = () => { if (strict) throw new Error('Неверное положение награды'); };
    if (!value || typeof value !== 'object' || Array.isArray(value)) { invalid(); return result; }
    const allowed = new Set(Array.isArray(selected) ? selected : []);
    if (Object.keys(value).length > 3) { invalid(); return result; }
    for (const [id, point] of Object.entries(value)) {
        if (!allowed.has(id) || !point || typeof point.x !== 'number' || typeof point.y !== 'number' ||
            !Number.isFinite(point.x) || !Number.isFinite(point.y) || Math.abs(point.x) > 1.4 || point.y < -0.85 || point.y > 0.26) { invalid(); continue; }
        result[id] = { x: Math.round(point.x * 10000) / 10000, y: Math.round(point.y * 10000) / 10000 };
    }
    return result;
}
module.exports = { schema, MAX_BYTES, accents, coverPresets, validateMedia, sendMedia, badgePositions };
