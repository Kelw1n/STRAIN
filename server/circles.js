// Видеосообщения-кружки: хранятся на диске (не в BYTEA в Postgres),
// чтобы не раздувать базу и не тратить ОЗУ сервера при потоковой отдаче.
const fs = require('fs');
const os = require('os');
const path = require('path');

const MAX_CIRCLE_BYTES = 10 * 1024 * 1024;
const MAX_CIRCLE_MS = 62 * 1000;
const MIN_CIRCLE_MS = 300;
const UPLOAD_TIMEOUT_MS = 60 * 1000;
const MAX_TOTAL_BYTES = Number(process.env.STRAIN_CIRCLES_MAX_BYTES) || 4 * 1024 * 1024 * 1024;
const ID_RE = /^[a-f0-9]{24}$/;

const schema = `
CREATE TABLE IF NOT EXISTS circles (
    id TEXT PRIMARY KEY,
    owner TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    mime TEXT NOT NULL DEFAULT 'video/mp4',
    duration_ms INTEGER NOT NULL,
    size_bytes INTEGER NOT NULL DEFAULT 0,
    poster TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE messages ADD COLUMN IF NOT EXISTS circle TEXT;
CREATE INDEX IF NOT EXISTS messages_circle_idx ON messages (circle) WHERE circle IS NOT NULL;
`;

function resolveDir(customDir) {
    return customDir || process.env.STRAIN_CIRCLES_DIR || path.join(os.tmpdir(), 'strain-circles');
}

function filePath(dir, id) {
    return path.join(dir, `${id}.mp4`);
}

function unlinkQuiet(dir, id) {
    if (!id || !ID_RE.test(id)) return Promise.resolve();
    return fs.promises.unlink(filePath(dir, id)).catch(() => {});
}

async function cleanupTempFiles(dir, maxAgeMs = 5 * 60 * 1000) {
    let names;
    try {
        names = await fs.promises.readdir(dir);
    } catch {
        return;
    }
    const cutoff = Date.now() - maxAgeMs;
    for (const name of names) {
        if (!name.startsWith('.tmp-') || !name.endsWith('.mp4')) continue;
        const fp = path.join(dir, name);
        try {
            const st = await fs.promises.stat(fp);
            if (st.mtimeMs < cutoff) await fs.promises.unlink(fp).catch(() => {});
        } catch {}
    }
}

function fail(status, message) {
    const err = new Error(message);
    err.status = status;
    return err;
}

async function saveStream(req, dir, id) {
    if (!ID_RE.test(id)) throw fail(400, 'Неверный идентификатор кружка');
    await fs.promises.mkdir(dir, { recursive: true });
    const tmpPath = path.join(dir, `.tmp-${id}.mp4`);
    const finalPath = filePath(dir, id);
    const out = fs.createWriteStream(tmpPath, { flags: 'wx' });

    let totalBytes = 0;
    let head = Buffer.alloc(0);
    let headVerified = false;
    let settled = false;

    const cleanup = () => fs.promises.unlink(tmpPath).catch(() => {});

    try {
        await new Promise((resolve, reject) => {
            let timer;
            const abort = (err) => {
                if (settled) return;
                settled = true;
                clearTimeout(timer);
                req.unpipe(out);
                out.destroy();
                reject(err);
            };
            timer = setTimeout(() => {
                abort(fail(408, 'Превышено время загрузки кружка'));
                req.resume();
            }, UPLOAD_TIMEOUT_MS);
            if (typeof timer.unref === 'function') timer.unref();

            out.on('error', (err) => abort(err));
            out.on('finish', () => {
                if (settled) return;
                settled = true;
                clearTimeout(timer);
                resolve();
            });

            req.on('aborted', () => abort(fail(400, 'Загрузка кружка прервана')));
            req.on('error', (err) => abort(err));
            req.on('data', (chunk) => {
                if (settled) return;
                totalBytes += chunk.length;
                if (totalBytes > MAX_CIRCLE_BYTES) {
                    abort(fail(413, 'Кружок — до 10 МБ'));
                    req.resume();
                    return;
                }
                if (head.length < 12) {
                    const need = 12 - head.length;
                    head = Buffer.concat([head, chunk.subarray(0, need)]);
                }
                if (!headVerified && head.length >= 8) {
                    if (head.toString('ascii', 4, 8) !== 'ftyp') {
                        abort(fail(400, 'Неподдерживаемый формат кружка'));
                        req.resume();
                        return;
                    }
                    headVerified = true;
                }
                if (!out.write(chunk)) {
                    req.pause();
                    out.once('drain', () => {
                        if (!settled) req.resume();
                    });
                }
            });
            req.on('end', () => {
                if (!settled) out.end();
            });
        });

        if (totalBytes === 0) throw fail(400, 'Пустой кружок');
        if (head.length < 8 || head.toString('ascii', 4, 8) !== 'ftyp') {
            throw fail(400, 'Неподдерживаемый формат кружка');
        }
        await fs.promises.rename(tmpPath, finalPath);
        return { sizeBytes: totalBytes };
    } catch (err) {
        await cleanup();
        throw err;
    }
}

async function sendStream(req, res, dir, id, mime) {
    if (!ID_RE.test(id)) throw fail(404, 'Нет такого кружка');
    const fp = filePath(dir, id);
    let stat;
    try {
        stat = await fs.promises.stat(fp);
    } catch (err) {
        if (err && err.code === 'ENOENT') throw fail(404, 'Нет такого кружка');
        throw err;
    }

    const total = stat.size;
    res.set('Cache-Control', 'private, max-age=31536000, immutable');
    res.set('X-Content-Type-Options', 'nosniff');
    res.set('Accept-Ranges', 'bytes');
    res.type(mime || 'video/mp4');

    const range = req.get('range');
    let start = 0;
    let end = total - 1;
    let status = 200;

    if (range) {
        const match = /^bytes=(\d*)-(\d*)$/.exec(String(range).trim());
        if (!match || (!match[1] && !match[2])) {
            res.set('Content-Range', `bytes */${total}`);
            return res.status(416).end();
        }
        if (!match[1]) {
            const suffix = Number(match[2]);
            if (!Number.isFinite(suffix) || suffix <= 0) {
                res.set('Content-Range', `bytes */${total}`);
                return res.status(416).end();
            }
            start = Math.max(0, total - suffix);
            end = total - 1;
        } else {
            start = Number(match[1]);
            end = match[2] ? Math.min(Number(match[2]), total - 1) : total - 1;
        }
        if (!Number.isFinite(start) || !Number.isFinite(end) || start < 0 || start >= total || start > end) {
            res.set('Content-Range', `bytes */${total}`);
            return res.status(416).end();
        }
        status = 206;
        res.set('Content-Range', `bytes ${start}-${end}/${total}`);
    }

    if (total === 0) {
        res.set('Content-Length', '0');
        return res.status(status).end();
    }

    res.set('Content-Length', String(end - start + 1));
    res.status(status);
    const stream = fs.createReadStream(fp, { start, end });
    res.on('close', () => stream.destroy());
    stream.on('error', () => {
        if (!res.headersSent) res.status(404).end();
        else res.end();
    });
    stream.pipe(res);
}

module.exports = {
    MAX_CIRCLE_BYTES,
    MAX_CIRCLE_MS,
    MIN_CIRCLE_MS,
    MAX_TOTAL_BYTES,
    ID_RE,
    schema,
    resolveDir,
    filePath,
    unlinkQuiet,
    cleanupTempFiles,
    saveStream,
    sendStream
};
