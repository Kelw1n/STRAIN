#!/usr/bin/env python3
"""Студийный 3D-арт упражнений STRAIN: графитовый экорше с огненными мышцами (#F25C24) и прозрачным фоном (512×512 RGBA PNG).

Рисует модель Google Gemini по описанию из exercises.json — своим ключом
(секрет GEMINI_API_KEY в настройках репозитория), в CI: .github/workflows/exercise-art.yml.
Готовые прозрачные PNG — out/<key>.png (512×512 RGBA). С флагом --sync также
копируются в ресурсы iOS и Android (`ex_<key>.png`).

    GEMINI_API_KEY=... python3 generate.py --keys all --reference squat --sync
"""

import argparse
from collections import deque
import base64
import io
import json
import os
import shutil
import sys
import time
import urllib.error
import urllib.request

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(HERE, "out")
IOS_OUT = os.path.join(ROOT, "TexasProgram", "Resources", "Exercises")
ANDROID_OUT = os.path.join(ROOT, "android", "app", "src", "main", "res", "drawable-nodpi")
API = "https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
SIZE = 512
MARGIN = 0.07

STYLE = """Create a clean 1:1 square studio 3D fitness exercise illustration for a dark-mode strength training app.
Subject: a single faceless athletic anatomical male figure sculpted from smooth matte titanium-graphite clay (medium-dark neutral gray #4E525C with crisp cool silver studio rim highlights along the upper edges and deep charcoal shadows so it reads cleanly on both pure black #000000 and light backgrounds). Clean sculpted musculature, no facial features, no hair, no clothes, no skin pores, minimal refined sculptural ecorche aesthetic.
Action: {pose}.
Equipment: minimal sleek matte dark-charcoal/iron gym equipment, zero logos, zero brand marks.
Muscle highlight: ONLY the {highlight} glow in vivid matte ember-orange (#F25C24) with clean anatomical fiber striations. Every other muscle and piece of equipment stays neutral titanium-graphite gray.
Camera: {view}, the whole body and all equipment completely inside the 1:1 square frame and centered, occupying about 78% of the frame with generous empty margin all around.
Background: pure flat uniform solid white (#FFFFFF), completely flat with ZERO floor plane, ZERO contact shadow, ZERO vignette, ZERO backdrop gradient.
Do not add any text, labels, numbers, logos, watermarks, borders, or extra people."""

REFERENCE = """The attached image is a strict style reference: match its titanium-graphite material, silver studio rim lighting, matte iron equipment finish, proportions, and vivid ember-orange (#F25C24) muscle highlight style exactly, while depicting the new exercise described above on a flat pure white (#FFFFFF) background with zero floor or shadow."""


def load_exercises():
    with open(os.path.join(HERE, "exercises.json"), encoding="utf-8") as f:
        return json.load(f)


def pick(exercises, keys):
    if keys in ("", "all"):
        return exercises
    if keys == "pilot":
        return [e for e in exercises if e.get("pilot")]
    wanted = [k.strip() for k in keys.split(",") if k.strip()]
    known = {e["key"]: e for e in exercises}
    missing = [k for k in wanted if k not in known]
    if missing:
        sys.exit(f"Нет в exercises.json: {', '.join(missing)}")
    return [known[k] for k in wanted]


def prompt(exercise):
    return STYLE.format(pose=exercise["pose"], highlight=exercise["highlight"], view=exercise["view"])


def request(model, key, parts):
    body = {
        "contents": [{"parts": parts}],
        "generationConfig": {"responseModalities": ["IMAGE"], "imageConfig": {"aspectRatio": "1:1"}},
    }
    req = urllib.request.Request(
        API.format(model=model),
        data=json.dumps(body).encode(),
        headers={"Content-Type": "application/json", "x-goog-api-key": key},
    )
    with urllib.request.urlopen(req, timeout=180) as response:
        return json.load(response)


def image_from(answer):
    for candidate in answer.get("candidates", []):
        for part in candidate.get("content", {}).get("parts", []):
            data = part.get("inlineData") or part.get("inline_data")
            if data and data.get("data"):
                return base64.b64decode(data["data"])
    reason = [c.get("finishReason") for c in answer.get("candidates", [])]
    raise RuntimeError(f"в ответе нет картинки (finishReason={reason}, feedback={answer.get('promptFeedback')})")


def generate(model, key, exercise, reference, ref_mime):
    parts = [{"text": prompt(exercise) + ("\n" + REFERENCE if reference else "")}]
    if reference:
        parts.append({"inline_data": {"mime_type": ref_mime, "data": base64.b64encode(reference).decode()}})
    delay = 20
    for attempt in range(4):
        try:
            return image_from(request(model, key, parts))
        except urllib.error.HTTPError as error:
            text = error.read().decode(errors="replace")[:600]
            if error.code in (429, 500, 502, 503, 504) and attempt < 3:
                print(f"  {error.code}, повтор через {delay} с: {text[:200]}", flush=True)
                time.sleep(delay)
                delay *= 2
                continue
            raise RuntimeError(f"HTTP {error.code}: {text}") from None
        except RuntimeError:
            if attempt < 3:
                time.sleep(5)
                continue
            raise


def to_transparent_square(raw):
    """Удаляет белый фон (внешний и замкнутые просветы >= 24px), снимает белую кайму
    un-premultiply и центрирует фигуру в 512×512 RGBA PNG с равномерным отступом."""
    img = Image.open(io.BytesIO(raw)).convert("RGBA")
    w, h = img.size
    px = list(img.getdata())

    is_white = [False] * (w * h)
    for i, (r, g, b, a) in enumerate(px):
        if a < 10 or (min(r, g, b) >= 240 and max(r, g, b) - min(r, g, b) <= 12):
            is_white[i] = True

    is_bg = [False] * (w * h)
    visited = [False] * (w * h)
    for i in range(w * h):
        if not is_white[i] or visited[i]:
            continue
        comp = []
        q = deque([i])
        visited[i] = True
        touches_border = False
        while q:
            cur = q.popleft()
            comp.append(cur)
            cx, cy = cur % w, cur // w
            if cx == 0 or cy == 0 or cx == w - 1 or cy == h - 1:
                touches_border = True
            for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                if 0 <= nx < w and 0 <= ny < h:
                    ni = ny * w + nx
                    if not visited[ni] and is_white[ni]:
                        visited[ni] = True
                        q.append(ni)
        if touches_border or len(comp) >= 24:
            for idx in comp:
                is_bg[idx] = True

    dist = [0 if bg else 99 for bg in is_bg]
    dq = deque()
    for i, bg in enumerate(is_bg):
        if not bg:
            continue
        cx, cy = i % w, i // w
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                ni = ny * w + nx
                if dist[ni] > 1:
                    dist[ni] = 1
                    dq.append(ni)
    while dq:
        cur = dq.popleft()
        if dist[cur] >= 3:
            continue
        cx, cy = cur % w, cur // w
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                ni = ny * w + nx
                if dist[ni] > dist[cur] + 1:
                    dist[ni] = dist[cur] + 1
                    dq.append(ni)

    out_px = [(0, 0, 0, 0)] * (w * h)
    min_x, min_y, max_x, max_y = w, h, -1, -1
    for i, (r, g, b, a) in enumerate(px):
        if is_bg[i]:
            continue
        hi, lo = max(r, g, b), min(r, g, b)
        if dist[i] <= 3 and (hi - lo) < 32 and lo > 135:
            lum = 0.299 * r + 0.587 * g + 0.114 * b
            bg_t = 248.0 if dist[i] == 1 else 252.0
            fg_r = 120.0 if dist[i] == 1 else 150.0
            alpha = max(0.0, min(1.0, (bg_t - lum) / (bg_t - fg_r)))
            if alpha < 0.04:
                continue
            r = max(0, min(255, round((r - (1.0 - alpha) * 255.0) / alpha)))
            g = max(0, min(255, round((g - (1.0 - alpha) * 255.0) / alpha)))
            b = max(0, min(255, round((b - (1.0 - alpha) * 255.0) / alpha)))
            a = round(alpha * 255.0)
        out_px[i] = (r, g, b, a)
        if a > 20:
            x, y = i % w, i // w
            min_x = min(min_x, x)
            min_y = min(min_y, y)
            max_x = max(max_x, x)
            max_y = max(max_y, y)

    cleaned = Image.new("RGBA", (w, h))
    cleaned.putdata(out_px)
    if max_x >= min_x and max_y >= min_y:
        cropped = cleaned.crop((min_x, min_y, max_x + 1, max_y + 1))
    else:
        cropped = cleaned

    cw, ch = cropped.size
    avail = int(round(SIZE * (1.0 - 2.0 * MARGIN)))
    scale = avail / max(cw, ch)
    dw, dh = max(1, int(round(cw * scale))), max(1, int(round(ch * scale)))
    resized = cropped.resize((dw, dh), Image.LANCZOS)
    canvas = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    canvas.paste(resized, ((SIZE - dw) // 2, (SIZE - dh) // 2), resized)
    return canvas


def sync_to_apps():
    os.makedirs(IOS_OUT, exist_ok=True)
    os.makedirs(ANDROID_OUT, exist_ok=True)
    copied = 0
    for exercise in load_exercises():
        src = os.path.join(OUT, exercise["key"] + ".png")
        if not os.path.exists(src):
            continue
        name = f"ex_{exercise['key']}.png"
        shutil.copy2(src, os.path.join(IOS_OUT, name))
        shutil.copy2(src, os.path.join(ANDROID_OUT, name))
        copied += 1
    print(f"Синхронизировано в iOS и Android: {copied} иконок")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--keys", default="pilot", help="pilot, all или ключи через запятую")
    parser.add_argument("--model", default="gemini-nano-banana-3")
    parser.add_argument("--force", action="store_true", help="перерисовать уже готовые")
    parser.add_argument("--reference", default="", help="ключ готовой картинки — образец стиля")
    parser.add_argument("--sync", action="store_true", help="скопировать готовые PNG в iOS и Android")
    args = parser.parse_args()

    key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not key:
        sys.exit("Нет ключа: добавь секрет GEMINI_API_KEY в Settings → Secrets and variables → Actions.")

    os.makedirs(OUT, exist_ok=True)
    reference = None
    ref_mime = "image/png"
    if args.reference:
        path = os.path.join(OUT, args.reference + ".png")
        if not os.path.exists(path):
            sys.exit(f"Образца {args.reference}.png ещё нет в out/")
        with open(path, "rb") as f:
            reference = f.read()

    failed = []
    done = 0
    for exercise in pick(load_exercises(), args.keys):
        path = os.path.join(OUT, exercise["key"] + ".png")
        if os.path.exists(path) and not args.force:
            continue
        own_reference = reference if exercise["key"] != args.reference else None
        print(f"→ {exercise['key']} — {exercise['name']}", flush=True)
        try:
            raw = generate(args.model, key, exercise, own_reference, ref_mime)
            to_transparent_square(raw).save(path, "PNG", optimize=True)
            done += 1
        except Exception as error:  # noqa: BLE001 — одна неудача не останавливает остальные
            print(f"  ✗ {error}", flush=True)
            failed.append(exercise["key"])
            if "HTTP 4" in str(error) and "429" not in str(error) and done == 0:
                break

    if args.sync:
        sync_to_apps()

    print(f"Готово: {done}, не вышло: {len(failed)} {' '.join(failed)}")
    if failed and done == 0:
        sys.exit(1)


if __name__ == "__main__":
    main()
