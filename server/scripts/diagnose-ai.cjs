'use strict';
// Operational probe: no user messages, health data or credentials in logs.
async function main() {
    const render = process.env.RENDER_API_KEY, service = process.env.RENDER_SERVICE_ID;
    if (!render || !service) throw new Error('Deployment configuration missing');
    const envResponse = await fetch(`https://api.render.com/v1/services/${encodeURIComponent(service)}/env-vars?limit=100`, { headers: { Authorization: 'Bearer ' + render }, signal: AbortSignal.timeout(20000) });
    if (!envResponse.ok) throw new Error('Cannot read existing Render configuration');
    const variables = await envResponse.json();
    const key = variables.find(x => x.envVar?.key === 'STRAIN_AI_API_KEY')?.envVar?.value;
    if (!key) throw new Error('AI key missing');
    console.log('::add-mask::' + key);
    const base = 'https://rusapix.ru/v1';
    const headers = { Authorization: 'Bearer ' + key, 'Content-Type': 'application/json' };
    const balance = await fetch(base + '/balance', { headers, signal: AbortSignal.timeout(15000) });
    console.log('::notice::RusAPIX balance authorization HTTP ' + balance.status);
    const prompt = 'Return only this JSON: {"text":"ok","actions":[]}';
    for (const array of [false, true]) {
        const start = Date.now();
        try {
            const response = await fetch(base + '/chat/completions', {
                method: 'POST', headers, signal: AbortSignal.timeout(40000),
                body: JSON.stringify({ model: 'google/gemini-3.8-flash', messages: [{ role: 'user', content: array ? [{ type: 'text', text: prompt }] : prompt }], max_tokens: 1024, temperature: 0.2, stream: false })
            });
            const mime = response.headers.get('content-type') || '';
            const text = await response.text();
            let data; try { data = JSON.parse(text); } catch {}
            const content = data?.choices?.[0]?.message?.content;
            const detail = { format: array ? 'parts' : 'text', status: response.status, seconds: Math.round((Date.now() - start) / 1000), mime, responseBytes: text.length, answerType: typeof content, answerChars: typeof content === 'string' ? content.length : 0, finish: data?.choices?.[0]?.finish_reason || null, errorPresent: !!data?.error };
            console.log('::notice::AI generation probe ' + JSON.stringify(detail));
        } catch { console.log('::notice::AI generation probe ' + (array ? 'parts' : 'text') + ': network timeout/error after ' + Math.round((Date.now() - start) / 1000) + ' seconds'); }
    }
}
main().catch(() => { console.error('::error::AI operational diagnostic failed; private response bodies omitted'); process.exitCode = 1; });
