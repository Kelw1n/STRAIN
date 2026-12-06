'use strict';
// One-use encrypted delivery to Render using the existing deployment credential.
// Only the public key and encrypted payload may appear in workflow metadata.
const crypto = require('node:crypto');
async function main() {
    const secret = process.env.RENDER_API_KEY;
    const salt = process.env.AI_SETUP_SALT;
    if (!secret || !/^[a-f0-9]{64}$/.test(salt || '')) throw new Error('Missing deployment credential or invalid setup nonce');
    const receiver = crypto.createECDH('prime256v1');
    receiver.setPrivateKey(crypto.createHmac('sha256', secret).update('strain-ai-setup:' + salt).digest());
    if (process.env.AI_SETUP_ACTION === 'public-key') {
        console.log('::notice title=AI setup::STRAIN_AI_SETUP_PUBLIC_KEY=' + receiver.getPublicKey().toString('base64'));
        return;
    }
    if (process.env.AI_SETUP_ACTION !== 'configure') throw new Error('Unknown setup action');
    const payload = JSON.parse(Buffer.from(process.env.AI_SETUP_PAYLOAD || '', 'base64').toString('utf8'));
    const shared = receiver.computeSecret(Buffer.from(payload.publicKey, 'base64'));
    const encryptionKey = crypto.hkdfSync('sha256', shared, Buffer.from(salt, 'hex'), Buffer.from('strain-ai-setup-v1'), 32);
    const iv = Buffer.from(payload.iv, 'base64');
    const tag = Buffer.from(payload.tag, 'base64');
    if (iv.length !== 12 || tag.length !== 16) throw new Error('Invalid cipher parameters');
    const decipher = crypto.createDecipheriv('aes-256-gcm', encryptionKey, iv);
    decipher.setAAD(Buffer.from(salt));
    decipher.setAuthTag(tag);
    const key = Buffer.concat([decipher.update(Buffer.from(payload.ciphertext, 'base64')), decipher.final()]).toString('utf8');
    if (!key.startsWith('sk-') || key.length > 300 || /[\r\n]/.test(key)) throw new Error('Invalid provider key');
    console.log('::add-mask::' + key.replace(/%/g, '%25'));
    const service = process.env.RENDER_SERVICE_ID;
    if (!service) throw new Error('Existing Render service was not located');
    const response = await fetch('https://api.render.com/v1/services/' + encodeURIComponent(service) + '/env-vars/STRAIN_AI_API_KEY', {
        method: 'PUT', headers: { Authorization: 'Bearer ' + secret, 'Content-Type': 'application/json' },
        body: JSON.stringify({ value: key }), signal: AbortSignal.timeout(30000)
    });
    if (!response.ok) throw new Error('Render secret update returned HTTP ' + response.status);
    console.log('::notice title=AI setup::RusAPIX key saved in the existing Render service.');
}
main().catch(() => { console.error('::error::AI secret setup failed; secret values and API response bodies are omitted.'); process.exitCode = 1; });
