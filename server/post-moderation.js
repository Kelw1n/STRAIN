// Grants are pinned to immutable account IDs. Keep records after account deletion:
// rerunning an approved request must never promote a new owner of the old username.
const schema = `
CREATE TABLE IF NOT EXISTS post_moderator_grants (
    request_id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL,
    requested_username TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    revoked_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS post_moderator_grants_user ON post_moderator_grants(user_id) WHERE revoked_at IS NULL;
CREATE TABLE IF NOT EXISTS post_moderation_log (
    id BIGSERIAL PRIMARY KEY,
    moderator_id TEXT NOT NULL,
    author_id TEXT NOT NULL,
    post_id TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
`;

async function canModeratePosts(query, userId) {
    const [row] = await query('SELECT EXISTS (SELECT 1 FROM post_moderator_grants WHERE user_id = $1 AND revoked_at IS NULL) AS allowed', [userId]);
    return row.allowed === true;
}

async function deletePost(pool, postId, actorId) {
    const client = await pool.connect();
    try {
        await client.query('BEGIN');
        // Authorization is enforced by this query, never by a client-supplied flag.
        const { rows } = await client.query(`DELETE FROM posts p WHERE p.id = $1 AND
            (p.user_id = $2 OR EXISTS (SELECT 1 FROM post_moderator_grants g WHERE g.user_id = $2 AND g.revoked_at IS NULL))
            RETURNING p.photos, p.user_id`, [postId, actorId]);
        const deleted = rows[0] || null;
        if (deleted && deleted.user_id !== actorId) {
            await client.query('INSERT INTO post_moderation_log (moderator_id, author_id, post_id) VALUES ($1, $2, $3)', [actorId, deleted.user_id, postId]);
        }
        await client.query('COMMIT');
        return deleted;
    } catch (error) {
        await client.query('ROLLBACK').catch(() => {});
        throw error;
    } finally {
        client.release();
    }
}

async function grantPostModeration(pool, { requestId, username }) {
    if (!/^[a-z0-9_.:-]{1,100}$/.test(requestId) || !/^[a-z0-9_.]{3,24}$/.test(username)) throw new Error('Invalid grant request');
    const client = await pool.connect();
    try {
        await client.query('BEGIN');
        await client.query('SELECT pg_advisory_xact_lock(hashtext($1))', ['strain-post-moderator:' + requestId]);
        const existing = (await client.query('SELECT * FROM post_moderator_grants WHERE request_id = $1', [requestId])).rows[0];
        let userId;
        if (existing) {
            if (existing.requested_username !== username || existing.revoked_at) throw new Error('Grant request changed or revoked; use a new reviewed request');
            userId = existing.user_id;
        } else {
            const user = (await client.query('SELECT id FROM users WHERE username = $1 FOR UPDATE', [username])).rows[0];
            if (!user) throw new Error('Requested account not found');
            userId = user.id;
            await client.query('INSERT INTO post_moderator_grants (request_id, user_id, requested_username) VALUES ($1, $2, $3)', [requestId, userId, username]);
        }
        const user = (await client.query('SELECT id, username FROM users WHERE id = $1', [userId])).rows[0];
        if (!user) throw new Error('Original account deleted; replacement username will not be promoted');
        await client.query('COMMIT');
        return user;
    } catch (error) {
        await client.query('ROLLBACK').catch(() => {});
        throw error;
    } finally {
        client.release();
    }
}

module.exports = { schema, canModeratePosts, deletePost, grantPostModeration };
