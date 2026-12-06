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
    console.log('::add-mask::' + key.replace(/%/g, '%25').replace(/\r/g, '%0D').replace(/\n/g, '%0A'));
    const base = 'https://rusapix.ru/v1';
    const headers = { Authorization: 'Bearer ' + key, 'Content-Type': 'application/json' };
    const balance = await fetch(base + '/balance', { headers, signal: AbortSignal.timeout(15000) });
    console.log('::notice::RusAPIX balance authorization HTTP ' + balance.status);
    let selectedModel = variables.find(x => x.envVar?.key === 'STRAIN_AI_MODEL')?.envVar?.value?.trim();
    if (!selectedModel) {
        const modelsRes = await fetch(base + '/models', { headers, signal: AbortSignal.timeout(15000) });
        if (modelsRes.ok) {
            const modelsData = await modelsRes.json();
            const ids = (modelsData.data || []).map(x => x.id).filter(x => typeof x === 'string');
            selectedModel = ids.find(id => id.toLowerCase().replace(/[^a-z0-9]/g, '').endsWith('gemini38flash'));
        }
    }
    selectedModel = selectedModel || 'google/gemini-3.8-flash';
    const fs = require('node:fs');
    const path = require('node:path');
    const source = fs.readFileSync(path.resolve(__dirname, '../../TexasProgram/Models/Coach.swift'), 'utf8');
    const system = source.match(/static let system = """([\s\S]*?)"""/)?.[1]?.replace(/\\\r?\n\s*/g, ' ');
    if (!system) throw new Error('Coach schema missing');
    // Synthetic profile at the same context limit as the actual trainer. No user data.
    const context = ('Программа: Техасский метод. Присед: 100 кг, жим: 80 кг, тяга: 130 кг. Тренировка: 3 подхода по 5 повторений, усилие 7 из 10.\n').repeat(100).slice(0, 9000);
    const start = Date.now();
    try {
        const response = await fetch(base + '/chat/completions', {
            method: 'POST', headers, signal: AbortSignal.timeout(50000),
            body: JSON.stringify({ model: selectedModel, messages: [
                { role: 'system', content: system + '\nДАННЫЕ:\n' + context },
                { role: 'user', content: [{ type: 'text', text: 'Как мне прогрессировать в жиме? Ответь кратко в формате JSON из инструкции.' }] }
            ], max_tokens: 4096, temperature: 0.2, stream: false })
        });
        const raw = await response.text();
        let data; try { data = JSON.parse(raw); } catch {}
        const content = data?.choices?.[0]?.message?.content;
        let answer; try { answer = JSON.parse((content || '').replace(/^```(?:json)?\s*|\s*```$/g, '')); } catch {}
        const good = response.ok && typeof (answer?.reply ?? answer?.text) === 'string' && Array.isArray(answer?.actions);
        console.log('::notice::Coach generation diagnostic ' + JSON.stringify({ status: response.status, seconds: Math.round((Date.now() - start) / 1000), contextChars: context.length, responseChars: typeof content === 'string' ? content.length : 0, coachJSON: good, finish: data?.choices?.[0]?.finish_reason || null }));
        if (!good) process.exitCode = 1;
    } catch { console.log('::error::Coach generation did not finish within the client deadline or connection was lost'); process.exitCode = 1; }

}
main().catch(() => { console.error('::error::AI operational diagnostic failed; private response bodies omitted'); process.exitCode = 1; });
