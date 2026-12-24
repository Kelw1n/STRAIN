const express = require('express');
const cors = require('cors');

const { createSocial } = require('./social');

const app = express();
const PORT = process.env.PORT || 10000;

// Прокси (Caddy) работает на loopback: доверяем X-Forwarded-For только с 127.0.0.1/::1,
// чтобы никто не мог подделать IP-адрес для обхода rate-limit при прямом подключении.
app.set('trust proxy', 'loopback');
app.disable('x-powered-by');
app.use((req, res, next) => {
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('X-Frame-Options', 'DENY');
    res.setHeader('Referrer-Policy', 'no-referrer');
    next();
});

// Enable CORS for mobile apps and web
app.use(cors());

// Тела запросов — JSON. Самое крупное поле API — 64 КБ (программы, тренировка),
// фото и голосовые идут отдельно, без JSON. Мегабайта хватает с запасом,
// а 16 МБ для /v2/ai/generate разбирается только после проверки аккаунта.
const json1mb = express.json({ limit: '1mb' });
app.use((req, res, next) => {
    const path = req.path.toLowerCase().replace(/\/+$/, '');
    return path === '/v2/ai/generate' || (path === '/v2/me/backup' && req.method === 'PUT')
        ? next()
        : json1mb(req, res, next);
});

// -----------------------------------------------------------------------------
// Health Check
// -----------------------------------------------------------------------------
app.get('/health', (req, res) => {
    res.json({
        status: 'ok',
        service: 'strain-backend',
        timestamp: Date.now(),
        social: !!process.env.DATABASE_URL,
        // Номер набора функций: проверка после выкладки ждёт именно его,
        // а не ответа ещё работающей старой версии.
        api: 12,
        sharedAI: !!process.env.STRAIN_AI_API_KEY,
        postModeration: true,
        profileShowcase: true,
        showcaseBadgeDragging: true,
        cloudBackup: true,
        coverPresets: true,
        videoCircles: true,
        postEdit: true,
        savedPosts: true,
        chatSearch: true
    });
});

app.get('/', (req, res) => {
    res.json({
        name: 'STRAIN Backend API',
        version: '2.0.0',
        endpoints: { social: '/v2', health: '/health' }
    });
});

// Старый API бро-трекера (/api/profile, /api/chat) убран: приложения давно
// работают через /v2, а он без входа принимал от кого угодно до 25 МБ
// и складывал на диск сервера.

// -----------------------------------------------------------------------------
// Лента, профили и комментарии (Postgres)
// -----------------------------------------------------------------------------
const social = createSocial({ databaseUrl: process.env.DATABASE_URL });
app.use('/v2', social.router);

// Неизвестный адрес и ошибки разбора тела — тоже JSON: приложения ждут {error},
// а стандартный ответ Express — HTML-страница, да ещё со стеком вызовов, если
// NODE_ENV не production (на Render его никто не выставляет).
app.use((req, res) => res.status(404).json({ error: 'Нет такого адреса' }));

// eslint-disable-next-line no-unused-vars
app.use((error, req, res, next) => {
    const status = Number(error && (error.status || error.statusCode)) || 500;
    if (status >= 500) console.error(req.method, req.originalUrl, error);
    if (res.headersSent) return res.end();
    const message = error && error.type === 'entity.too.large' ? 'Слишком большой запрос'
        : error && error.type === 'entity.parse.failed' ? 'Тело запроса — не JSON'
            : status >= 500 ? 'Ошибка сервера' : 'Неверный запрос';
    res.status(status >= 400 && status < 600 ? status : 500).json({ error: message });
});

if (require.main === module) {
    social.init().then(
        (ok) => console.log(ok ? 'Social: database ready' : 'Social: DATABASE_URL not set, /v2 disabled'),
        (error) => console.error('Social: database init failed:', error.message)
    );

    const HOST = process.env.HOST || '0.0.0.0';
    const httpServer = app.listen(PORT, HOST, () => {
        console.log(`STRAIN Backend running on ${HOST}:${PORT}`);
        console.log(`Health check: http://localhost:${PORT}/health`);
    });
    httpServer.requestTimeout = 90_000;
    httpServer.headersTimeout = 20_000;
    httpServer.keepAliveTimeout = 65_000;

    const shutdown = () => {
        httpServer.close(() => {
            const pool = social.pool();
            Promise.resolve(pool ? pool.end() : null).finally(() => process.exit(0));
        });
        setTimeout(() => process.exit(0), 10_000).unref();
    };
    process.once('SIGTERM', shutdown);
    process.once('SIGINT', shutdown);
}

module.exports = { app, social };
