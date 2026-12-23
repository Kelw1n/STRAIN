'use strict';

const express = require('express');

// Общий ключ остаётся на сервере. Клиенты присылают только запрос модели.
function registerAI(router, { wrap, requireViewer, q, limiter }) {
    const statusLimit = limiter ? limiter(30, 60 * 1000) : () => {};
    const aiParseLimit = limiter ? limiter(20, 60 * 1000) : () => {};
    const inFlightUsers = new Set();
    let inFlightGlobal = 0;
    const MAX_CONCURRENT_PARSES = 4;
    // Проверяем аккаунт, лимит частоты и конкурентность ДО разбора 16 МБ JSON,
    // чтобы серия параллельных запросов не переполнила ОЗУ VPS.
    const authBeforeJson = (req, res, next) => requireViewer(req)
        .then((me) => {
            aiParseLimit(me.id);
            if (inFlightUsers.has(me.id)) throw failure(429, 'Предыдущий запрос к ИИ ещё выполняется.');
            if (inFlightGlobal >= MAX_CONCURRENT_PARSES) throw failure(429, 'ИИ сейчас занят. Попробуй через пару секунд.');
            inFlightUsers.add(me.id);
            inFlightGlobal++;
            let released = false;
            const release = () => {
                if (released) return;
                released = true;
                inFlightUsers.delete(me.id);
                inFlightGlobal = Math.max(0, inFlightGlobal - 1);
            };
            res.once('close', release);
            res.once('finish', release);
            req.viewer = me;
            next();
        })
        .catch((error) => {
            if (Number.isInteger(error?.status)) return res.status(error.status).json({ error: error.message || 'Нужно войти в профиль STRAIN' });
            console.error(req.method, req.originalUrl, error);
            return res.status(500).json({ error: 'Ошибка сервера' });
        });
    const base = 'https://rusapix.ru/v1';
    let modelCache;
    let geminiModels = [];
    let modelUntil = 0;
    let modelRequest;
    let lastFailure, failureUntil = 0;
    let active = 0;
    const waiting = [];
    const starts = [];
    const usage = new Map();
    let pumpTimer = null;
    const failure = (status, message) => Object.assign(new Error(message), { status });
    async function model() {
        if (!process.env.STRAIN_AI_API_KEY) throw failure(503, 'Общий ИИ STRAIN пока не настроен. Можно выбрать свой ключ в настройках.');
        if (modelCache && Date.now() < modelUntil) return modelCache;
        if (lastFailure && Date.now() < failureUntil) throw lastFailure;
        if (!modelRequest) modelRequest = (async () => {
            const response = await fetch(base + '/models', { headers: { Authorization: 'Bearer ' + process.env.STRAIN_AI_API_KEY }, signal: AbortSignal.timeout(20000) });
            if (!response.ok) throw failure(503, 'Не удалось получить модели общего ИИ.');
            const data = await response.json();
            const ids = (data.data || []).map(x => x.id).filter(x => typeof x === 'string' && /^[A-Za-z0-9._:/-]{1,160}$/.test(x));
            geminiModels = ids.filter(id => /gemini/i.test(id)).slice(0, 30);
            const found = process.env.STRAIN_AI_MODEL
                ? ids.find(id => id === process.env.STRAIN_AI_MODEL)
                : ids.find(id => id.toLowerCase().replace(/[^a-z0-9]/g, '').endsWith('gemini38flash'));
            if (!found) throw failure(503, 'Gemini 3.8 Flash недоступна у провайдера. Можно выбрать свой ключ в настройках.');
            modelCache = found;
            modelUntil = Date.now() + 3600000;
            return found;
        })().catch(error => { lastFailure = failure(503, error.status ? error.message : 'Провайдер ИИ временно недоступен.'); failureUntil = Date.now() + 30000; throw lastFailure; }).finally(() => { modelRequest = null; });
        return modelRequest;
    }
    function messages(body) {
        if (!Array.isArray(body?.contents) || !body.contents.length || body.contents.length > 20) throw failure(400, 'Неверный запрос ИИ');
        let size = 0, photos = 0;
        const result = [];
        const rawParts = body.systemInstruction?.parts;
        if (rawParts !== undefined && !Array.isArray(rawParts)) throw failure(400, 'Неверный запрос ИИ');
        const instruction = (rawParts || []).map(p => (typeof p?.text === 'string' ? p.text : '')).join('\n');
        size += instruction.length;
        result.push({ role: 'system', content: instruction + '\nВерни только корректный JSON без Markdown, следуя запрошенной схеме.' });
        for (const turn of body.contents) {
            if (!turn || typeof turn !== 'object' || !['user', 'model'].includes(turn.role) || !Array.isArray(turn.parts)) throw failure(400, 'Неверный запрос ИИ');
            const content = [];
            for (const part of turn.parts) {
                if (!part || typeof part !== 'object') continue;
                if (typeof part.text === 'string') { size += part.text.length; content.push({ type: 'text', text: part.text }); }
                const image = part.inline_data;
                if (image) {
                    if (turn.role !== 'user' || ++photos > 4 || image.mime_type !== 'image/jpeg' || typeof image.data !== 'string' || image.data.length > 3360000 || !/^[A-Za-z0-9+/]+={0,2}$/.test(image.data)) throw failure(400, 'Фото слишком большое или не поддерживается');
                    content.push({ type: 'image_url', image_url: { url: 'data:image/jpeg;base64,' + image.data } });
                }
            }
            if (!content.length || size > 180000) throw failure(400, 'Слишком большой запрос ИИ');
            result.push({ role: turn.role === 'model' ? 'assistant' : 'user', content });
        }
        return result;
    }
    async function take(user) {
        const now = Date.now(), day = new Date(now).toISOString().slice(0, 10);
        for (const [id, value] of usage) if (value.day !== day) usage.delete(id);
        const value = usage.get(user) || { day, last: 0 };
        if (now - value.last < 3000) throw failure(429, 'Подожди пару секунд перед следующим запросом к ИИ.');
        value.last = now; usage.set(user, value);
        const rows = await q(`INSERT INTO ai_usage (user_id, day, requests) VALUES ($1, CURRENT_DATE, 1)
            ON CONFLICT (user_id, day) DO UPDATE SET requests = ai_usage.requests + 1
            WHERE ai_usage.requests < 60 RETURNING day, requests`, [user]);
        if (!rows.length) throw failure(429, 'Дневной лимит ИИ STRAIN исчерпан. Можно использовать свой ключ.');
        value.last = now; usage.set(user, value);
        return rows[0].day;
    }
    async function slot(signal) {
        if (signal.aborted) throw failure(408, 'Запрос отменён');
        if (waiting.length >= 12) throw failure(429, 'ИИ занят. Попробуй немного позже.');
        await new Promise((resolve, reject) => {
            const entry = { resolve, reject, signal };
            waiting.push(entry);
            signal.addEventListener('abort', () => {
                const index = waiting.indexOf(entry);
                if (index >= 0) { waiting.splice(index, 1); reject(failure(408, 'Запрос отменён')); }
            }, { once: true });
            pump();
        });
    }
    function pump() {
        const now = Date.now();
        while (starts.length && starts[0] <= now - 60000) starts.shift();
        while (active < 3 && starts.length < 55 && waiting.length) {
            const entry = waiting.shift();
            if (entry.signal.aborted) { entry.reject(failure(408, 'Запрос отменён')); continue; }
            active++; starts.push(Date.now()); entry.resolve();
        }
        if (waiting.length && active < 3 && !pumpTimer) {
            pumpTimer = setTimeout(() => { pumpTimer = null; pump(); }, 1000);
            pumpTimer.unref();
        }
    }
    router.get('/ai/status', wrap(async (req, res) => {
        statusLimit(req.ip);
        try { res.json({ available: true, provider: 'RusAPIX', model: await model(), requiresAccount: true }); }
        catch (error) { res.json({ available: false, provider: 'RusAPIX', requiresAccount: true, message: error.message, availableModels: geminiModels }); }
    }));
    router.post('/ai/generate', authBeforeJson, express.json({ limit: '16mb' }), wrap(async (req, res) => {
        const me = req.viewer || await requireViewer(req);
        let acquired = false, reserved = false, delivered = false, clientClosed = false, reservedDay = null;
        const controller = new AbortController();
        const timeout = setTimeout(() => controller.abort(), 45000);
        res.on('close', () => {
            if (!res.writableEnded) {
                clientClosed = true;
                controller.abort();
            }
        });
        try {
            const selected = await model();
            const turns = messages(req.body);
            if (waiting.length >= 12) throw failure(429, 'ИИ занят. Попробуй немного позже.');
            reservedDay = await take(me.id); reserved = true;
            await slot(controller.signal); acquired = true;
            const response = await fetch(base + '/chat/completions', {
                method: 'POST', headers: { Authorization: 'Bearer ' + process.env.STRAIN_AI_API_KEY, 'Content-Type': 'application/json' },
                body: JSON.stringify({ model: selected, messages: turns, temperature: 0.2, max_tokens: Math.min(4096, Math.max(256, Number(req.body?.generationConfig?.maxOutputTokens) || 4096)), stream: false }), signal: controller.signal
            });
            if (!response.ok) {
                throw failure(response.status === 429 ? 429 : 503, response.status === 429 ? 'Лимит провайдера ИИ исчерпан. Попробуй позже или выбери свой ключ.' : 'Общий ИИ временно недоступен. Попробуй позже или выбери свой ключ.');
            }
            const reply = await response.json();
            const text = reply?.choices?.[0]?.message?.content;
            if (typeof text !== 'string' || !text.trim()) {
                throw failure(502, 'ИИ не вернул ответ. Попробуй ещё раз.');
            }
            delivered = true;
            res.json({ candidates: [{ content: { parts: [{ text }] } }] });
        } catch (error) {
            if (!res.headersSent && !res.destroyed) res.status(error.status || 503).json({ error: error.status ? error.message : 'ИИ временно недоступен. Попробуй позже.' });
        } finally {
            clearTimeout(timeout);
            if (acquired) { active--; pump(); }
            if (reserved && !delivered && !clientClosed) {
                const refundSql = reservedDay
                    ? 'UPDATE ai_usage SET requests = GREATEST(0, requests - 1) WHERE user_id = $1 AND day = $2'
                    : 'UPDATE ai_usage SET requests = GREATEST(0, requests - 1) WHERE user_id = $1 AND day = CURRENT_DATE';
                await q(refundSql, reservedDay ? [me.id, reservedDay] : [me.id]).catch(() => {});
            }
        }
    }));
}
module.exports = { registerAI };
