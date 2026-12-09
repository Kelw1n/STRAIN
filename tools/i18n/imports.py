"""Добавляет недостающие импорты перевода в Kotlin-файлы Android.

Запуск: python3 tools/i18n/imports.py — после правок с `L(...)`, `L10n.` и т. п.
"""
import os, re
ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), 'android/app/src')
NEEDS = {name: re.compile(r'(?<![\w.])' + re.escape(name) + tail) for name, tail in
         [('L', r'\('), ('L10n', r'\.'), ('LocalizedDateFormat', r'\('), ('AppLanguage', r'\.')]}

def strip_comments_and_strings(text):
    out = []
    i, n = 0, len(text)
    while i < n:
        if text.startswith('//', i):
            j = text.find('\n', i); i = n if j < 0 else j; continue
        if text.startswith('/*', i):
            depth, i = 1, i + 2
            while i < n and depth > 0:
                if text.startswith('/*', i): depth += 1; i += 2
                elif text.startswith('*/', i): depth -= 1; i += 2
                else: i += 1
            continue
        if text[i] == '"':
            if text.startswith('"""', i):
                j = text.find('"""', i + 3); i = n if j < 0 else j + 3; continue
            i += 1
            while i < n and text[i] != '"':
                i += 2 if text[i] == '\\' else 1
            i += 1; continue
        out.append(text[i]); i += 1
    return ''.join(out)

for sub in ['main/java', 'snapshots/java', 'test/java']:
    for folder, _, files in os.walk(os.path.join(ROOT, sub)):
        for name in files:
            if not name.endswith('.kt'): continue
            path = os.path.join(folder, name)
            text = open(path, encoding='utf-8').read()
            if re.search(r'^package com\.texasprogram\.app\.service$', text, re.M): continue
            code = strip_comments_and_strings(text)
            added = []
            for symbol, pattern in NEEDS.items():
                line = f'import com.texasprogram.app.service.{symbol}\n'
                if pattern.search(code) and line not in text:
                    first = re.search(r'^import ', text, re.M)
                    if first:
                        text = text[:first.start()] + line + text[first.start():]
                    else:
                        pkg = re.search(r'^package [^\n]+\n', text, re.M)
                        pos = pkg.end() if pkg else 0
                        prefix = '\n' if pkg else ''
                        text = text[:pos] + prefix + line + text[pos:]
                    added.append(symbol)
            if added:
                open(path, 'w', encoding='utf-8').write(text)
                print(os.path.relpath(path, ROOT), added)
