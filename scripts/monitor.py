#!/usr/bin/env python3
"""Мониторинг обновлений для сайта wow-guides.

Что делает:
1. Тянет каталог аддонов Sirus (api.sirus.su/api/base/addons), сравнивает со снимком
   data/addons.json. Новые аддоны / новые версии -> записи в data/news.json.
2. Перегенерирует news.html из data/news.json.
3. Если что-то изменилось — git add/commit/push (GitHub Pages обновится сам).

Запуск: python3 scripts/monitor.py [--render-only] [--no-push]
Крон: systemd user timer wow-guides-monitor.timer (ежедневно 09:30).
"""
import json, os, subprocess, sys, time, urllib.request
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "data"
ADDONS_URL = "https://api.sirus.su/api/base/addons"
UA = "Mozilla/5.0 (X11; Linux x86_64) wow-guides-monitor/1.0"
MAX_NEWS = 200

def load(name, default):
    p = DATA / name
    if not p.exists():
        return default
    try:
        return json.loads(p.read_text(encoding="utf-8"))
    except Exception:
        return default

def save(name, obj):
    (DATA / name).write_text(json.dumps(obj, ensure_ascii=False, indent=1), encoding="utf-8")

def fetch_addons():
    req = urllib.request.Request(ADDONS_URL, headers={"User-Agent": UA, "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=25) as r:
        data = json.load(r)
    if not isinstance(data, list):
        raise ValueError("unexpected addons payload")
    return {str(a.get("id")): a for a in data if isinstance(a, dict)}

def check_addons(news):
    snap = load("addons.json", {})
    cur = fetch_addons()
    changed = False
    today = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    if not snap:
        save("addons.json", cur)
        return False
    for aid, a in cur.items():
        old = snap.get(aid)
        name = a.get("name", "?")
        if old is None:
            news.append({"date": today, "title": f"В каталоге аддонов Sirus появился {name}",
                         "text": f"Версия {a.get('version')}. Репозиторий: {a.get('repository')}.",
                         "url": "https://sirus.su/", "source": "addons"})
            changed = True
        elif old.get("version") != a.get("version") or old.get("repo_updated_at") != a.get("repo_updated_at"):
            news.append({"date": today, "title": f"Аддон {name} обновлён: v{old.get('version')} → v{a.get('version')}",
                         "text": f"Обновление в каталоге Sirus. Репозиторий: {a.get('repository')}.",
                         "url": "https://sirus.su/", "source": "addons"})
            changed = True
    if cur.keys() != snap.keys():
        save("addons.json", cur)
        changed = True
    return changed

NEWS_TMPL = """<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Новости и обновления — Sirus 3.3.5a гайды</title>
<link rel="stylesheet" href="assets/style.css">
</head>
<body>
<header><div class="wrap">
  <div class="logo">Sirus 3.3.5a <span>гайды · макросы · аддоны</span></div>
  <nav><a href="index.html">Главная</a><a href="news.html">Новости</a></nav>
</div></header>
<main class="wrap">
<h1 class="sec" style="margin-top:24px">Новости и обновления</h1>
<p style="color:var(--muted);font-size:14px">Страница обновляется автоматически: мониторинг каталога аддонов Sirus и изменений гайдов.</p>
{items}
</main>
<footer><div class="wrap">© 2026 Sirus 3.3.5a гайды · <a href="index.html">На главную</a></div></footer>
</body>
</html>
"""

def esc(s):
    return (str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"))

def render_news():
    news = load("news.json", [])
    rows = []
    for n in news:
        rows.append(f'<div class="news-item"><div class="date">{esc(n.get("date",""))}</div>'
                    f'<strong>{esc(n.get("title",""))}</strong><div>{esc(n.get("text",""))}</div>'
                    f'<div><a href="{esc(n.get("url","#"))}" target="_blank" rel="noopener">источник →</a></div></div>')
    if not rows:
        rows = ['<div class="news-item">Пока новостей нет.</div>']
    (ROOT / "news.html").write_text(NEWS_TMPL.replace("{items}", "\n".join(rows)), encoding="utf-8")

def git_sync():
    def run(*args):
        return subprocess.run(args, cwd=ROOT, capture_output=True, text=True, timeout=120)
    st = run("git", "status", "--porcelain")
    if not st.stdout.strip():
        return False
    run("git", "add", "-A")
    msg = "auto: news update " + datetime.now().strftime("%Y-%m-%d %H:%M")
    r = run("git", "commit", "-m", msg)
    r2 = run("git", "push", "origin", "HEAD")
    print("git:", r.stdout.strip().splitlines()[-1] if r.stdout.strip() else r.stderr.strip()[:200],
          "|", r2.stderr.strip()[:200] or "pushed")
    return r2.returncode == 0

def main():
    if "--render-only" not in sys.argv:
        news = load("news.json", [])
        before = len(news)
        try:
            changed = check_addons(news)
        except Exception as e:
            print("addons check failed:", e)
            changed = False
        if changed:
            news = news[-MAX_NEWS:]
            save("news.json", news)
        print(f"addons check: changed={changed}, news {before} -> {len(news)}")
    render_news()
    if "--no-push" not in sys.argv and "--render-only" not in sys.argv:
        git_sync()

if __name__ == "__main__":
    main()
