const fs = require('node:fs');
const path = require('node:path');
const { Pool } = require('pg');
const { schema, grantPostModeration } = require('../post-moderation');

async function main() {
    if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL missing');
    const pool = new Pool({ connectionString: process.env.DATABASE_URL, max: 1, connectionTimeoutMillis: 20000 });
    try {
        // Also works before the new server starts; existing tables and accounts stay intact.
        await pool.query(schema);
        const requests = JSON.parse(fs.readFileSync(path.join(__dirname, '../moderation-grants.json'), 'utf8'));
        for (const request of requests) {
            const user = await grantPostModeration(pool, request);
            console.log(`::notice::Post moderation granted to @${user.username}; account ID ${user.id}`);
            if (process.env.GITHUB_STEP_SUMMARY) fs.appendFileSync(process.env.GITHUB_STEP_SUMMARY, `Удаление постов: @${user.username}, постоянный ID \`${user.id}\`.\n`);
        }
    } finally {
        await pool.end();
    }
}
main().catch(error => {
    const known = ['Requested account not found', 'Original account deleted; replacement username will not be promoted', 'Grant request changed or revoked; use a new reviewed request'];
    console.error('::error::' + (known.includes(error.message) ? error.message : `Post moderation grant failed (${error.code || error.name})`));
    process.exitCode = 1;
});
