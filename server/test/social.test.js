// Проверка ленты на настоящем Postgres. Без TEST_DATABASE_URL тесты пропускаются:
//   TEST_DATABASE_URL=postgres://user:pass@localhost/strain_test npm test
const test = require('node:test');
const assert = require('node:assert');
const express = require('express');
const { createSocial } = require('../social');

const url = process.env.TEST_DATABASE_URL;

// Неделя по ISO, как её считают приложения: «2026-W43».
const isoWeek = (date) => {
    const day = new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));
    day.setUTCDate(day.getUTCDate() + 4 - (day.getUTCDay() || 7));
    const week = Math.ceil(((day - new Date(Date.UTC(day.getUTCFullYear(), 0, 1))) / 864e5 + 1) / 7);
    return `${day.getUTCFullYear()}-W${String(week).padStart(2, '0')}`;
};

test('лента, профили, подписки, фото и комментарии', { skip: !url && 'нет TEST_DATABASE_URL' }, async (t) => {
    const fs = require('fs');
    const os = require('os');
    const path = require('path');
    const circlesDir = fs.mkdtempSync(path.join(os.tmpdir(), 'strain-circles-test-'));
    const social = createSocial({ databaseUrl: url, circlesDir });
    await social.pool().query('DROP TABLE IF EXISTS live_cheers, user_backups, post_moderation_log, post_moderator_grants, ai_usage, profile_media, challenge_members, challenges, weekly_stats, messages, together, comments, likes, posts, images, voices, circles, follows, users CASCADE');
    await social.init();

    const app = express();
    app.use(express.json({ limit: '2mb' }));
    app.use('/v2', social.router);
    const server = app.listen(0);
    const base = `http://127.0.0.1:${server.address().port}/v2`;
    t.after(async () => {
        server.close();
        await social.pool().end();
        fs.rmSync(circlesDir, { recursive: true, force: true });
    });

    const call = async (method, path, { token, body, raw, type, headers: extraHeaders } = {}) => {
        const headers = { ...extraHeaders };
        if (token) headers.authorization = `Bearer ${token}`;
        if (body !== undefined) headers['content-type'] = 'application/json';
        if (raw) headers['content-type'] = type || 'image/jpeg';
        const response = await fetch(base + path, {
            method,
            headers,
            body: raw || (body !== undefined ? JSON.stringify(body) : undefined)
        });
        const contentType = response.headers.get('content-type') || '';
        const data = contentType.includes('json') ? await response.json() : Buffer.from(await response.arrayBuffer());
        return { status: response.status, data, headers: response.headers };
    };

    let outsider;
    await t.test('регистрация проверяет юзернейм и не даёт занять чужой', async () => {
        assert.equal((await call('POST', '/register', { body: { username: 'ab' } })).status, 400);
        assert.equal((await call('POST', '/register', { body: { username: 'Плохо имя' } })).status, 400);
        assert.equal((await call('POST', '/register', { body: { username: 'admin' } })).status, 409);
        const ok = await call('POST', '/register', { body: { username: 'Kelw1n' } });
        assert.equal(ok.status, 201);
        outsider = ok.data;
        assert.equal(ok.data.user.username, 'kelw1n');
        assert.match(ok.data.token, /^[a-f0-9]{64}$/);
        assert.equal((await call('POST', '/register', { body: { username: 'kelw1n' } })).status, 409);
    });

    const me = (await call('POST', '/register', { body: { username: 'tim' } })).data;
    const friend = (await call('POST', '/register', { body: { username: 'semobsessed' } })).data;

    await t.test('облачная копия: два устройства не затирают историю друг друга', async () => {
        const original = { profiles: [{ id: 'p', completionLog: ['first', 'second'] }], socialToken: 'secret' };
        const write = (body, revision, token = me.token) => call('PUT', '/me/backup', {
            token, body,
            headers: revision === null ? { 'If-None-Match': '*' } : { 'If-Match': `"${revision}"` }
        });
        assert.equal((await write(original, null, null)).status, 401);
        const empty = await call('GET', '/me/backup?meta=1', { token: me.token });
        assert.equal(empty.data.exists, false);
        assert.equal(empty.data.conditionalWrites, true);
        assert.equal(empty.data.revision, null);
        assert.equal((await call('PUT', '/me/backup', { token: me.token, body: original })).status, 428, 'старый клиент не может писать без условия');

        const first = await write(original, null);
        assert.equal(first.status, 200);
        assert.match(first.data.revision, /^[a-f0-9]{32}$/);
        const loaded = await call('GET', '/me/backup', { token: me.token });
        assert.equal(loaded.data.revision, first.data.revision);
        assert.equal(JSON.parse(loaded.data.data).socialToken, null);

        const stale = { profiles: [{ id: 'p', completionLog: ['first'] }] };
        assert.equal((await write(stale, null)).status, 412, 'новый телефон не затирает существующую копию');
        assert.equal((await write(stale, first.data.revision, friend.token)).status, 412, 'версия привязана к владельцу');
        assert.equal((await call('GET', '/me/backup?meta=1', { token: friend.token })).data.exists, false);

        const newer = { profiles: [{ id: 'p', completionLog: ['first', 'second', 'third'] }] };
        const second = await write(newer, first.data.revision);
        assert.equal(second.status, 200);
        assert.notEqual(second.data.revision, first.data.revision);
        assert.equal((await write(stale, first.data.revision)).status, 412, 'устаревшая версия отклоняется');
        assert.deepEqual(JSON.parse((await call('GET', '/me/backup', { token: me.token })).data.data).profiles, newer.profiles);

        // Оба телефона прочитали одну версию. Атомарно пройти может только один.
        const contenders = [
            { profiles: [{ id: 'p', completionLog: ['device-a'] }] },
            { profiles: [{ id: 'p', completionLog: ['device-b'] }] }
        ];
        const results = await Promise.all(contenders.map(copy => write(copy, second.data.revision)));
        assert.deepEqual(results.map(r => r.status).sort(), [200, 412]);
        const winner = results.findIndex(r => r.status === 200);
        assert.deepEqual(JSON.parse((await call('GET', '/me/backup', { token: me.token })).data.data).profiles, contenders[winner].profiles);

        // После удаления и новой копии старое условие тоже не подходит (нет ABA).
        const oldRevision = results[winner].data.revision;
        await call('DELETE', '/me/backup', { token: me.token });
        assert.equal((await write(stale, oldRevision)).status, 412);
        const recreated = await write(original, null);
        assert.equal(recreated.status, 200);
        assert.notEqual(recreated.data.revision, oldRevision);
        assert.equal((await write(stale, oldRevision)).status, 412);
        await call('DELETE', '/me/backup', { token: me.token });

        // Настоящая миграция таблицы старого сервера сохраняет копию и её дату.
        await social.pool().query('ALTER TABLE user_backups DROP COLUMN revision');
        await social.pool().query('INSERT INTO user_backups (user_id, data) VALUES ($1, $2)', [me.user.id, JSON.stringify(original)]);
        const beforeMigration = (await social.pool().query('SELECT data, updated_at FROM user_backups WHERE user_id = $1', [me.user.id])).rows[0];
        const upgraded = createSocial({ databaseUrl: url });
        try { await upgraded.init(); } finally { await upgraded.pool().end(); }
        const afterMigration = (await social.pool().query('SELECT data, updated_at FROM user_backups WHERE user_id = $1', [me.user.id])).rows[0];
        assert.deepEqual(afterMigration, beforeMigration);
        const migrated = await call('GET', '/me/backup?meta=1', { token: me.token });
        assert.match(migrated.data.revision, /^[a-f0-9]{32}$/);
        assert.equal((await write(newer, migrated.data.revision)).status, 200);
        assert.equal((await call('PUT', '/me/backup', { token: me.token, body: stale, headers: { 'If-Match': '*' } })).status, 400);
        await call('DELETE', '/me/backup', { token: me.token });
    });

    await t.test('без токена профиль не меняется', async () => {
        assert.equal((await call('GET', '/me')).status, 401);
        assert.equal((await call('PATCH', '/me', { body: { bio: 'x' } })).status, 401);
        assert.equal((await call('GET', '/me', { token: 'f'.repeat(64) })).status, 401);
    });

    await t.test('правка профиля и скрытие роста и веса', async () => {
        const updated = await call('PATCH', '/me', {
            token: me.token,
            body: { bio: 'Техас, 3 раза в неделю', heightCm: 178, weightKg: 75, showBody: false, programs: [{ title: 'День 1' }], achievements: [{ id: 'path', level: 1 }] }
        });
        assert.equal(updated.status, 200);
        assert.equal(updated.data.bio, 'Техас, 3 раза в неделю');
        assert.equal(updated.data.heightCm, 178);
        const seen = await call('GET', '/users/tim', { token: friend.token });
        assert.equal(seen.data.heightCm, null, 'чужим рост не виден, если скрыт');
        assert.equal(seen.data.weightKg, null);
        assert.deepEqual(seen.data.programs, [{ title: 'День 1' }]);
        assert.equal(seen.data.isMe, false);
        assert.equal((await call('PATCH', '/me', { token: me.token, body: { username: 'semobsessed' } })).status, 409);
    });

    await t.test('подписка и счётчики', async () => {
        const followed = await call('POST', '/users/tim/follow', { token: friend.token });
        assert.equal(followed.data.followers, 1);
        assert.equal(followed.data.isFollowing, true);
        assert.equal((await call('POST', '/users/tim/follow', { token: friend.token })).data.followers, 1, 'повтор не удваивает');
        assert.equal((await call('POST', '/users/tim/follow', { token: me.token })).status, 400);
        const followers = await call('GET', '/users/tim/followers', { token: me.token });
        assert.deepEqual(followers.data.map((u) => u.username), ['semobsessed']);
        const search = await call('GET', '/users?q=semo', { token: me.token });
        assert.equal(search.data[0].username, 'semobsessed');
    });

    let photoId;
    await t.test('фото загружается только с токеном, приватное до публикации и отдаётся с кэшем', async () => {
        const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xe0, 1, 2, 3, 0xff, 0xd9]);
        assert.equal((await call('POST', '/images', { raw: jpeg })).status, 401);
        const uploaded = await call('POST', '/images', { token: me.token, raw: jpeg });
        assert.equal(uploaded.status, 201);
        photoId = uploaded.data.id;
        assert.equal((await call('GET', `/images/${photoId}`)).status, 404, 'непривязанное фото скрыто без токена');
        const fetched = await call('GET', `/images/${photoId}`, { token: me.token });
        assert.equal(fetched.status, 200);
        assert.deepEqual(fetched.data, jpeg);
        assert.match(fetched.headers.get('cache-control'), /immutable/);
        assert.equal(fetched.headers.get('vary'), 'Authorization');
    });

    let postId;
    await t.test('пост с тренировкой, повтор публикации не дублирует', async () => {
        const body = {
            clientId: 'workout-1',
            title: 'Верх',
            description: 'Нормально было',
            durationSeconds: 6480,
            volumeKg: 1470,
            sets: 18,
            effort: 7,
            photos: [photoId],
            workout: { exercises: [{ name: 'Жим лёжа', sets: [{ reps: 5, weight: 80, done: true }] }] }
        };
        const created = await call('POST', '/posts', { token: me.token, body });
        assert.equal(created.status, 201);
        postId = created.data.id;
        assert.equal(created.data.author.username, 'tim');
        assert.deepEqual(created.data.photos, [photoId]);
        assert.equal(created.data.workout.exercises[0].sets[0].weight, 80);
        const again = await call('POST', '/posts', { token: me.token, body });
        assert.equal(again.status, 200);
        assert.equal(again.data.id, postId);
        const stolen = await call('POST', '/posts', { token: friend.token, body: { ...body, clientId: 'x' } });
        assert.equal(stolen.status, 400, 'чужое фото к своему посту не прикрепить');
    });

    await t.test('лента: все и подписки', async () => {
        const all = await call('GET', '/feed');
        assert.equal(all.data.posts.length, 1);
        const mine = await call('GET', '/feed?scope=following', { token: me.token });
        assert.equal(mine.data.posts.length, 1, 'свои посты видны в подписках');
        const stranger = (await call('POST', '/register', { body: { username: 'stranger' } })).data;
        const theirs = await call('GET', '/feed?scope=following', { token: stranger.token });
        assert.equal(theirs.data.posts.length, 0);
        const profilePosts = await call('GET', '/users/tim/posts');
        assert.equal(profilePosts.data.posts.length, 1);
        assert.equal((await call('GET', '/users/tim')).data.workouts, 1);
    });

    await t.test('лайки и комментарии', async () => {
        const liked = await call('POST', `/posts/${postId}/like`, { token: friend.token });
        assert.equal(liked.data.likes, 1);
        assert.equal(liked.data.liked, true);
        assert.equal((await call('POST', `/posts/${postId}/like`, { token: friend.token })).data.likes, 1);
        const unliked = await call('DELETE', `/posts/${postId}/like`, { token: friend.token });
        assert.equal(unliked.data.likes, 0);

        assert.equal((await call('POST', `/posts/${postId}/comments`, { token: friend.token, body: { text: '  ' } })).status, 400);
        const comment = await call('POST', `/posts/${postId}/comments`, { token: friend.token, body: { text: 'Мощно 💪' } });
        assert.equal(comment.status, 201);
        assert.equal(comment.data.author.username, 'semobsessed');
        const list = await call('GET', `/posts/${postId}/comments`);
        assert.deepEqual(list.data.map((c) => c.text), ['Мощно 💪']);
        assert.equal((await call('GET', `/posts/${postId}`)).data.comments, 1);

        const stranger = (await call('GET', '/users?q=stranger')).data[0];
        assert.ok(stranger);
        // Хозяин поста удаляет чужой комментарий под своим постом.
        assert.equal((await call('DELETE', `/comments/${comment.data.id}`, { token: me.token })).status, 200);
        assert.equal((await call('GET', `/posts/${postId}/comments`)).data.length, 0);
    });

    await t.test('ответы под комментарием собираются в одну ветку', async () => {
        const root = (await call('POST', `/posts/${postId}/comments`, { token: friend.token, body: { text: 'Какой вес на присед?' } })).data;
        assert.equal(root.replyTo, null);
        const answer = await call('POST', `/posts/${postId}/comments`, { token: me.token, body: { text: '140 на 5', replyTo: root.id } });
        assert.equal(answer.status, 201);
        assert.equal(answer.data.replyTo, root.id);
        assert.equal(answer.data.replyToUsername, 'semobsessed');
        // Ответ на ответ встаёт в ту же ветку, но адресован автору ответа.
        const again = (await call('POST', `/posts/${postId}/comments`, { token: friend.token, body: { text: 'Красава', replyTo: answer.data.id } })).data;
        assert.equal(again.replyTo, root.id);
        assert.equal(again.replyToUsername, 'tim');
        assert.equal((await call('POST', `/posts/${postId}/comments`, { token: me.token, body: { text: 'x', replyTo: 'f'.repeat(24) } })).status, 404);
        const list = (await call('GET', `/posts/${postId}/comments`)).data;
        assert.deepEqual(list.map((c) => c.text), ['Какой вес на присед?', '140 на 5', 'Красава']);
        assert.equal((await call('GET', `/posts/${postId}`)).data.comments, 3);
        // Удалили корень — уходит вся ветка.
        assert.equal((await call('DELETE', `/comments/${root.id}`, { token: friend.token })).status, 200);
        assert.equal((await call('GET', `/posts/${postId}/comments`)).data.length, 0);
    });

    await t.test('личные сообщения', async () => {
        assert.equal((await call('GET', '/chats')).status, 401);
        assert.equal((await call('POST', '/chats/tim/messages', { token: me.token, body: { text: 'я' } })).status, 400, 'себе нельзя');
        assert.equal((await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: '   ' } })).status, 400);
        const first = await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: 'Го в зал?', clientId: 'm1' } });
        assert.equal(first.status, 201);
        assert.equal(first.data.fromMe, true);
        const repeat = await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: 'Го в зал?', clientId: 'm1' } });
        assert.equal(repeat.status, 200, 'повтор отправки не дублирует');
        assert.equal(repeat.data.id, first.data.id);
        await call('POST', '/chats/tim/messages', { token: friend.token, body: { text: 'Давай в 7' } });
        await call('POST', '/chats/tim/messages', { token: friend.token, body: { text: 'Возьми пояс' } });

        assert.equal((await call('GET', '/chats/unread', { token: me.token })).data.unread, 2);
        const chats = (await call('GET', '/chats', { token: me.token })).data;
        assert.equal(chats.unread, 2);
        assert.equal(chats.chats.length, 1);
        assert.equal(chats.chats[0].user.username, 'semobsessed');
        assert.equal(chats.chats[0].last.text, 'Возьми пояс');
        assert.equal(chats.chats[0].last.fromMe, false);

        const thread = (await call('GET', '/chats/semobsessed/messages', { token: me.token })).data;
        assert.deepEqual(thread.messages.map((m) => m.text), ['Возьми пояс', 'Давай в 7', 'Го в зал?'], 'новые первыми');
        assert.equal((await call('GET', '/chats/unread', { token: me.token })).data.unread, 0, 'открыли — прочитано');
        const newer = (await call('GET', `/chats/semobsessed/messages?after=${thread.messages[1].createdAt}`, { token: me.token })).data;
        assert.deepEqual(newer.messages.map((m) => m.text), ['Возьми пояс']);
        // Свои сообщения не помечаются прочитанными, пока их не открыл собеседник.
        assert.equal((await call('GET', '/chats/unread', { token: friend.token })).data.unread, 1);

        // Фото в сообщении: только своё.
        const photo = (await call('POST', '/images', { token: me.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        const foreign = (await call('POST', '/images', { token: friend.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        assert.equal((await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { image: foreign } })).status, 400);
        const withPhoto = await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { image: photo } });
        assert.equal(withPhoto.status, 201);
        assert.equal(withPhoto.data.image, photo);
        assert.equal(withPhoto.data.text, '');
        assert.equal((await call('GET', '/chats', { token: friend.token })).data.chats[0].last.image, photo);
        assert.equal((await call('DELETE', `/messages/${withPhoto.data.id}`, { token: me.token })).status, 200);
        assert.equal((await call('GET', `/images/${photo}`)).status, 404, 'с сообщением удаляется и фото');

        // Голосовое: только своё, с длительностью и волной; удаляется вместе с сообщением.
        const sound = Buffer.from('....ftypM4A voice', 'latin1');
        assert.equal((await call('POST', '/voices?durationMs=4200&waveform=0f3a', { raw: sound, type: 'audio/mp4' })).status, 401);
        assert.equal((await call('POST', '/voices?durationMs=120', { token: me.token, raw: sound, type: 'audio/mp4' })).status, 400, 'слишком короткое');
        assert.equal((await call('POST', '/voices?durationMs=90000', { token: me.token, raw: sound, type: 'audio/mp4' })).status, 400, 'дольше минуты');
        const voice = (await call('POST', '/voices?durationMs=4200&waveform=0f3a', { token: me.token, raw: sound, type: 'audio/mp4' })).data;
        assert.equal(voice.durationMs, 4200);
        const foreignVoice = (await call('POST', '/voices?durationMs=1000', { token: friend.token, raw: sound, type: 'audio/mp4' })).data.id;
        assert.equal((await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { voice: foreignVoice } })).status, 400);
        const spoken = await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { voice: voice.id } });
        assert.equal(spoken.status, 201);
        assert.deepEqual(spoken.data.voice, { id: voice.id, durationMs: 4200, waveform: '0f3a' });
        assert.equal((await call('GET', `/voices/${voice.id}`)).status, 401, 'без авторизации голосовое недоступно');
        assert.equal((await call('GET', `/voices/${voice.id}`, { token: outsider.token })).status, 404, 'постороннему голосовое недоступно');
        const back = await call('GET', `/voices/${voice.id}`, { token: friend.token });
        assert.equal(back.status, 200);
        assert.equal(back.headers.get('content-type'), 'audio/mp4');
        assert.ok(Buffer.compare(back.data, sound) === 0, 'звук приходит как был');
        const answer = await call('POST', '/chats/tim/messages', { token: friend.token, body: { text: 'Услышал', replyTo: spoken.data.id } });
        assert.equal(answer.data.replyTo.voice, true, 'в цитате видно, что это голосовое');
        assert.equal((await call('GET', '/chats', { token: friend.token })).data.chats[0].last.text, 'Услышал');
        assert.equal((await call('DELETE', `/messages/${spoken.data.id}`, { token: me.token })).status, 200);
        assert.equal((await call('GET', `/voices/${voice.id}`, { token: me.token })).status, 404, 'с сообщением удаляется и звук');
        await call('DELETE', `/messages/${answer.data.id}`, { token: friend.token });

        assert.equal((await call('DELETE', `/messages/${thread.messages[0].id}`, { token: me.token })).status, 404, 'чужое не удалить');
        assert.equal((await call('DELETE', `/messages/${first.data.id}`, { token: me.token })).status, 200);
        assert.equal((await call('GET', '/chats/tim/messages', { token: friend.token })).data.messages.length, 2);
    });

    await t.test('ответ на сообщение, реакции, «печатает» и обновления переписки', async () => {
        const question = (await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: 'Сколько жмёшь?' } })).data;
        const start = (await call('GET', '/chats/tim/messages', { token: friend.token })).data.serverTime;
        assert.ok(start > 0);
        const answer = await call('POST', '/chats/tim/messages', { token: friend.token, body: { text: '120', replyTo: question.id } });
        assert.equal(answer.status, 201);
        assert.equal(answer.data.replyTo.id, question.id);
        assert.equal(answer.data.replyTo.text, 'Сколько жмёшь?');
        assert.equal(answer.data.replyTo.fromMe, false);
        assert.equal((await call('POST', '/chats/tim/messages', { token: friend.token, body: { text: 'x', replyTo: 'f'.repeat(24) } })).status, 404);

        assert.equal((await call('POST', `/messages/${answer.data.id}/react`, { token: me.token, body: { emoji: '🍕' } })).status, 400);
        const reacted = await call('POST', `/messages/${answer.data.id}/react`, { token: me.token, body: { emoji: '🔥' } });
        assert.deepEqual(reacted.data.reactions, [{ emoji: '🔥', count: 1, mine: true }]);
        const again = await call('POST', `/messages/${answer.data.id}/react`, { token: me.token, body: { emoji: '🔥' } });
        assert.deepEqual(again.data.reactions, [], 'повтор снимает реакцию');
        await call('POST', `/messages/${answer.data.id}/react`, { token: me.token, body: { emoji: '💪' } });

        // Собеседник видит и новое сообщение, и реакцию на своё.
        const changes = (await call('GET', `/chats/tim/messages?since=${start}`, { token: friend.token })).data;
        const mine = changes.messages.find((m) => m.id === answer.data.id);
        assert.deepEqual(mine.reactions, [{ emoji: '💪', count: 1, mine: false }]);

        assert.equal((await call('POST', '/chats/tim/typing', { token: friend.token })).status, 200);
        const view = (await call('GET', '/chats/semobsessed/messages', { token: me.token })).data;
        assert.equal(view.typing, true);
        assert.ok(view.lastSeen > 0);

        // Удалённое приходит собеседнику как удалённое.
        const before = view.serverTime;
        await call('DELETE', `/messages/${question.id}`, { token: me.token });
        const gone = (await call('GET', `/chats/tim/messages?since=${before}`, { token: friend.token })).data;
        assert.equal(gone.messages.find((m) => m.id === question.id).deleted, true);
        assert.equal((await call('GET', '/chats/tim/messages', { token: friend.token })).data.messages.some((m) => m.id === question.id), false);
    });

    await t.test('правка, пересылка, «прослушано» и тренировка в переписке', async () => {
        // Свой clientId приходит обратно — по нему приложение узнаёт сообщение из очереди.
        const draft = (await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: 'Жму 100', clientId: 'q1' } })).data;
        assert.equal(draft.clientId, 'q1');
        assert.equal(draft.edited, false);
        const seenByFriend = (await call('GET', '/chats/tim/messages', { token: friend.token })).data;
        assert.equal(seenByFriend.messages.find((m) => m.id === draft.id).clientId, null, 'чужой clientId не виден');
        const reply = (await call('POST', '/chats/tim/messages', { token: friend.token, body: { text: 'Ого', replyTo: draft.id } })).data;

        const since = seenByFriend.serverTime;
        assert.equal((await call('PATCH', `/messages/${draft.id}`, { token: friend.token, body: { text: 'x' } })).status, 404, 'чужое не правится');
        assert.equal((await call('PATCH', `/messages/${draft.id}`, { token: me.token, body: { text: '  ' } })).status, 400, 'пустым не сделать');
        const edited = await call('PATCH', `/messages/${draft.id}`, { token: me.token, body: { text: 'Жму 105' } });
        assert.equal(edited.status, 200);
        assert.equal(edited.data.text, 'Жму 105');
        assert.equal(edited.data.edited, true);
        const changes = (await call('GET', `/chats/tim/messages?since=${since}`, { token: friend.token })).data.messages;
        assert.equal(changes.find((m) => m.id === draft.id).text, 'Жму 105', 'собеседник видит правку');
        assert.equal(changes.find((m) => m.id === reply.id).replyTo.text, 'Жму 105', 'и цитата в ответе обновилась');

        // Пересылка фото: копия — у другого человека, «от кого» — автор первого сообщения.
        const third = (await call('POST', '/register', { body: { username: 'thirdguy' } })).data;
        const photo = (await call('POST', '/images', { token: me.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        const original = (await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: 'Форма', image: photo } })).data;
        assert.equal((await call('GET', `/images/${photo}`)).status, 404, 'приватное фото чата недоступно без токена');
        assert.equal((await call('GET', `/images/${photo}`, { token: third.token })).status, 404, 'посторонний не видит чужое фото чата');
        assert.equal((await call('GET', `/images/${photo}`, { token: friend.token })).status, 200, 'собеседник видит фото чата');
        assert.equal((await call('POST', '/chats/semobsessed/messages', { token: third.token, body: { forward: original.id } })).status, 404, 'чужую переписку не переслать');
        const forwarded = await call('POST', '/chats/thirdguy/messages', { token: friend.token, body: { forward: original.id, clientId: 'f1' } });
        assert.equal(forwarded.status, 201);
        assert.equal(forwarded.data.text, 'Форма');
        assert.equal(forwarded.data.image, photo);
        assert.deepEqual(forwarded.data.forwarded, { username: 'tim' });
        const again = await call('POST', '/chats/tim/messages', { token: third.token, body: { forward: forwarded.data.id } });
        assert.deepEqual(again.data.forwarded, { username: 'tim' }, 'пересланное дальше — всё ещё от автора');
        assert.equal((await call('PATCH', `/messages/${forwarded.data.id}`, { token: friend.token, body: { text: 'y' } })).status, 400, 'пересланное не правится');
        await call('DELETE', `/messages/${original.id}`, { token: me.token });
        assert.equal((await call('GET', `/images/${photo}`, { token: third.token })).status, 200, 'фото живо, пока его пересланная копия на месте');
        await call('DELETE', `/messages/${forwarded.data.id}`, { token: friend.token });
        await call('DELETE', `/messages/${again.data.id}`, { token: third.token });
        assert.equal((await call('GET', `/images/${photo}`, { token: me.token })).status, 404, 'последняя копия ушла — и фото удалено');

        // Голосовое прослушано: отмечает только получатель.
        const sound = Buffer.from('....ftypM4A heard', 'latin1');
        const voice = (await call('POST', '/voices?durationMs=2000', { token: me.token, raw: sound, type: 'audio/mp4' })).data;
        const spoken = (await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { voice: voice.id } })).data;
        assert.equal(spoken.heard, false);
        await call('POST', `/messages/${spoken.id}/heard`, { token: me.token });
        assert.equal((await call('GET', '/chats/semobsessed/messages', { token: me.token })).data.messages.find((m) => m.id === spoken.id).heard, false, 'сам себе не слушатель');
        await call('POST', `/messages/${spoken.id}/heard`, { token: friend.token });
        assert.equal((await call('GET', '/chats/semobsessed/messages', { token: me.token })).data.messages.find((m) => m.id === spoken.id).heard, true);
        assert.equal((await call('PATCH', `/messages/${spoken.id}`, { token: me.token, body: { text: 'z' } })).status, 400, 'голосовое не правится');

        // Тренировка карточкой: без текста и фото — тоже сообщение.
        const card = { title: 'День 1', durationSeconds: 3600, volumeKg: 5200, sets: 15, workout: { exercises: [{ name: 'Присед', sets: [{ reps: 5, weight: 100, record: true }] }] } };
        const sent = await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { workout: card } });
        assert.equal(sent.status, 201);
        assert.deepEqual(sent.data.workout, card);
        assert.equal((await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { workout: { huge: 'x'.repeat(40_000) } } })).status, 413);
        const shared = await call('POST', '/chats/thirdguy/messages', { token: friend.token, body: { forward: sent.data.id } });
        assert.deepEqual(shared.data.workout, card, 'тренировку можно переслать дальше');
    });

    await t.test('тренируется сейчас и рейтинг недели', async () => {
        assert.equal((await call('PUT', '/me/live', { token: me.token, body: { title: 'День 1', exercise: 'Присед', done: 3, total: 5 } })).status, 200);
        const live = (await call('GET', '/live', { token: friend.token })).data;
        assert.equal(live.length, 1, 'semobsessed подписан на tim');
        assert.equal(live[0].user.username, 'tim');
        assert.equal(live[0].live.exercise, 'Присед');
        assert.equal(live[0].live.done, 3);
        assert.equal((await call('GET', '/users/tim', { token: friend.token })).data.live.total, 5);
        assert.equal((await call('GET', '/live', { token: me.token })).data.length, 0, 'на кого не подписан — не видно');
        await call('DELETE', '/me/live', { token: me.token });
        assert.equal((await call('GET', '/live', { token: friend.token })).data.length, 0);

        await call('PATCH', '/me', { token: friend.token, body: { stats: { week: '2026-W42', workouts: 3, volumeKg: 12000 } } });
        await call('PATCH', '/me', { token: me.token, body: { stats: { week: '2026-W42', workouts: 2, volumeKg: 9000 } } });
        const board = (await call('GET', '/leaderboard', { token: friend.token })).data;
        assert.deepEqual(board.map((r) => r.user.username).sort(), ['semobsessed', 'tim']);
        assert.equal(board.find((r) => r.user.isMe).stats.workouts, 3);

        // Уровень из сводки — рядом с ником в профиле, рейтинге и ленте.
        await call('PATCH', '/me', { token: me.token, body: { stats: { week: '2026-W42', workouts: 2, level: 7, xp: 2200 } } });
        const records = [{ name: 'Жим лёжа', weight: 100, reps: 5, estimate: 116.5, date: 1761500000000, lift: 'bench' }];
        await call('PATCH', '/me', { token: me.token, body: { records } });
        assert.deepEqual((await call('GET', '/users/tim', { token: friend.token })).data.records, records, 'рекорды видят друзья');
        await call('PATCH', '/me', { token: me.token, body: { records: { name: 'не список' } } });
        assert.deepEqual((await call('GET', '/users/tim', { token: friend.token })).data.records, [], 'не список — пусто');
        await call('PATCH', '/me', { token: me.token, body: { heatmap: { end: '2026-10-28', days: '0012034' } } });
        assert.deepEqual((await call('GET', '/users/tim', { token: friend.token })).data.heatmap, { end: '2026-10-28', days: '0012034' });
        await call('PATCH', '/me', { token: me.token, body: { heatmap: { end: 'вчера', days: '9' } } });
        assert.equal((await call('GET', '/users/tim', { token: friend.token })).data.heatmap, null, 'мусор вместо карты не показываем');
        const leveledUser = (await call('GET', '/users/tim', { token: friend.token })).data;
        assert.equal(leveledUser.level, 7);
        assert.equal(leveledUser.xp, 2200, 'опыт — для шкалы до следующего уровня');
        const ranked = (await call('GET', '/leaderboard', { token: friend.token })).data;
        assert.equal(ranked.find((r) => r.user.username === 'tim').user.level, 7);
        assert.equal(ranked.find((r) => r.user.username === 'semobsessed').user.level, null, 'старое приложение уровень не шлёт');
        const leveled = (await call('POST', '/posts', { token: me.token, body: { clientId: 'lvl', title: 'С уровнем' } })).data;
        assert.equal(leveled.author.level, 7);
        await call('PATCH', '/me', { token: me.token, body: { stats: { level: 'много' } } });
        const junk = (await call('GET', '/users/tim', { token: friend.token })).data;
        assert.equal(junk.level, null, 'мусор вместо уровня не показываем');
        assert.equal(junk.xp, null);
    });

    await t.test('корона победителю прошлой недели и история побед', async () => {
        const last = isoWeek(new Date(Date.now() - 7 * 864e5));
        // Прошлые недели легли в историю, пока шли: приложения шлют сводку только за идущую.
        const remember = (user, week, workouts, volumeKg) => social.pool().query(
            `INSERT INTO weekly_stats (user_id, week, workouts, volume_kg) VALUES ($1, $2, $3, $4)
             ON CONFLICT (user_id, week) DO UPDATE SET workouts = $3, volume_kg = $4`,
            [user.user.id, week, workouts, volumeKg]
        );
        await remember(friend, '2025-W01', 3, 100);
        await remember(friend, last, 4, 10000);
        await remember(me, last, 4, 12000);
        await call('PATCH', '/me', { token: me.token, body: { stats: { week: isoWeek(new Date()), workouts: 9, volumeKg: 99999 } } });
        const current = await social.pool().query('SELECT workouts FROM weekly_stats WHERE user_id = $1 AND week = $2', [me.user.id, isoWeek(new Date())]);
        assert.equal(current.rows[0].workouts, 9, 'идущая неделя пишется в историю');
        // Задним числом историю не переписать: ни прошлую неделю с уже выданной короной, ни старые.
        assert.equal((await call('PATCH', '/me', { token: friend.token, body: { stats: { week: last, workouts: 50, volumeKg: 1 } } })).status, 200);
        await call('PATCH', '/me', { token: friend.token, body: { stats: { week: '2025-W02', workouts: 50, volumeKg: 1 } } });
        const board = (await call('GET', '/leaderboard', { token: friend.token })).data;
        const tim = board.find((r) => r.user.username === 'tim');
        const sem = board.find((r) => r.user.username === 'semobsessed');
        assert.equal(tim.crown, true, 'тренировок поровну — решает тоннаж');
        assert.equal(sem.crown, false);
        assert.ok(sem.wins >= 1, 'старую неделю выиграл semobsessed');
        assert.ok(tim.wins >= 1);
        const history = (await call('GET', '/leaderboard/history', { token: friend.token })).data;
        assert.equal(history[0].week, last, 'идущая неделя ещё не выиграна');
        assert.equal(history[0].user.username, 'tim');
        assert.equal(history.at(-1).week, '2025-W01');
        assert.equal(history.some((w) => w.week === '2025-W02'), false, 'старую неделю не дописать');
    });

    await t.test('данные для чужих приложений приводятся к нужным типам', async () => {
        // Android декодирует строго: одно поле не того типа — и вся лента не открывается.
        const junk = await call('POST', '/posts', {
            token: me.token,
            body: {
                clientId: 'junk-1',
                title: 'Мусор',
                workout: {
                    program: 7,
                    extra: { keep: true },
                    exercises: [{ name: 5, sets: [{ reps: '5', weight: 'тяжело', record: 1 }, 'x', { reps: 5.4, weight: 80 }] }, 'мусор', null]
                }
            }
        });
        assert.equal(junk.status, 201);
        assert.deepEqual(junk.data.workout, { program: '7', extra: { keep: true }, exercises: [{ name: '5', sets: [{}, { reps: 5, weight: 80 }] }] });
        const stringy = await call('POST', '/posts', { token: me.token, body: { clientId: 'junk-2', workout: 'строка' } });
        assert.deepEqual(stringy.data.workout, {});
        // Мусор, который уже лежит в базе, тоже не уходит в ленту.
        await social.pool().query(`UPDATE posts SET workout = '{"exercises": [{"name": "Присед", "sets": [{"reps": "много"}]}]}' WHERE id = $1`, [stringy.data.id]);
        const feed = (await call('GET', '/feed')).data.posts;
        assert.deepEqual(feed.find((p) => p.id === stringy.data.id).workout, { exercises: [{ name: 'Присед', sets: [{}] }] });

        // Профиль: программа, медаль и рекорд без обязательного поля выпадают, числа — числа.
        await call('PATCH', '/me', {
            token: me.token,
            body: {
                programs: [{ title: 'День', groups: ['Ноги', 3, {}], exercises: [{ name: 'Присед', sets: 5, reps: 5, load: '100 кг' }, { name: 'Жим' }] }, 'x'],
                achievements: [{ id: 'path', level: 2 }, { id: 3 }, null],
                records: [{ name: 'Присед', weight: 150, reps: 3 }, { name: 'Жим' }, 'x', { name: 'Тяга', weight: '200', reps: 1 }]
            }
        });
        const profile = (await call('GET', '/users/tim', { token: friend.token })).data;
        assert.deepEqual(profile.programs, [{ title: 'День', groups: ['Ноги', '3'], exercises: [{ name: 'Присед', sets: 5, reps: '5', load: '100 кг' }] }]);
        assert.deepEqual(profile.achievements, [{ id: 'path', level: 2 }]);

        // «Сообщество»: свои тренировки — первыми, свой профиль не показывается, поиск по названию.
        await call('PATCH', '/me', {
            token: me.token,
            body: {
                programs: [
                    { title: 'День', groups: ['Ноги'], exercises: [{ name: 'Присед', sets: 5, reps: '5', load: '100 кг' }] },
                    { title: 'Руки по субботам', kind: 'template', groups: ['Руки'], exercises: [{ name: 'Молотки', sets: 3, reps: '12', load: '16 кг' }] },
                    { title: 'Пустая', kind: 'template', exercises: [] }
                ]
            }
        });
        const community = (await call('GET', '/programs', { token: friend.token })).data;
        const mine = community.filter((item) => item.author.username === 'tim');
        assert.deepEqual(mine.map((item) => [item.title, item.kind]), [['Руки по субботам', 'template'], ['День', 'program']]);
        assert.equal(mine[0].exercises[0].name, 'Молотки');
        assert.equal((await call('GET', '/programs', { token: me.token })).data.some((item) => item.author.username === 'tim'), false);
        assert.deepEqual((await call('GET', '/programs?q=руки', { token: friend.token })).data.map((item) => item.title), ['Руки по субботам']);
        assert.deepEqual(profile.records, [{ name: 'Присед', weight: 150, reps: 3 }]);

        // Сводка недели: мусор в одном профиле не ломает рейтинг всем, кто на него подписан.
        await social.pool().query(`UPDATE users SET stats = '{"week": 5, "workouts": "много", "volumeKg": null, "level": 3.6, "records": 1e12}' WHERE username = 'tim'`);
        const board = (await call('GET', '/leaderboard', { token: friend.token })).data;
        assert.deepEqual(board.find((r) => r.user.username === 'tim').stats, { week: '5', level: 4, records: 100000 });
        await call('PATCH', '/me', { token: me.token, body: { stats: [1, 2] } });
        assert.deepEqual((await call('GET', '/leaderboard', { token: friend.token })).data.find((r) => r.user.username === 'tim').stats, {});

        // Тренировка карточкой в переписке.
        const card = await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { workout: { title: 5, sets: 'много', workout: { exercises: 'x' } } } });
        assert.equal(card.status, 201);
        assert.deepEqual(card.data.workout, { title: '5', workout: {} });

        for (const post of [junk.data, stringy.data]) await call('DELETE', `/posts/${post.id}`, { token: me.token });
    });

    await t.test('кривые параметры и дробные числа — не 500', async () => {
        for (const path of ['/feed?limit=1.5', '/feed?before=1e20', '/feed?before=abc&limit=-3', '/users/tim/posts?before=99999999999999999']) {
            assert.equal((await call('GET', path)).status, 200, path);
        }
        for (const query of ['since=1e20', 'after=9e15', 'before=1e300', 'limit=2.5']) {
            assert.equal((await call('GET', `/chats/semobsessed/messages?${query}`, { token: me.token })).status, 200, query);
        }
        const tall = await call('PATCH', '/me', { token: me.token, body: { heightCm: 178.6 } });
        assert.equal(tall.status, 200);
        assert.equal(tall.data.heightCm, 179);
        const week = isoWeek(new Date());
        assert.equal((await call('PATCH', '/me', { token: me.token, body: { stats: { week, workouts: 2.5, volumeKg: 100 } } })).status, 200);
    });

    await t.test('аватарка — только своё фото, удаление поста её не трогает', async () => {
        const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xd9]);
        const foreign = (await call('POST', '/images', { token: friend.token, raw: jpeg })).data.id;
        assert.equal((await call('PATCH', '/me', { token: me.token, body: { avatar: foreign } })).data.avatar, null, 'чужое фото на аватарку не поставить');
        const own = (await call('POST', '/images', { token: me.token, raw: jpeg, type: 'image/jpeg; charset=binary' })).data.id;
        assert.equal((await call('PATCH', '/me', { token: me.token, body: { avatar: own } })).data.avatar, own);
        const post = (await call('POST', '/posts', { token: me.token, body: { clientId: 'avatar-post', photos: [own] } })).data;
        assert.equal((await call('DELETE', `/posts/${post.id}`, { token: me.token })).status, 200);
        const kept = await call('GET', `/images/${own}`);
        assert.equal(kept.status, 200, 'фото с аватарки живо после удаления поста');
        assert.equal(kept.headers.get('content-type'), 'image/jpeg');
        assert.equal(kept.headers.get('x-content-type-options'), 'nosniff');
        await call('PATCH', '/me', { token: me.token, body: { avatar: null } });
    });

    await t.test('реакции двоих в одну секунду не теряются', async () => {
        for (let attempt = 0; attempt < 5; attempt += 1) {
            const message = (await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: `Реагируйте ${attempt}` } })).data;
            await Promise.all([
                call('POST', `/messages/${message.id}/react`, { token: me.token, body: { emoji: '🔥' } }),
                call('POST', `/messages/${message.id}/react`, { token: friend.token, body: { emoji: '💪' } })
            ]);
            const seen = (await call('GET', '/chats/tim/messages', { token: friend.token })).data.messages.find((m) => m.id === message.id);
            assert.deepEqual(seen.reactions.map((r) => r.emoji).sort(), ['💪', '🔥'].sort());
        }
    });

    await t.test('челленджи: приглашение, счёт, места и победа в профиле', async () => {
        const stranger = (await call('POST', '/register', { body: { username: 'stranger.one' } })).data;
        assert.equal((await call('POST', '/challenges', { token: me.token, body: { kind: 'workouts', weeks: 1, invite: ['stranger.one'] } })).status, 400, 'незнакомого не позвать');
        assert.equal((await call('POST', '/challenges', { token: me.token, body: { kind: 'jump', weeks: 2, invite: ['semobsessed'] } })).status, 400);
        assert.equal((await call('POST', '/challenges', { token: me.token, body: { kind: 'workouts', weeks: 2, invite: [] } })).status, 400);
        assert.equal((await call('POST', '/challenges', { token: me.token, body: { kind: 'workouts', weeks: 9, invite: ['semobsessed'] } })).status, 400);
        const created = await call('POST', '/challenges', {
            token: me.token,
            body: { kind: 'workouts', weeks: 2, invite: ['SemObsessed', 'nobody.here', 'tim'], startsAt: Date.now() - 1000 }
        });
        assert.equal(created.status, 201);
        const id = created.data.id;
        assert.equal(created.data.status, 'active');
        assert.equal(created.data.endsAt - created.data.startsAt, 14 * 864e5);
        assert.deepEqual(created.data.members.map((m) => [m.user.username, m.status]), [['tim', 'joined'], ['semobsessed', 'invited']]);
        assert.equal((await call('GET', '/badges', { token: friend.token })).data.challenges, 1);
        assert.equal((await call('POST', `/challenges/${id}/join`, { token: stranger.token })).status, 404, 'чужой челлендж не виден');

        const early = await call('PUT', '/challenges/scores', { token: friend.token, body: { scores: [{ id, score: 9 }] } });
        assert.equal(early.data.updated, 0, 'до вступления счёт не принимается');
        assert.equal((await call('POST', `/challenges/${id}/join`, { token: friend.token })).data.myStatus, 'joined');
        assert.equal((await call('GET', '/badges', { token: friend.token })).data.challenges, 0);
        // Один челлендж дважды в одной отправке — засчитывается последний счёт.
        assert.equal((await call('PUT', '/challenges/scores', { token: friend.token, body: { scores: [{ id, score: 1 }, { id, score: 3, detail: '3 тренировки' }] } })).data.updated, 1);
        await call('PUT', '/challenges/scores', { token: me.token, body: { scores: [{ id, score: 2, detail: '2 тренировки' }, { id: 'nope', score: 5 }] } });
        const live = (await call('GET', '/challenges', { token: me.token })).data.find((c) => c.id === id);
        assert.deepEqual(live.members.map((m) => [m.user.username, m.place, m.detail]), [['semobsessed', 1, '3 тренировки'], ['tim', 2, '2 тренировки']]);
        assert.equal(live.owner.username, 'tim');

        // Конец и сутки на досчёт прошли — счёт закрыт, победа в профиле.
        await social.pool().query("UPDATE challenges SET starts_at = now() - interval '15 days', ends_at = now() - interval '25 hours' WHERE id = $1", [id]);
        assert.equal((await call('PUT', '/challenges/scores', { token: me.token, body: { scores: [{ id, score: 10 }] } })).data.updated, 0);
        const finished = (await call('GET', '/challenges', { token: me.token })).data.find((c) => c.id === id);
        assert.equal(finished.status, 'finished');
        assert.equal(finished.members[0].user.username, 'semobsessed');
        assert.equal((await call('GET', '/users/semobsessed', { token: me.token })).data.challengeWins, 1);
        assert.equal((await call('GET', '/users/tim', { token: me.token })).data.challengeWins, 0);
        assert.equal((await call('POST', `/challenges/${id}/leave`, { token: me.token })).status, 409);

        // Создатель удалил аккаунт — у остальных челлендж остаётся.
        await call('POST', '/users/tim/follow', { token: stranger.token });
        const orphan = (await call('POST', '/challenges', { token: stranger.token, body: { kind: 'volume', weeks: 1, invite: ['tim'] } })).data;
        await call('POST', `/challenges/${orphan.id}/join`, { token: me.token });
        assert.equal((await call('DELETE', '/me', { token: stranger.token })).status, 200);
        const kept = (await call('GET', '/challenges', { token: me.token })).data.find((c) => c.id === orphan.id);
        assert.ok(kept, 'челлендж не удалился');
        assert.equal(kept.owner, null);
        assert.deepEqual(kept.members.map((m) => m.user.username), ['tim']);
    });

    await t.test('активность: лайки, комментарии, ответы и подписчики', async () => {
        const post = (await call('POST', '/posts', { token: me.token, body: { clientId: 'act', title: 'Для активности' } })).data;
        await call('POST', `/posts/${post.id}/like`, { token: friend.token });
        const comment = (await call('POST', `/posts/${post.id}/comments`, { token: friend.token, body: { text: 'Огонь' } })).data;
        await call('POST', `/posts/${post.id}/like`, { token: me.token });
        const badges = (await call('GET', '/badges', { token: me.token })).data;
        assert.ok(badges.activity >= 3, 'лайк, комментарий и подписка');
        const activity = (await call('GET', '/activity', { token: me.token })).data;
        const kinds = activity.items.map((i) => i.kind);
        assert.ok(kinds.includes('like') && kinds.includes('comment') && kinds.includes('follow'));
        assert.ok(activity.items.every((i) => i.actor.username === 'semobsessed'), 'свои лайки в активность не попадают');
        assert.equal(activity.items.find((i) => i.kind === 'comment').text, 'Огонь');

        // Ответ мне на чужом посте — тоже активность.
        const theirs = (await call('POST', '/posts', { token: friend.token, body: { clientId: 'act2', title: 'Чужой' } })).data;
        const mineComment = (await call('POST', `/posts/${theirs.id}/comments`, { token: me.token, body: { text: 'Сколько?' } })).data;
        await call('POST', `/posts/${theirs.id}/comments`, { token: friend.token, body: { text: '150', replyTo: mineComment.id } });
        const withReply = (await call('GET', '/activity', { token: me.token })).data;
        assert.equal(withReply.items[0].kind, 'reply');
        assert.equal(withReply.items[0].postId, theirs.id);

        assert.equal((await call('POST', '/activity/seen', { token: me.token })).status, 200);
        assert.equal((await call('GET', '/badges', { token: me.token })).data.activity, 0);
        assert.ok(comment.id);
    });

    await t.test('совместная тренировка по приглашению', async () => {
        const invite = await call('POST', '/users/semobsessed/together', { token: me.token });
        assert.equal(invite.status, 201);
        assert.equal(invite.data.status, 'pending');
        assert.equal((await call('POST', '/users/semobsessed/together', { token: me.token })).data.id, invite.data.id, 'второе приглашение не плодится');
        assert.equal((await call('GET', '/badges', { token: friend.token })).data.invites, 1);

        // Приглашение — карточкой в переписке.
        const chat = (await call('GET', '/chats/tim/messages', { token: friend.token })).data;
        const card = chat.messages.find((m) => m.invite);
        assert.equal(card.invite.id, invite.data.id);
        assert.equal(card.invite.status, 'pending');

        const incoming = (await call('GET', '/together', { token: friend.token })).data;
        assert.equal(incoming.incoming[0].partner.username, 'tim');
        assert.equal((await call('POST', `/together/${invite.data.id}/accept`, { token: me.token })).status, 403, 'принимает только приглашённый');
        const accepted = await call('POST', `/together/${invite.data.id}/accept`, { token: friend.token });
        assert.equal(accepted.data.status, 'accepted');

        // Напарник видит тренировку, даже если она скрыта от подписчиков.
        await call('PUT', '/me/live', { token: me.token, body: { title: 'День 1', exercise: 'Жим', done: 2, total: 4, partnerOnly: true } });
        const active = (await call('GET', '/together', { token: friend.token })).data.active;
        assert.equal(active.partner.username, 'tim');
        assert.equal(active.partnerLive.exercise, 'Жим');
        assert.equal(active.partnerLive.partnerOnly, undefined);
        assert.equal((await call('GET', '/users/tim', { token: friend.token })).data.live, null, 'в профиле скрытая тренировка не видна');

        // Пост «вместе с»: у автора — напарник, сам он отмечен закончившим.
        const post = (await call('POST', '/posts', { token: me.token, body: { clientId: 'together1', title: 'Вдвоём', together: invite.data.id } })).data;
        assert.equal(post.partner.username, 'semobsessed');
        assert.equal((await call('GET', '/together', { token: me.token })).data.active, null, 'для закончившего совместная тренировка кончилась');
        assert.ok((await call('GET', '/together', { token: friend.token })).data.active, 'у напарника ещё идёт');
        await call('POST', `/together/${invite.data.id}/done`, { token: friend.token });
        const updated = (await call('GET', `/chats/tim/messages?since=${chat.serverTime}`, { token: friend.token })).data;
        assert.equal(updated.messages.find((m) => m.invite).invite.status, 'ended');

        // Отказ и отмена.
        const second = (await call('POST', '/users/tim/together', { token: friend.token })).data;
        assert.equal((await call('POST', `/together/${second.id}/decline`, { token: me.token })).status, 200);
        assert.equal((await call('GET', '/together', { token: me.token })).data.incoming.length, 0);
        const third = (await call('POST', '/users/tim/together', { token: friend.token })).data;
        assert.equal((await call('POST', `/together/${third.id}/cancel`, { token: friend.token })).status, 200);
        assert.equal((await call('POST', `/together/${third.id}/accept`, { token: me.token })).status, 409);
        await call('DELETE', '/me/live', { token: me.token });
    });

    await t.test('одновременные приглашения создают одну карточку', async () => {
        const requests = await Promise.all(Array.from({ length: 8 }, (_, index) => index % 2
            ? call('POST', '/users/semobsessed/together', { token: me.token })
            : call('POST', '/users/tim/together', { token: friend.token })));
        assert.equal(requests.filter(request => request.status === 201).length, 1);
        assert.ok(requests.every(request => [200, 201].includes(request.status)));
        assert.equal(new Set(requests.map(request => request.data.id)).size, 1);
        const { id } = requests[0].data;
        const count = await social.pool().query('SELECT count(*)::int FROM messages WHERE together = $1', [id]);
        assert.equal(count.rows[0].count, 1);
        const inviter = requests[0].data.fromMe ? friend : me;
        const invitee = requests[0].data.fromMe ? me : friend;
        const results = await Promise.all([
            call('POST', `/together/${id}/accept`, { token: invitee.token }),
            call('POST', `/together/${id}/cancel`, { token: inviter.token })
        ]);
        assert.deepEqual(results.map(result => result.status).sort(), [200, 409]);
        if (results[0].status === 200) await call('POST', `/together/${id}/leave`, { token: invitee.token });
    });

    await t.test('новая совместная сессия обновляет старую карточку в чате', async () => {
        const first = (await call('POST', '/users/semobsessed/together', { token: me.token })).data;
        assert.equal((await call('POST', `/together/${first.id}/accept`, { token: friend.token })).status, 200);
        await social.pool().query("UPDATE messages SET updated_at = now() - interval '1 day' WHERE together = $1", [first.id]);

        const second = (await call('POST', '/users/semobsessed/together', { token: me.token })).data;
        const since = Date.now() - 1_000;
        assert.equal((await call('POST', `/together/${second.id}/accept`, { token: friend.token })).status, 200);
        const changes = (await call('GET', `/chats/tim/messages?since=${since}`, { token: friend.token })).data;
        assert.equal(changes.messages.find(message => message.invite?.id === first.id)?.invite.status, 'ended');
        assert.equal(changes.messages.find(message => message.invite?.id === second.id)?.invite.status, 'accepted');
        await call('POST', `/together/${second.id}/leave`, { token: friend.token });
    });

    await t.test('удаление поста убирает и его фото', async () => {
        assert.equal((await call('DELETE', `/posts/${postId}`, { token: friend.token })).status, 404, 'чужой пост не удалить');
        assert.equal((await call('DELETE', `/posts/${postId}`, { token: me.token })).status, 200);
        assert.equal((await call('GET', `/posts/${postId}`)).status, 404);
        assert.equal((await call('GET', `/images/${photoId}`)).status, 404);
    });


    await t.test('время и ID сохраняют посты и сообщения на границе страниц', async () => {
        const time = '2020-01-01T00:00:00.123456Z';
        const before = Date.parse('2020-01-02');
        const ids = ['cursor-history-a', 'cursor-history-b'];
        await social.pool().query(
            `INSERT INTO posts (id, user_id, client_id, title, created_at)
             SELECT id, $1, id, id, $2 FROM unnest($3::text[]) AS id`,
            [me.user.id, time, ids]
        );
        await social.pool().query(
            `INSERT INTO messages (id, sender, recipient, text, created_at)
             SELECT id, $1, $2, id, $3 FROM unnest($4::text[]) AS id`,
            [me.user.id, friend.user.id, time, ids]
        );
        const routes = [
            ['/feed?limit=1&before=', 'posts'],
            ['/users/tim/posts?limit=1&before=', 'posts'],
            ['/chats/semobsessed/messages?limit=1&before=', 'messages']
        ];
        for (const [route, key] of routes) {
            const first = (await call('GET', route + before, { token: me.token })).data;
            assert.equal(first[key][0]?.id, ids[1]);
            assert.equal(first.next, Date.parse(time), 'старый клиент получает числовой курсор');
            assert.ok(first.nextCursor);
            const second = (await call('GET', route + first.nextCursor, { token: me.token })).data;
            assert.equal(second[key][0]?.id, ids[0]);
        }
    });

    await t.test('синхронизация чата читает все страницы изменений', async () => {
        const base = Date.now() - 20_000;
        const time = new Date(base + 1).toISOString();
        await social.pool().query(
            `INSERT INTO messages (id, sender, recipient, text, created_at, updated_at)
             SELECT 'cursor-change-' || n, $1, $2, 'test', $3, $3 FROM generate_series(1, 51) n`,
            [me.user.id, friend.user.id, time]
        );
        const url = '/chats/semobsessed/messages?changes=1&since=' + base;
        const first = (await call('GET', url, { token: me.token })).data;
        assert.equal(first.messages.length, 50);
        assert.ok(first.changeCursor);
        const received = new Set(first.messages.map(message => message.id));
        let cursor = first.changeCursor;
        for (let page = 0; page < 5 && cursor; page++) {
            const result = (await call('GET', url + '&changeCursor=' + cursor, { token: me.token })).data;
            assert.ok(result.messages.length);
            for (const message of result.messages) {
                assert.equal(received.has(message.id), false);
                received.add(message.id);
            }
            cursor = result.changeCursor;
        }
        assert.equal(cursor, null);
        assert.equal([...received].filter(id => id.startsWith('cursor-change-')).length, 51);
    });

    await t.test('пустая синхронизация не затирает накопленный прогресс', async () => {
        const week = isoWeek(new Date());
        const saved = { week, workouts: 3, volumeKg: 1000, level: 7, xp: 2200 };
        const heatmap = { end: new Date().toISOString().slice(0, 10), days: '0012034' };
        const initial = await call('PATCH', '/me', { token: me.token, body: { stats: saved, heatmap } });
        assert.equal(initial.status, 200);
        assert.equal(initial.data.level, 7);
        const blank = await call('PATCH', '/me', {
            token: me.token,
            body: { bio: 'updated', stats: { week, workouts: 0, level: 1, xp: 0 }, heatmap: null, records: [], achievements: [] }
        });
        assert.equal(blank.status, 200);
        assert.equal(blank.data.bio, 'updated');
        assert.equal(blank.data.xp, 2200);
        assert.equal(blank.data.level, 7);
        assert.deepEqual(blank.data.heatmap, heatmap);
        const [storedWeek] = (await social.pool().query(
            'SELECT workouts FROM weekly_stats WHERE user_id = $1 AND week = $2', [me.user.id, week]
        )).rows;
        assert.equal(storedWeek.workouts, 3);

        const recovered = await call('PATCH', '/me', {
            token: me.token,
            body: { stats: { week, workouts: 4, level: 8, xp: 2700 } }
        });
        assert.equal(recovered.data.level, 8);
        assert.equal(recovered.data.xp, 2700);
    });

    await t.test('живое подбадривание во время тренировки', async () => {
        // Пока друг не на тренировке — подбадривание отклоняется.
        const offline = await call('POST', '/users/semobsessed/cheer', { token: me.token, body: { preset: 'fire' } });
        assert.equal(offline.status, 400);

        // Запускаем живой статус друга, проверяем /live, самоподбадривание и неизвестную реакцию.
        assert.equal((await call('PUT', '/me/live', {
            token: friend.token,
            body: { title: 'Верх', exercise: 'Жим лёжа', done: 2, total: 4, setsDone: 6, setsTotal: 12 }
        })).status, 200);
        const selfCheer = await call('POST', '/users/semobsessed/cheer', { token: friend.token, body: { preset: 'fire' } });
        assert.equal(selfCheer.status, 400);
        const badPreset = await call('POST', '/users/semobsessed/cheer', { token: me.token, body: { preset: 'unknown' } });
        assert.equal(badPreset.status, 400);

        // Успешное подбадривание, антиспам-кулдаун 5с и однократное чтение получателем.
        const sent = await call('POST', '/users/semobsessed/cheer', { token: me.token, body: { preset: 'beast' } });
        assert.equal(sent.status, 201);
        assert.equal(sent.data.preset, 'beast');
        const cooldown = await call('POST', '/users/semobsessed/cheer', { token: me.token, body: { preset: 'push' } });
        assert.equal(cooldown.status, 429);

        const inbox = await call('GET', '/me/cheers', { token: friend.token });
        assert.equal(inbox.status, 200);
        assert.equal(inbox.data.cheers.length, 1);
        assert.equal(inbox.data.cheers[0].preset, 'beast');
        assert.equal(inbox.data.cheers[0].sender.username, 'tim');
        const emptyInbox = await call('GET', '/me/cheers', { token: friend.token });
        assert.equal(emptyInbox.data.cheers.length, 0);

        // Завершение живой тренировки очищает неполученные подбадривания.
        assert.equal((await call('POST', '/users/semobsessed/cheer', { token: outsider.token, body: { preset: 'lightweight' } })).status, 201);
        assert.equal((await call('DELETE', '/me/live', { token: friend.token })).status, 200);
        const afterFinish = await call('GET', '/me/cheers', { token: friend.token });
        assert.equal(afterFinish.data.cheers.length, 0);
    });

    await t.test('кружки: загрузка, приватность, Range, пересылка, просмотрено и удаление', async () => {
        const fakeMp4 = Buffer.concat([Buffer.from([0, 0, 0, 20]), Buffer.from('ftypisom'), Buffer.alloc(64, 0x42)]);
        const jpeg = Buffer.from([0xff, 0xd8, 0xff, 0xd9]);
        const posterId = (await call('POST', '/images', { token: me.token, raw: jpeg })).data.id;

        assert.equal((await call('POST', '/circles?durationMs=3000', { token: me.token, raw: fakeMp4, type: 'video/webm' })).status, 400);
        assert.equal((await call('POST', '/circles?durationMs=3000', { token: me.token, raw: Buffer.from('not-an-mp4'), type: 'video/mp4' })).status, 400);
        assert.equal((await call('POST', '/circles?durationMs=100', { token: me.token, raw: fakeMp4, type: 'video/mp4' })).status, 400);
        assert.equal((await call('POST', `/circles?durationMs=3000&poster=${posterId}`, { token: friend.token, raw: fakeMp4, type: 'video/mp4' })).status, 400);

        const uploaded = await call('POST', `/circles?durationMs=4200&poster=${posterId}`, { token: me.token, raw: fakeMp4, type: 'video/mp4' });
        assert.equal(uploaded.status, 201);
        const circleId = uploaded.data.id;
        assert.equal(uploaded.data.durationMs, 4200);
        assert.equal(uploaded.data.poster, posterId);

        assert.equal((await call('GET', `/circles/${circleId}`, { token: outsider.token })).status, 404);
        const ownerFull = await call('GET', `/circles/${circleId}`, { token: me.token });
        assert.equal(ownerFull.status, 200);
        assert.equal(ownerFull.headers.get('accept-ranges'), 'bytes');
        assert.equal(ownerFull.data.length, fakeMp4.length);

        const ranged = await call('GET', `/circles/${circleId}`, { token: me.token, headers: { range: 'bytes=0-15' } });
        assert.equal(ranged.status, 206);
        assert.equal(ranged.headers.get('content-range'), `bytes 0-15/${fakeMp4.length}`);
        assert.equal(ranged.data.length, 16);

        assert.equal((await call('GET', `/circles/${circleId}`, { token: me.token, headers: { range: 'bytes=9999-10000' } })).status, 416);

        const sent = await call('POST', '/chats/semobsessed/messages', {
            token: me.token,
            body: { text: '🎥 Видеосообщение', circle: circleId }
        });
        assert.equal(sent.status, 201);
        assert.equal(sent.data.circle.id, circleId);
        assert.equal(sent.data.circle.poster, posterId);
        assert.equal(sent.data.heard, false);

        assert.equal((await call('GET', `/circles/${circleId}`, { token: friend.token })).status, 200);
        assert.equal((await call('GET', `/circles/${circleId}`, { token: outsider.token })).status, 404);
        assert.equal((await call('GET', `/images/${posterId}`)).status, 404, 'превью кружка скрыто без токена');
        assert.equal((await call('GET', `/images/${posterId}`, { token: outsider.token })).status, 404, 'посторонний не видит превью кружка');
        assert.equal((await call('GET', `/images/${posterId}`, { token: friend.token })).status, 200, 'собеседник видит превью кружка');
        assert.equal((await call('PATCH', `/messages/${sent.data.id}`, { token: me.token, body: { text: 'правка' } })).status, 400);

        const chats = (await call('GET', '/chats', { token: friend.token })).data.chats;
        assert.equal(chats.find((c) => c.user.username === 'tim').last.circle.id, circleId);

        assert.equal((await call('POST', `/messages/${sent.data.id}/heard`, { token: friend.token })).status, 200);
        const afterHeard = (await call('GET', '/chats/semobsessed/messages', { token: me.token })).data.messages.find((m) => m.id === sent.data.id);
        assert.equal(afterHeard.heard, true);

        const forwarded = await call('POST', '/chats/kelw1n/messages', { token: friend.token, body: { forward: sent.data.id } });
        assert.equal(forwarded.status, 201);
        assert.equal(forwarded.data.circle.id, circleId);
        assert.equal((await call('GET', `/circles/${circleId}`, { token: outsider.token })).status, 200);
        assert.equal((await call('GET', `/images/${posterId}`, { token: outsider.token })).status, 200);

        assert.equal((await call('DELETE', `/messages/${sent.data.id}`, { token: me.token })).status, 200);
        assert.equal((await call('GET', `/circles/${circleId}`, { token: outsider.token })).status, 200);
        assert.equal((await call('GET', `/images/${posterId}`, { token: outsider.token })).status, 200);

        assert.equal((await call('DELETE', `/messages/${forwarded.data.id}`, { token: friend.token })).status, 200);
        assert.equal((await call('GET', `/circles/${circleId}`, { token: outsider.token })).status, 404);
        assert.equal(fs.existsSync(path.join(circlesDir, `${circleId}.mp4`)), false);
        assert.equal((await call('GET', `/images/${posterId}`)).status, 404);
    });

    await t.test('подбадривание напарника со скрытым статусом, отложенное прочтение и пересланные медиа при DELETE /me', async () => {
        // 1. Подбадривание в совместной тренировке с partnerOnly: true.
        const invite = (await call('POST', '/users/semobsessed/together', { token: me.token })).data;
        assert.equal((await call('POST', `/together/${invite.id}/accept`, { token: friend.token })).status, 200);
        assert.equal((await call('PUT', '/me/live', {
            token: me.token,
            body: { title: 'Низ', exercise: 'Присед', done: 1, total: 3, partnerOnly: true }
        })).status, 200);
        assert.equal((await call('POST', '/users/tim/cheer', { token: outsider.token, body: { preset: 'fire' } })).status, 400);
        assert.equal((await call('POST', '/users/tim/cheer', { token: friend.token, body: { preset: 'beast' } })).status, 201);
        assert.equal((await call('DELETE', '/me/live', { token: me.token })).status, 200);
        assert.equal((await call('POST', `/together/${invite.id}/leave`, { token: friend.token })).status, 200);

        // 2. Неполная страница изменений (moreChanges) не отмечает непрочитанные сообщения прочитанными раньше времени.
        const initialRead = (await social.pool().query(
            'SELECT count(*)::int FROM messages WHERE sender = $1 AND recipient = $2 AND read_at IS NOT NULL',
            [outsider.user.id, me.user.id]
        )).rows[0].count;
        await call('POST', '/chats/tim/messages', { token: outsider.token, body: { text: 'Первое непрочитанное' } });
        await new Promise((r) => setTimeout(r, 15));
        await call('POST', '/chats/tim/messages', { token: outsider.token, body: { text: 'Второе непрочитанное' } });
        const page1 = await call('GET', '/chats/kelw1n/messages?since=1&changes=1&limit=1', { token: me.token });
        assert.equal(page1.status, 200);
        assert.ok(page1.data.changeCursor);
        const beforeFinish = await social.pool().query(
            'SELECT count(*)::int FROM messages WHERE sender = $1 AND recipient = $2 AND read_at IS NOT NULL',
            [outsider.user.id, me.user.id]
        );
        assert.equal(beforeFinish.rows[0].count, initialRead);
        const page2 = await call('GET', `/chats/kelw1n/messages?since=1&changes=1&limit=1&changeCursor=${encodeURIComponent(page1.data.changeCursor)}`, { token: me.token });
        assert.equal(page2.status, 200);
        assert.equal(page2.data.changeCursor, null);
        const afterFinish = await social.pool().query(
            'SELECT count(*)::int FROM messages WHERE sender = $1 AND recipient = $2 AND read_at IS NOT NULL',
            [outsider.user.id, me.user.id]
        );
        assert.equal(afterFinish.rows[0].count, initialRead + 2);

        // 3. Пересланные фото и кружок с превью остаются доступными другим пользователям после DELETE /me исходного автора.
        const imgId = (await call('POST', '/images', { token: outsider.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        const sentImg = (await call('POST', '/chats/tim/messages', { token: outsider.token, body: { image: imgId } })).data;
        assert.equal((await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { forward: sentImg.id } })).status, 201);
        const circlePoster = (await call('POST', '/images', { token: outsider.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        const circleMp4 = Buffer.concat([Buffer.from([0, 0, 0, 20]), Buffer.from('ftypisom'), Buffer.alloc(32, 0x33)]);
        const circleUpload = (await call('POST', `/circles?durationMs=2500&poster=${circlePoster}`, { token: outsider.token, raw: circleMp4, type: 'video/mp4' })).data;
        const sentCircle = (await call('POST', '/chats/tim/messages', { token: outsider.token, body: { text: '🎥 Видеосообщение', circle: circleUpload.id } })).data;
        assert.equal((await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { forward: sentCircle.id } })).status, 201);
        assert.equal((await call('DELETE', '/me', { token: outsider.token })).status, 200);
        assert.equal((await call('GET', `/images/${imgId}`)).status, 404);
        assert.equal((await call('GET', `/images/${imgId}`, { token: me.token })).status, 200);
        assert.equal((await call('GET', `/circles/${circleUpload.id}`, { token: friend.token })).status, 200);
        assert.equal((await call('GET', `/images/${circlePoster}`, { token: friend.token })).status, 200);
        assert.equal((await call('GET', `/images/${circlePoster}`)).status, 404);
    });

    await t.test('правка постов, сохранённые закладки и поиск/медиа в чате', async () => {
        // 1. Правка поста (название, описание, фото) — только автор, чужое фото не прицепить.
        const imgA = (await call('POST', '/images', { token: me.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        const imgB = (await call('POST', '/images', { token: me.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        const foreignImg = (await call('POST', '/images', { token: friend.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        const created = await call('POST', '/posts', {
            token: me.token,
            body: { title: 'Жим', description: 'Старое описание', effort: 7, photos: [imgA], workout: { exercises: [] } }
        });
        assert.equal(created.status, 201);
        assert.equal(created.data.edited, false);
        assert.equal(created.data.saved, false);

        assert.equal((await call('PATCH', `/posts/${created.data.id}`, { token: friend.token, body: { title: 'Взлом' } })).status, 404);
        assert.equal((await call('PATCH', `/posts/${created.data.id}`, { token: me.token, body: { photos: [foreignImg] } })).status, 400);

        const edited = await call('PATCH', `/posts/${created.data.id}`, {
            token: me.token,
            body: { title: 'Тяжёлый жим', description: 'Обновлённое описание', effort: 9, photos: [imgB] }
        });
        assert.equal(edited.status, 200);
        assert.equal(edited.data.title, 'Тяжёлый жим');
        assert.equal(edited.data.description, 'Обновлённое описание');
        assert.equal(edited.data.effort, 9);
        assert.deepEqual(edited.data.photos, [imgB]);
        assert.equal(edited.data.edited, true);
        assert.equal((await call('GET', `/images/${imgA}`, { token: me.token })).status, 404, 'убранное из поста фото очистилось');
        assert.equal((await call('GET', `/images/${imgB}`, { token: friend.token })).status, 200);

        // 2. Закладки (сохранённые посты).
        assert.equal((await call('GET', '/posts/saved')).status, 401);
        const savedResp = await call('POST', `/posts/${created.data.id}/save`, { token: friend.token });
        assert.equal(savedResp.status, 200);
        assert.equal(savedResp.data.saved, true);
        const savedList = await call('GET', '/posts/saved', { token: friend.token });
        assert.equal(savedList.status, 200);
        assert.ok(savedList.data.posts.some((p) => p.id === created.data.id && p.saved === true));
        const unsavedResp = await call('DELETE', `/posts/${created.data.id}/save`, { token: friend.token });
        assert.equal(unsavedResp.status, 200);
        assert.equal(unsavedResp.data.saved, false);
        const savedListAfter = await call('GET', '/posts/saved', { token: friend.token });
        assert.equal(savedListAfter.data.posts.some((p) => p.id === created.data.id), false);
        await call('DELETE', `/posts/${created.data.id}`, { token: me.token });

        // 3. Поиск и вкладка медиа (фото / голосовые / кружки) в чате.
        const chatImg = (await call('POST', '/images', { token: me.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        const mText = (await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: 'Прогресс 100% на приседе_5x5' } })).data;
        const mPhoto = (await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: 'Фото зала', image: chatImg } })).data;
        const mVoice = (await call('POST', '/chats/semobsessed/messages', {
            token: me.token,
            body: {
                voice: (await call('POST', '/voices?durationMs=1800', { token: me.token, raw: Buffer.from('....ftypM4A v', 'latin1'), type: 'audio/mp4' })).data.id
            }
        })).data;
        const circlePoster = (await call('POST', '/images', { token: me.token, raw: Buffer.from([0xff, 0xd8, 0xff, 0xd9]) })).data.id;
        const circleId = (await call('POST', `/circles?durationMs=2100&poster=${circlePoster}`, {
            token: me.token,
            raw: Buffer.concat([Buffer.from([0, 0, 0, 20]), Buffer.from('ftypisom'), Buffer.alloc(32, 0x44)]),
            type: 'video/mp4'
        })).data.id;
        const mCircle = (await call('POST', '/chats/semobsessed/messages', { token: me.token, body: { text: '🎥 Видеосообщение', circle: circleId } })).data;

        const searchOk = await call('GET', `/chats/tim/search?q=${encodeURIComponent('100% на приседе_5')}`, { token: friend.token });
        assert.equal(searchOk.status, 200);
        assert.equal(searchOk.data.messages.length, 1);
        assert.equal(searchOk.data.messages[0].id, mText.id);
        const searchWildcard = await call('GET', `/chats/tim/search?q=${encodeURIComponent('100%')}`, { token: friend.token });
        assert.equal(searchWildcard.data.messages.length, 1, 'спецсимвол % экранирован и ищется буквально');
        const searchEmpty = await call('GET', '/chats/tim/search?q=%20%20', { token: friend.token });
        assert.deepEqual(searchEmpty.data.messages, []);

        const photos = await call('GET', '/chats/tim/media?kind=photo', { token: friend.token });
        assert.ok(photos.data.messages.some((m) => m.id === mPhoto.id));
        assert.ok(photos.data.messages.every((m) => Boolean(m.image)));
        const voices = await call('GET', '/chats/tim/media?kind=voice', { token: friend.token });
        assert.ok(voices.data.messages.some((m) => m.id === mVoice.id));
        assert.ok(voices.data.messages.every((m) => Boolean(m.voice)));
        const circlesMedia = await call('GET', '/chats/tim/media?kind=circle', { token: friend.token });
        assert.ok(circlesMedia.data.messages.some((m) => m.id === mCircle.id));
        assert.ok(circlesMedia.data.messages.every((m) => Boolean(m.circle)));
        const allMedia = await call('GET', '/chats/tim/media?kind=all', { token: friend.token });
        assert.ok(allMedia.data.messages.some((m) => m.id === mPhoto.id));
        assert.ok(allMedia.data.messages.some((m) => m.id === mVoice.id));
        assert.ok(allMedia.data.messages.some((m) => m.id === mCircle.id));

        await call('DELETE', `/messages/${mText.id}`, { token: me.token });
        await call('DELETE', `/messages/${mPhoto.id}`, { token: me.token });
        await call('DELETE', `/messages/${mVoice.id}`, { token: me.token });
        await call('DELETE', `/messages/${mCircle.id}`, { token: me.token });
    });

    await t.test('удаление профиля', async () => {
        assert.equal((await call('DELETE', '/me', { token: friend.token })).status, 200);
        assert.equal((await call('GET', '/users/semobsessed')).status, 404);
        assert.equal((await call('GET', '/users/tim')).data.followers, 0);
    });
});

test('без базы раздел честно отвечает 503', async (t) => {
    const social = createSocial({});
    const app = express();
    app.use('/v2', social.router);
    const server = app.listen(0);
    t.after(() => server.close());
    const response = await fetch(`http://127.0.0.1:${server.address().port}/v2/feed`);
    assert.equal(response.status, 503);
});
