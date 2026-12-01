# /// script
# requires-python = ">=3.10"
# dependencies = ["patchright==1.64.4", "requests"]
# ///
"""
suno_api.py — Automated Suno music generation pipeline.

Uses patchright (anti-detection Playwright) to drive the Suno web UI. The web UI
handles captcha internally — generation goes through even when captcha appears.
After submission, we poll the Suno REST API for completion and download.

Usage:
    # Single track:
    uv run tools/suno_api.py --world 2 --track-id overworld_suburban

    # Batch — all remaining tracks:
    uv run tools/suno_api.py --batch --world all --shared --skip-existing

    # Regenerate unpinned tracks with prompt tweaks:
    uv run tools/suno_api.py --batch --world all --shared --regenerate --weirdness 0

    # Pin tracks you're happy with:
    uv run tools/suno_api.py --pin overworld_medieval village_medieval

    # Unpin to allow regeneration:
    uv run tools/suno_api.py --unpin overworld_medieval

    # List all tracks with pin/generation status:
    uv run tools/suno_api.py --list

    # Edit prompts in $EDITOR:
    uv run tools/suno_api.py --edit-prompts

    # Login (first time only):
    uv run tools/suno_api.py --login

First run:
    uv run patchright install chromium
"""

from __future__ import annotations

import argparse
import base64
import fcntl
import json
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import date
from pathlib import Path

import requests
from patchright.sync_api import sync_playwright, Page, BrowserContext

PROJECT_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_OUTPUT_DIR = PROJECT_ROOT / "assets" / "audio" / "music"
MANIFEST_PATH = PROJECT_ROOT / "data" / "music_manifest.json"
PROMPTS_PATH = PROJECT_ROOT / "tools" / "music_prompts.json"
PROFILE_DIR = PROJECT_ROOT / "tmp" / "suno-browser-profile"

SUNO_API = "https://studio-api.prod.suno.com"
SUNO_CREATE_URL = "https://suno.com/create"

POLL_INTERVAL = 10
MAX_POLL_SEC = 600

# Human-like timing ranges (milliseconds)
HUMAN_THINK_MS = (1500, 3500)       # Pause before acting (reading the UI)
HUMAN_TYPE_CHAR_MS = (30, 90)       # Per-character typing speed (~80-120 WPM)
HUMAN_FIELD_GAP_MS = (800, 2000)    # Pause between form fields
HUMAN_PRE_CLICK_MS = (500, 1500)    # Pause before clicking a button
HUMAN_POST_CLICK_MS = (2000, 5000)  # Pause after clicking (watching result)
INTER_TRACK_MS = (15000, 30000)     # Gap between track generations


def _human_delay(range_ms: tuple[int, int]) -> None:
    """Sleep for a random duration within the given ms range."""
    ms = random.randint(range_ms[0], range_ms[1])
    time.sleep(ms / 1000.0)


def _jittered_poll_interval() -> float:
    """Return a jittered poll interval (8-14s instead of fixed 10s)."""
    return POLL_INTERVAL + random.uniform(-2, 4)


def _fetch_feed_page0(jwt: str) -> list[dict]:
    """Read /api/feed/?page=0 with the given Bearer JWT — the stable clip-list
    endpoint used as an interceptor fallback (per suno-ai msg 2496). Returns
    an empty list on any failure so callers can degrade gracefully."""
    try:
        r = requests.get(
            "https://studio-api-prod.suno.com/api/feed/?page=0",
            headers={
                "Authorization": f"Bearer {jwt}",
                "User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
            },
            timeout=15,
        )
        if r.status_code != 200:
            return []
        data = r.json()
        if isinstance(data, list):
            return data
        return data.get("clips", data.get("data", []))
    except Exception:
        return []

WORLD_SUFFIXES = {
    1: "medieval", 2: "suburban", 3: "steampunk",
    4: "industrial", 5: "digital", 6: "abstract",
}


def die(msg: str) -> None:
    print(f"ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


# ---------------------------------------------------------------------------
# Manifest helpers
# ---------------------------------------------------------------------------

def load_manifest() -> dict:
    if MANIFEST_PATH.exists():
        with MANIFEST_PATH.open() as fh:
            return json.load(fh)
    return {"_comment": "Music manifest for Cowardly Irregular", "tracks": {},
            "tier_priority": ["T3", "T2", "T1"]}


def update_manifest_atomic(track_key: str, entry: dict) -> None:
    MANIFEST_PATH.parent.mkdir(parents=True, exist_ok=True)
    lock_path = MANIFEST_PATH.with_suffix(".lock")
    with lock_path.open("w") as lock_fh:
        fcntl.flock(lock_fh, fcntl.LOCK_EX)
        try:
            manifest = load_manifest()
            if "tracks" not in manifest:
                manifest["tracks"] = {}
            manifest["tracks"][track_key] = entry
            with MANIFEST_PATH.open("w") as fh:
                json.dump(manifest, fh, indent=2)
        finally:
            fcntl.flock(lock_fh, fcntl.LOCK_UN)


# ---------------------------------------------------------------------------
# Pin management
# ---------------------------------------------------------------------------

def pin_tracks(track_ids: list[str]) -> None:
    manifest = load_manifest()
    tracks = manifest.get("tracks", {})
    for tid in track_ids:
        if tid not in tracks:
            print(f"  WARNING: '{tid}' not in manifest, skipping")
            continue
        tracks[tid]["pinned"] = True
        print(f"  Pinned: {tid}")
    with MANIFEST_PATH.open("w") as fh:
        json.dump(manifest, fh, indent=2)


def unpin_tracks(track_ids: list[str]) -> None:
    manifest = load_manifest()
    tracks = manifest.get("tracks", {})
    for tid in track_ids:
        if tid not in tracks:
            print(f"  WARNING: '{tid}' not in manifest, skipping")
            continue
        tracks[tid].pop("pinned", None)
        print(f"  Unpinned: {tid}")
    with MANIFEST_PATH.open("w") as fh:
        json.dump(manifest, fh, indent=2)


def is_pinned(track_id: str) -> bool:
    manifest = load_manifest()
    return manifest.get("tracks", {}).get(track_id, {}).get("pinned", False)


def list_tracks() -> None:
    manifest = load_manifest()
    tracks = manifest.get("tracks", {})
    prompts = load_prompts()
    all_world_tracks = set()
    for wk, wd in prompts.get("worlds", {}).items():
        suffix = WORLD_SUFFIXES.get(int(wk), wk)
        for tt in wd.get("tracks", {}):
            all_world_tracks.add(f"{tt}_{suffix}")
    for st in prompts.get("shared_tracks", {}):
        all_world_tracks.add(st)

    print(f"\n{'Track ID':<30s} {'Status':<12s} {'Pinned':<8s} {'Duration':<10s} {'Title'}")
    print("-" * 90)
    for tid in sorted(all_world_tracks):
        entry = tracks.get(tid, {})
        if entry:
            status = "generated"
            pinned = "YES" if entry.get("pinned") else ""
            dur = f"{entry.get('duration', 0):.0f}s"
            title = entry.get("title", "")
        else:
            status = "missing"
            pinned = ""
            dur = ""
            title = ""
        print(f"  {tid:<30s} {status:<12s} {pinned:<8s} {dur:<10s} {title}")
    pinned_count = sum(1 for e in tracks.values() if e.get("pinned"))
    print(f"\n{len(tracks)}/{len(all_world_tracks)} generated, {pinned_count} pinned")


# ---------------------------------------------------------------------------
# Weirdness / prompt variation
# ---------------------------------------------------------------------------

def apply_weirdness(title: str, style: str, prompt: str, weirdness: int,
                    take: int = 0) -> tuple[str, str, str]:
    """Mutate title/style/prompt based on weirdness level (0-5).

    0 = exact same prompt (reroll — Suno varies output naturally)
    1 = append take number to title (different seed, same vibe)
    2 = shuffle style tag order
    3 = drop one style tag, add a complementary one
    4 = rewrite prompt ending for variation
    5 = significant style mutation
    """
    if weirdness == 0:
        return title, style, prompt

    # Level 1+: title variation
    if take > 0:
        title = f"{title} (take {take + 1})"

    if weirdness >= 2:
        # Shuffle style tags
        tags = [t.strip() for t in style.split(",") if t.strip()]
        random.shuffle(tags)
        style = ", ".join(tags)

    if weirdness >= 3:
        # Drop one tag and add a variation
        tags = [t.strip() for t in style.split(",") if t.strip()]
        if len(tags) > 2:
            dropped = tags.pop(random.randint(0, len(tags) - 1))
            alternatives = {
                "harp": "lyre", "strings": "chamber strings", "brass": "horns",
                "piano": "keys", "synth": "analog synth", "drums": "percussion",
                "orchestral": "symphonic", "lo-fi": "lo-fi tape hiss",
                "chiptune": "8-bit", "ambient": "atmospheric", "guitar": "acoustic guitar",
                "flute": "pan flute", "organ": "church organ", "bass": "deep bass",
                "gentle": "soft", "aggressive": "intense", "mysterious": "enigmatic",
                "epic": "grandiose", "dark": "brooding", "bright": "luminous",
            }
            # Try to find a related alternative
            alt = alternatives.get(dropped.lower(), f"variation on {dropped}")
            tags.append(alt)
            style = ", ".join(tags)

    if weirdness >= 4:
        # Add a variation suffix to the prompt
        suffixes = [
            ", with a slightly different melodic approach",
            ", exploring an alternate arrangement",
            ", with emphasis on rhythmic variation",
            ", with a more dynamic range",
            ", leaning into the harmonic undertones",
        ]
        prompt = prompt.rstrip(".") + random.choice(suffixes)

    if weirdness >= 5:
        # Add a mood modifier to the style
        moods = ["ethereal", "raw", "cinematic", "intimate", "expansive",
                 "textured", "layered", "stripped-back"]
        style = style + ", " + random.choice(moods)

    return title, style, prompt


# ---------------------------------------------------------------------------
# Prompt editing
# ---------------------------------------------------------------------------

def edit_prompts() -> None:
    """Open music_prompts.json in $EDITOR for manual prompt tweaking."""
    editor = os.environ.get("EDITOR", os.environ.get("VISUAL", ""))
    if not editor:
        # Try to find a sensible default
        for candidate in ("nano", "vim", "vi"):
            if shutil.which(candidate):
                editor = candidate
                break
    if not editor:
        die("No $EDITOR set and no editor found. Set EDITOR env var.")

    # Make a backup
    backup = PROMPTS_PATH.with_suffix(".json.bak")
    shutil.copy2(PROMPTS_PATH, backup)

    # Open editor
    print(f"Opening {PROMPTS_PATH.name} in {editor}...")
    result = subprocess.run([editor, str(PROMPTS_PATH)])
    if result.returncode != 0:
        print("Editor exited with error, restoring backup.")
        shutil.copy2(backup, PROMPTS_PATH)
        return

    # Validate JSON
    try:
        with PROMPTS_PATH.open() as fh:
            data = json.load(fh)
        # Basic structure check
        assert "worlds" in data, "Missing 'worlds' key"
        assert "shared_tracks" in data, "Missing 'shared_tracks' key"
        print("Prompts updated and validated.")
    except (json.JSONDecodeError, AssertionError) as e:
        print(f"Invalid JSON after edit: {e}")
        print("Restoring backup.")
        shutil.copy2(backup, PROMPTS_PATH)
        return

    # Show diff
    diff = subprocess.run(
        ["diff", "--color=always", "-u", str(backup), str(PROMPTS_PATH)],
        capture_output=True, text=True,
    )
    if diff.stdout.strip():
        print("\nChanges:")
        print(diff.stdout)
    else:
        print("No changes made.")

    backup.unlink(missing_ok=True)


# ---------------------------------------------------------------------------
# World template helpers
# ---------------------------------------------------------------------------

def load_prompts() -> dict:
    if not PROMPTS_PATH.exists():
        die(f"music_prompts.json not found at {PROMPTS_PATH}")
    with PROMPTS_PATH.open() as fh:
        return json.load(fh)


def load_world_template(world: int, track_id: str) -> dict:
    prompts = load_prompts()
    worlds = prompts.get("worlds", {})
    key = str(world)
    if key not in worlds:
        die(f"World {world} not found.")
    world_data = worlds[key]
    tracks = world_data.get("tracks", {})
    shared = prompts.get("shared_tracks", {})
    track_type = track_id
    for suffix in ("_medieval", "_suburban", "_steampunk", "_industrial",
                   "_digital", "_abstract"):
        if track_type.endswith(suffix):
            track_type = track_type[: -len(suffix)]
            break
    if track_type in tracks:
        entry = tracks[track_type]
    elif track_id in shared:
        entry = shared[track_id]
    elif track_type in shared:
        entry = shared[track_type]
    else:
        die(f"Track type '{track_type}' not found in world {world}.")
    result = dict(entry)
    if "title_template" in result:
        result["title"] = result.pop("title_template")
    return result


def build_batch_queue(world_arg: str | int | None, shared: bool) -> list[dict]:
    prompts = load_prompts()
    queue = []
    if world_arg == "all":
        worlds = list(range(1, 7))
    elif world_arg is not None:
        worlds = [int(world_arg)]
    else:
        worlds = []
    for w in worlds:
        suffix = WORLD_SUFFIXES[w]
        world_data = prompts["worlds"][str(w)]
        for track_type, template in world_data.get("tracks", {}).items():
            t = dict(template)
            if "title_template" in t:
                t["title"] = t.pop("title_template")
            queue.append({
                "track_id": f"{track_type}_{suffix}",
                "title": t.get("title", ""),
                "style": t.get("style", ""),
                "prompt": t.get("prompt", ""),
            })
    if shared:
        for track_id, template in prompts.get("shared_tracks", {}).items():
            t = dict(template)
            if "title_template" in t:
                t["title"] = t.pop("title_template")
            queue.append({
                "track_id": track_id,
                "title": t.get("title", ""),
                "style": t.get("style", ""),
                "prompt": t.get("prompt", ""),
            })
    return queue


# ---------------------------------------------------------------------------
# Audio helpers
# ---------------------------------------------------------------------------

def convert_to_ogg(src: Path, dest: Path) -> None:
    print(f"  Converting to OGG: {dest.name}")
    result = subprocess.run(
        ["ffmpeg", "-y", "-i", str(src), "-map", "0:a:0", "-vn", "-ac", "1", "-c:a", "libvorbis", "-b:a", "96k", str(dest)],
        capture_output=True, text=True,
    )
    if result.returncode != 0:
        die(f"ffmpeg failed: {result.stderr[-300:]}")
    print(f"  OGG: {dest} ({dest.stat().st_size // 1024} KB)")


def probe_duration(path: Path) -> float:
    try:
        result = subprocess.run(
            ["ffprobe", "-v", "quiet", "-print_format", "json", "-show_streams", str(path)],
            capture_output=True, text=True, timeout=15,
        )
        for s in json.loads(result.stdout).get("streams", []):
            if s.get("duration"):
                return float(s["duration"])
    except Exception:
        pass
    return 0.0


# ---------------------------------------------------------------------------
# JWT auth via Clerk
# ---------------------------------------------------------------------------

def _jwt_from_cookie_env() -> str | None:
    """Extract valid JWT from SUNO_COOKIE env var."""
    cookie = os.environ.get("SUNO_COOKIE", "")
    for part in cookie.split(";"):
        part = part.strip()
        if part.startswith("__session=") and not part.startswith("__session_"):
            jwt = part[len("__session="):]
            try:
                payload = jwt.split(".")[1]
                payload += "=" * (4 - len(payload) % 4)
                data = json.loads(base64.b64decode(payload))
                if data.get("exp", 0) > time.time() + 60:
                    return jwt
            except Exception:
                pass
    return None


def refresh_jwt_clerk() -> str | None:
    """Refresh JWT via Clerk REST API."""
    clerk_client = os.environ.get("CLERK_CLIENT", "").strip()
    session_id = os.environ.get("CLERK_SESSION_ID", "").strip()
    if not clerk_client or not session_id:
        return None
    try:
        resp = requests.post(
            f"https://auth.suno.com/v1/client/sessions/{session_id}/tokens",
            headers={"Cookie": f"__client={clerk_client}"},
            timeout=15,
        )
        if resp.status_code == 200:
            return resp.json().get("jwt", "")
    except Exception:
        pass
    return None


def get_fresh_jwt() -> str:
    """Get JWT — try cookie env, then Clerk refresh."""
    jwt = _jwt_from_cookie_env()
    if jwt:
        return jwt
    jwt = refresh_jwt_clerk()
    if jwt:
        return jwt
    die("Could not get JWT. Run: uv run tools/suno_api.py --login")
    return ""


def suno_headers(jwt: str) -> dict:
    return {"Authorization": f"Bearer {jwt}", "Content-Type": "application/json"}


def check_credits(jwt: str) -> int:
    resp = requests.get(f"{SUNO_API}/api/billing/info/", headers=suno_headers(jwt), timeout=15)
    if resp.status_code != 200:
        die(f"Billing check failed: HTTP {resp.status_code}")
    return resp.json().get("total_credits_left", 0)


# ---------------------------------------------------------------------------
# Browser-driven generation
# ---------------------------------------------------------------------------

class SunoBrowser:
    """Manages patchright browser for Suno web UI automation."""

    def __init__(self, headless: bool = True):
        self._pw = None
        self._ctx: BrowserContext | None = None
        self._page: Page | None = None
        self._audio_urls: list[str] = []
        self._generation_responses: list[dict] = []
        self._headless = headless

    def start(self) -> None:
        PROFILE_DIR.mkdir(parents=True, exist_ok=True)
        self._pw = sync_playwright().start()
        self._ctx = self._pw.chromium.launch_persistent_context(
            str(PROFILE_DIR),
            headless=self._headless,
            viewport={"width": 1400, "height": 900},
            timeout=60000,
        )
        self._page = self._ctx.pages[0] if self._ctx.pages else self._ctx.new_page()

        # Inject cookies
        self._inject_cookies()

        # DIAGNOSTIC: dump auth-relevant cookies actually on the context after
        # inject. Distinguishes stale-profile-cookie / domain-mismatch / inject-
        # timing failures when the browser reports "not logged in". (Per suno-ai
        # msg 2508 Step A.)
        try:
            ctx_cookies = self._ctx.cookies("https://suno.com/create")
            for c in ctx_cookies:
                if c.get("name") in ("__session", "__client", "__client_uat"):
                    val = str(c.get("value", ""))[:40]
                    print(f"  cookie {c.get('name'):<20} domain={c.get('domain'):<15} exp={c.get('expires', '?')} val={val}...")
        except Exception as _e:
            print(f"  (cookie diag skipped: {_e})")

        # Network interceptor
        self._page.on("response", self._on_response)

        # Cover native dialog() prompts (rare, but if Suno ever adds one it
        # would block wait_for_selector indefinitely).
        self._page.on("dialog", lambda d: d.dismiss())

        # Navigate
        print("  Navigating to suno.com/create...")
        self._page.goto(SUNO_CREATE_URL, wait_until="domcontentloaded")

        # Pre-dismiss any modal that renders BEFORE React hydrates the form
        # (Privacy Preference Center is the recurring one — sits on top of
        # the whole page, blocks textarea render + all interactions until
        # dismissed). Doing this early avoids the wait_for_selector spinning
        # on a form that literally cannot render until we clear the modal.
        self._page.wait_for_timeout(1500)
        if self._page.locator('[role="dialog"], [aria-modal="true"]').count() > 0:
            self._page.keyboard.press("Escape")
            self._page.wait_for_timeout(500)

        # Wait for React hydration by waiting for the actual form to appear
        # rather than a fixed sleep — warm-profile runs often hydrate in 2s,
        # cold-profile runs can take 12s+; a fixed sleep can't cover both.
        try:
            self._page.wait_for_selector("textarea", timeout=20000)
        except Exception:
            pass  # fall through to the ta_count check below

        ta_count = self._page.locator("textarea").count()
        if ta_count == 0:
            die("Not logged in. Run: uv run tools/suno_api.py --login")
        print(f"  Logged in (textareas: {ta_count})")

    def _inject_cookies(self) -> None:
        cookie_str = os.environ.get("SUNO_COOKIE", "")
        if cookie_str:
            cookies = []
            for pair in cookie_str.split(";"):
                pair = pair.strip()
                if "=" not in pair:
                    continue
                name, value = pair.split("=", 1)
                cookies.append({
                    "name": name.strip(), "value": value.strip(),
                    "domain": ".suno.com", "path": "/",
                    "httpOnly": False, "secure": True, "sameSite": "Lax",
                })
            if cookies:
                self._ctx.add_cookies(cookies)

        clerk_client = os.environ.get("CLERK_CLIENT", "").strip()
        if clerk_client:
            self._ctx.add_cookies([{
                "name": "__client", "value": clerk_client,
                "domain": "auth.suno.com", "path": "/",
                "httpOnly": True, "secure": True, "sameSite": "None",
            }])

    def _on_response(self, response) -> None:
        url = response.url
        ct = response.headers.get("content-type", "")

        # Skip non-JSON, non-audio
        if any(url.endswith(ext) for ext in (".png", ".jpg", ".css", ".js", ".svg", ".ico")):
            return

        # Capture audio URLs
        is_audio = any(ext in url for ext in (".mp3", ".wav", ".m4a", ".ogg")) or "audio" in ct
        if is_audio and response.status == 200 and "sil-" not in url:
            if url not in self._audio_urls:
                self._audio_urls.append(url)

        # ⛔ A REFUSED SUBMIT USED TO BE DROPPED HERE IN SILENCE. The capture below requires
        # status == 200, so a 4xx/5xx from the generate API left the interceptor with nothing
        # and the caller printed "Interceptor timed out — falling back to feed-poll", which
        # reads as "no request was made". Those are OPPOSITE diagnoses: a client-side no-op
        # (the react-hook-form blur trap at _type_human) versus a server refusal. Measured
        # 2026-10-29: two tracks reached "Create clicked", produced no clip, and spent no
        # credits, and nothing in the log could say which half failed.
        if response.status >= 400 and "suno" in url and "application/json" in ct:
            try:
                snippet = response.text()[:300].replace("\n", " ")
            except Exception:
                snippet = "(body unreadable)"
            print("  [net] REFUSED %d %s  %s" % (response.status, url.split("?")[0], snippet))

        # Capture generate API responses (clip IDs and audio URLs)
        if "application/json" in ct and response.status == 200:
            try:
                body = response.text()
                # Capture generation responses with clips
                if '"clips"' in body and '"submitted"' in body:
                    data = json.loads(body)
                    if "clips" in data:
                        self._generation_responses.append(data)
                # Capture audio URLs from JSON
                for m in re.finditer(r'"audio_url"\s*:\s*"(https://[^"]+\.mp3[^"]*)"', body):
                    found = m.group(1)
                    if found not in self._audio_urls and "sil-" not in found:
                        self._audio_urls.append(found)
            except Exception:
                pass

    def _simulate_mouse_to(self, selector: str, index: int = 0) -> None:
        """Move mouse to an element with human-like trajectory."""
        page = self._page
        try:
            el = page.locator(selector).nth(index)
            if el.is_visible():
                box = el.bounding_box()
                if box:
                    # Random offset within the element (don't always hit center)
                    target_x = box["x"] + box["width"] * random.uniform(0.2, 0.8)
                    target_y = box["y"] + box["height"] * random.uniform(0.3, 0.7)
                    # Move with intermediate steps for natural trajectory
                    steps = random.randint(3, 8)
                    page.mouse.move(target_x, target_y, steps=steps)
                    _human_delay((100, 300))
        except Exception:
            pass

    def _type_human(self, page, selector: str, value: str, index: int = 0) -> bool:
        """Type text character-by-character with human-like timing, then blur.

        Blur at the end is critical for react-hook-form (Suno's stack): validation
        fires on blur, not on input events. Without blur, Create-click no-ops
        silently even though the DOM shows the typed text.
        """
        try:
            el = page.locator(selector).nth(index)
            if not el.is_visible():
                return False
            self._simulate_mouse_to(selector, index)
            el.click()
            _human_delay((200, 500))
            # Select all and delete first
            el.press("Control+a")
            _human_delay((100, 200))
            el.press("Backspace")
            _human_delay((200, 400))
            # Type with per-character jitter
            for char in value:
                el.type(char, delay=random.randint(HUMAN_TYPE_CHAR_MS[0], HUMAN_TYPE_CHAR_MS[1]))
            # Blur to release focus so react-hook-form validates the field.
            page.wait_for_timeout(50)
            el.evaluate("el => { el.blur(); el.dispatchEvent(new FocusEvent('focusout', {bubbles: true})); }")
            return True
        except Exception:
            return False

    def _react_fill(self, selector: str, value: str, index: int = 0) -> bool:
        """Fill a React controlled input/textarea — tries human typing first, falls back to JS.

        Supports Playwright's `:visible` pseudo-class: if present, the JS fallback
        strips it from the selector and filters for visible elements in-browser.
        """
        page = self._page
        # Try human-like typing first (more natural for hCaptcha)
        if self._type_human(page, selector, value, index):
            return True
        # JS fallback — strip :visible (not valid CSS) and filter in JS.
        visible_only = ":visible" in selector
        raw_sel = selector.replace(":visible", "")
        escaped_sel = raw_sel.replace("'", "\\'").replace('"', '\\"')
        return page.evaluate(f"""(value) => {{
            let els = Array.from(document.querySelectorAll("{escaped_sel}"));
            if ({str(visible_only).lower()}) {{
                els = els.filter(el => {{
                    const r = el.getBoundingClientRect();
                    if (r.width <= 0 || r.height <= 0) return false;
                    const s = getComputedStyle(el);
                    if (s.display === 'none' || s.visibility === 'hidden') return false;
                    if (el.closest('[hidden], [aria-hidden="true"]')) return false;
                    return true;
                }});
            }}
            if (els.length <= {index}) return false;
            const el = els[{index}];
            const nativeInputValueSetter = Object.getOwnPropertyDescriptor(
                window.HTMLTextAreaElement.prototype, 'value'
            )?.set || Object.getOwnPropertyDescriptor(
                window.HTMLInputElement.prototype, 'value'
            )?.set;
            if (nativeInputValueSetter) {{
                nativeInputValueSetter.call(el, value);
            }} else {{
                el.value = value;
            }}
            el.dispatchEvent(new Event('input', {{ bubbles: true }}));
            el.dispatchEvent(new Event('change', {{ bubbles: true }}));
            // Blur trap: react-hook-form validates on blur. Without these two
            // events the form's internal state stays "empty" even though the
            // DOM shows the value, and Create silently no-ops.
            el.blur();
            el.dispatchEvent(new FocusEvent('blur', {{ bubbles: true }}));
            el.dispatchEvent(new FocusEvent('focusout', {{ bubbles: true }}));
            return true;
        }}""", value)

    # Style-textarea locators, first hit wins.
    #
    # maxlength is FIRST because it is the only stable anchor (2026-07-26):
    # Suno replaced static placeholder labels with rotating example copy
    # ("90s hip hop, piano ballad, soulful" -> "accordions, post punk, ..."),
    # so every placeholder/aria selector below is now dead on the live UI.
    # The char caps are semantic and distinguish all three fields:
    #     1000 = Styles   3000 = Lyrics   500 = simple-mode prompt
    # Placeholder variants kept as fallback in case Suno reverts.
    STYLE_SELECTORS = (
        'textarea[maxlength="1000"]',
        'textarea[placeholder*="Style" i]:visible',
        'textarea[placeholder*="style of music" i]:visible',
        'textarea[aria-label*="Style" i]:visible',
        'textarea[data-testid*="style" i]:visible',
    )

    def _dismiss_blocking_overlays(self) -> tuple[bool, str]:
        """Dismiss any REAL modal that gates the form. Returns (dismissed, diag_text).

        The .css-re0txm Emotion hash is used across regular UI panels (including
        the Lyrics content section itself), so a naive class-match false-flags
        the Lyrics panel as an overlay. Only real modals carry role="dialog"
        or aria-modal="true" — this scope filters to those.

        Ladder per suno-ai msg 2511: Escape -> named dismiss buttons.
        Terms-acceptance overlays need real user consent (surfaced as diag_text
        so the caller can escalate to a headed --login flow).
        """
        page = self._page
        modal_sel = '[role="dialog"], [aria-modal="true"]'
        try:
            if page.locator(modal_sel).count() == 0:
                return True, ""
            modal = page.locator(modal_sel).first
            txt = (modal.text_content(timeout=2000) or "").strip()
        except Exception:
            return True, ""
        low = txt.lower()
        print(f"  Modal detected ({len(txt)} chars): {txt[:200]}")

        TERMS_MARKERS = ("timbaland", "creator terms", "artist collab",
                         "terms of service", "i agree", "accept the terms")
        if any(m in low for m in TERMS_MARKERS):
            print("  Modal looks like a terms-acceptance flow — NOT auto-clicking.")
            return False, txt

        try:
            page.keyboard.press("Escape")
            page.wait_for_selector(modal_sel, state="hidden", timeout=2000)
            print("  Modal dismissed via Escape")
            return True, ""
        except Exception:
            pass

        for label in ("Got it", "Continue", "Dismiss", "Close", "Not now", "Later", "Skip"):
            try:
                btn = page.locator(f'{modal_sel} button:has-text("{label}")').first
                if btn.count() > 0:
                    btn.click(force=True, timeout=2000)
                    page.wait_for_selector(modal_sel, state="hidden", timeout=2000)
                    print(f"  Modal dismissed via '{label}' button")
                    return True, ""
            except Exception:
                continue

        try:
            x_btn = page.locator(
                f'{modal_sel} [aria-label*="close" i], {modal_sel} [aria-label*="dismiss" i]'
            ).first
            if x_btn.count() > 0:
                x_btn.click(force=True, timeout=2000)
                page.wait_for_selector(modal_sel, state="hidden", timeout=2000)
                print("  Modal dismissed via X-icon")
                return True, ""
        except Exception:
            pass

        print("  Modal dismissal ladder exhausted — no known dismiss path")
        return False, txt

    def _ensure_instrumental_mode(self) -> bool:
        """Suno v5.5 exposes Write | Prompt | Instrumental as a segmented button
        group. Mode is profile-sticky in the persistent Chromium profile:
        once set via a headed --login session, subsequent headless runs
        inherit it. State is inferred from a confirmation banner ("This song
        will be instrumental...") that replaces the lyrics textarea.

        HAPPY PATH (profile is Instrumental-sticky): banner probe returns
        true immediately, we skip the click. This is what suno-ai msg 2515
        recommends — avoids the isTrusted trap where React's onClick guards
        on real hardware events and no-ops on Playwright's synthetic clicks.

        FALLBACK: try a keyboard-nav toggle (Tab-focus + Enter fires trusted
        events, unlike force-click). If that also whiffs, raise so the caller
        knows to prompt for a fresh headed --login.
        """
        page = self._page
        banner_probe = "() => document.body.innerText.toLowerCase().includes('will be instrumental')"
        if page.evaluate(banner_probe):
            print("  Instrumental mode: already active (profile-sticky)")
            return True

        # SUNO v6 (measured 2026-10-30): Instrumental is NO LONGER A TOGGLE. There is no
        # button or aria-label containing "instrument" anywhere on /create, and the old
        # confirmation banner never appears — the Lyrics field's own placeholder now reads
        # "Start writing lyrics, or leave this empty for instrumental", so an EMPTY Lyrics box
        # IS the mode. This tool never fills Lyrics, so the happy path is already satisfied;
        # what changed is only how we VERIFY it. Probed headless against the live page: 0
        # matches for the exact-text button, banner False, that hint present.
        # v6's Lyrics box carries NO placeholder — the hint "Start writing lyrics, or leave
        # this empty for instrumental" is page TEXT, not a placeholder, which is why keying on
        # placeholder matched nothing and this probe returned null. Measured in situ:
        #   textarea[0] placeholder='' visible   <- Lyrics
        #   textarea[1] placeholder='female vocals only, …'   <- Styles
        # Styles is filled AFTER this check, so in a clean run every visible box is empty here.
        # 2026-11-19 Suno reworded it to "Leave this empty for an instrumental", and the exact
        # phrase matched nothing, so every submit refused before Create. Match the shape, not the copy.
        v6_probe = """() => {
          if (!/leave\\s+(this|it)\\s+empty\\s+for\\s+(an\\s+)?instrumental/i
                .test(document.body.innerText)) return null;
          const filled = [];
          for (const ta of document.querySelectorAll('textarea')) {
            if (ta.offsetParent === null) continue;
            if ((ta.value || '').trim() !== '') filled.push(ta.placeholder || '(no placeholder)');
          }
          return filled;
        }"""
        verdict = page.evaluate(v6_probe)
        if verdict == []:
            print("  Instrumental mode: v6 implicit (no lyrics entered)")
            return True
        if verdict is not None:
            # The affordance is present but something holds text. Name it rather than guessing
            # which box to clear — a wrong clear would silently drop the style we rely on.
            print("  Instrumental mode: v6 hint present but these boxes hold text: %s" % verdict)

        # Profile drifted — try the trusted-input path before giving up.
        print("  Instrumental mode: NOT active. Attempting keyboard-nav toggle...")
        inst_btn = page.locator("button").filter(has_text=re.compile(r"^\s*Instrumental\s*$"))
        try:
            inst_btn.first.wait_for(timeout=3000)
            inst_btn.first.focus()
            page.keyboard.press("Enter")
            page.wait_for_function(banner_probe, timeout=3000)
            print("  Instrumental mode: keyboard-nav Enter toggled + verified")
            _human_delay(HUMAN_FIELD_GAP_MS)
            return True
        except Exception:
            pass

        # DIAGNOSTIC IN SITU: the standalone probe that found the v6 hint inspected a BARE
        # /create, while this runs after modal dismissal + advanced mode — a replica of the
        # page state, not the state. Dump what we actually see so one failed run is enough.
        try:
            print("  [diag] textareas on the page:")
            for i, ta in enumerate(page.locator("textarea").all()):
                ph = ta.get_attribute("placeholder") or ""
                val = ta.input_value() or ""
                print("    [%d] placeholder=%r len(value)=%d visible=%s"
                      % (i, ph[:70], len(val), ta.is_visible()))
            txt = page.evaluate("() => document.body.innerText")
            low = txt.lower()
            for needle in ("leave this empty for an instrumental", "leave this empty for instrumental", "instrument",
                           "lyrics", "will be instrumental"):
                print("    innerText contains %-36r %s" % (needle, needle in low))
            hits = [l.strip()[:90] for l in txt.split("\n")
                    if "instrument" in l.lower() or "lyric" in l.lower()]
            print("    lines mentioning instrument/lyric: %s" % (hits[:6] or "NONE"))
            print("    innerText length: %d" % len(txt))
        except Exception as _d:
            print("  [diag] dump failed: %s" % _d)

        raise RuntimeError(
            "Instrumental mode could not be established. Neither the v6 implicit path "
            "(an empty Lyrics field, hinted by 'leave this empty for instrumental') nor the "
            "legacy Instrumental toggle was found. If Suno changed /create again, re-probe the "
            "page before trusting either. Legacy fallback: `uv run tools/suno_api.py --login`, "
            "set Instrumental in the browser, close the window normally."
        )

    def _locate_style_textarea(self):
        """Return the Style textarea locator via attribute selectors, or None.

        Falls back to exclusion heuristic only if no attribute selector hits —
        the newer v5.5 UI adds a Song Description textarea that neither contains
        "lyrics" nor "instrumental" in its placeholder, and the exclusion path
        would grab THAT as style.
        """
        page = self._page
        for sel in self.STYLE_SELECTORS:
            loc = page.locator(sel).first
            try:
                if loc.count() and loc.is_visible():
                    return loc, sel
            except Exception:
                continue
        return None, None

    def _fill_form(self, title: str, style: str, instrumental: bool = True) -> None:
        """Fill the create form with human-like timing and interaction.

        Order matters: Instrumental toggle FIRST (mode flip re-renders the Lyrics
        section), then Style, then Title. Each fill verifies its input_value
        after settle — a silent fill failure now fails loud pre-Create instead
        of burning credits on a bad gen.
        """
        page = self._page

        # Simulate "looking at the page" before interacting
        _human_delay(HUMAN_THINK_MS)

        # Dismiss any modal/tooltip overlay BEFORE touching the form — Suno
        # ships onboarding + terms-acceptance overlays whose transparent divs
        # intercept every downstream click. If the dismiss ladder can't clear
        # it (terms-acceptance always needs real user consent), raise so the
        # caller can escalate to a headed --login flow instead of burning
        # credits on a broken run.
        ok, overlay_txt = self._dismiss_blocking_overlays()
        if not ok:
            raise RuntimeError(
                "_fill_form: undismissable overlay blocks the form. Run "
                "`uv run tools/suno_api.py --login` in headed mode to accept "
                f"the terms/tour manually. Overlay text: {overlay_txt[:200]!r}"
            )

        # Enable Advanced mode
        adv_btn = page.locator("button").filter(has_text=re.compile(r"^Advanced$"))
        try:
            adv_btn.first.wait_for(timeout=3000)
            self._simulate_mouse_to("button:has-text('Advanced')")
            _human_delay(HUMAN_PRE_CLICK_MS)
            adv_btn.first.click()
            _human_delay(HUMAN_FIELD_GAP_MS)
        except Exception:
            pass  # Already in advanced mode

        _human_delay(HUMAN_FIELD_GAP_MS)

        # 1) Instrumental mode FIRST — flipping re-renders the Lyrics section.
        if instrumental:
            self._ensure_instrumental_mode()

        # 2) Style — attribute-based locate, exclusion heuristic as last resort.
        style_loc, style_sel = self._locate_style_textarea()
        style_filled = False
        if style_loc is not None:
            # Real click + keystrokes, NOT the React-setter path (2026-07-26).
            # _react_fill's JS fallback writes .value and dispatches input/change,
            # which Suno's controlled component ignores — it reported success while
            # the app saw an empty field, so Create stayed disabled and no POST ever
            # fired. Genuine key events commit properly. Verified: typing 22 chars
            # into the maxlength=1000 textarea flipped Create from disabled to enabled.
            try:
                style_loc.click(timeout=8000)
                page.wait_for_timeout(150)
                style_loc.press("Control+a")
                style_loc.press("Delete")
                style_loc.type(style, delay=random.randint(8, 18))
                page.wait_for_timeout(300)
                style_filled = True
            except Exception as e:
                print(f"  Warning: style click+type failed ({e}); trying setter path")
                style_filled = self._react_fill(style_sel, style, index=0)
        else:
            # Fallback: exclusion heuristic (kept as safety net, but now runs
            # only when no attribute selector matches, which itself is a signal
            # something changed in the UI).
            visible_tas = page.locator("textarea:visible")
            v_count = visible_tas.count()
            for i in range(v_count):
                ph = (visible_tas.nth(i).get_attribute("placeholder") or "").lower()
                if "lyrics" in ph or "instrumental" in ph or "description" in ph:
                    continue
                if self._react_fill("textarea:visible", style, index=i):
                    style_filled = True
                    break
        style_ok = False
        if style_filled:
            print(f"  Style: {style[:60]}...")
            page.wait_for_timeout(250)
            # Read the DOM value directly. input_value() proved unreliable here —
            # it returned 0 chars on a field the app had genuinely accepted, which
            # made the old warning fire on healthy runs and hid the real failure.
            actual = ""
            try:
                actual = str(page.evaluate(
                    """() => { const t = document.querySelector('textarea[maxlength="1000"]');
                               return t ? (t.value || '') : ''; }"""
                ) or "")
            except Exception:
                pass
            style_ok = bool(actual.strip())
            if not style_ok:
                print(f"  Warning: style field reads empty after fill (wanted {len(style)} chars)")
        else:
            print("  Warning: could not fill style textarea")

        # Create's disabled state is the app's own verdict on whether the form is
        # valid — a far better signal than any field read. If it never enables, the
        # POST cannot fire, so surface that here rather than after a 180s timeout.
        try:
            create_state = page.evaluate(
                """() => { const b = [...document.querySelectorAll('button')]
                              .find(x => /create/i.test(x.textContent || ''));
                           return b ? !b.disabled : null; }"""
            )
            if create_state is False:
                print("  Warning: Create still DISABLED after fills — form validation rejected input")
            elif create_state is True:
                print("  Create button enabled — form accepted")
        except Exception:
            pass

        _human_delay(HUMAN_FIELD_GAP_MS)

        # 3) Title — try human typing first, fall back to JS.
        title_sels = ("input[placeholder*='itle']", "input[placeholder*='ong']",
                      "input[placeholder*='ame']")
        title_filled = False
        title_loc = None
        for sel in title_sels:
            if self._type_human(page, sel, title, index=0):
                print(f"  Title: {title}")
                title_filled = True
                title_loc = page.locator(sel).first
                break
        if not title_filled:
            # Fallback: JS injection (now with blur events per _react_fill).
            for sel in title_sels:
                result = page.evaluate(f"""(value) => {{
                    const el = document.querySelector("{sel}");
                    if (!el) return false;
                    const setter = Object.getOwnPropertyDescriptor(
                        window.HTMLInputElement.prototype, 'value'
                    )?.set;
                    if (setter) setter.call(el, value);
                    else el.value = value;
                    el.dispatchEvent(new Event('input', {{ bubbles: true }}));
                    el.dispatchEvent(new Event('change', {{ bubbles: true }}));
                    el.blur();
                    el.dispatchEvent(new FocusEvent('blur', {{ bubbles: true }}));
                    el.dispatchEvent(new FocusEvent('focusout', {{ bubbles: true }}));
                    return true;
                }}""", title)
                if result:
                    print(f"  Title: {title}")
                    title_filled = True
                    title_loc = page.locator(sel).first
                    break
        title_ok = False
        if not title_filled:
            print("  Warning: title input not found")
        elif title_loc is not None:
            page.wait_for_timeout(150)
            try:
                actual = title_loc.input_value() or ""
                title_ok = bool(actual.strip())
                if actual.strip() != title.strip():
                    print(f"  Warning: title verify mismatch (got {actual!r}, want {title!r})")
            except Exception:
                pass

        # Fail-hard when BOTH fields verify empty — guaranteed catastrophic gen.
        # Single-field misses stay warn-continue (Suno DOM race can lie without
        # the fill actually failing); both-empty means Suno will run on defaults.
        if not title_ok and not style_ok:
            raise RuntimeError(
                "_fill_form: both title AND style verify empty after fill — "
                "aborting pre-Create to avoid burning credits on a defaults-only gen"
            )

        _human_delay(HUMAN_FIELD_GAP_MS)

    def _click_create(self) -> None:
        """Click the Create button with human-like pre-click behavior."""
        page = self._page
        # Human-like pause before clicking (reviewing form)
        _human_delay(HUMAN_PRE_CLICK_MS)
        # Wait for the Create button to become enabled (form validation)
        for wait in range(20):
            create_btn = page.locator("button").filter(has_text=re.compile(r"Create"))
            visible = []
            for i in range(create_btn.count()):
                btn = create_btn.nth(i)
                if btn.is_visible() and btn.is_enabled():
                    visible.append(btn)
            if visible:
                visible[-1].scroll_into_view_if_needed()
                # Move mouse to button naturally
                try:
                    box = visible[-1].bounding_box()
                    if box:
                        x = box["x"] + box["width"] * random.uniform(0.3, 0.7)
                        y = box["y"] + box["height"] * random.uniform(0.3, 0.7)
                        page.mouse.move(x, y, steps=random.randint(4, 10))
                except Exception:
                    pass
                _human_delay((300, 800))
                visible[-1].click()
                _human_delay(HUMAN_POST_CLICK_MS)
                return
            page.wait_for_timeout(1000)
        # Last resort: click even if disabled
        create_btn = page.locator("button").filter(has_text=re.compile(r"Create"))
        for i in range(create_btn.count()):
            if create_btn.nth(i).is_visible():
                create_btn.nth(i).click(force=True)
                return
        die("No Create button found")

    def _turnstile_state(self) -> str:
        """'absent' | 'held' | 'solved' for the Cloudflare gate Suno puts in front of Create.

        Measured 2026-11-20 on /create: none of these exist before Create; after it the page
        holds input[name=cf-turnstile-response], #generation-turnstile-container and a
        challenges.cloudflare.com frame. An EMPTY response input means the gate is still up
        and the generate request was never sent (credits unchanged, no clip to poll for).
        """
        try:
            val = self._page.evaluate(
                "() => { const i = document.querySelector('input[name=\"cf-turnstile-response\"]');"
                " return i === null ? null : (i.value || ''); }")
        except Exception:
            return "absent"
        if val is None:
            return "absent"
        return "solved" if val.strip() else "held"

    def generate_track(self, track_id: str, title: str, style: str,
                       prompt: str, instrumental: bool = True) -> dict | None:
        """Generate one track via web UI. Returns clip info or None on failure."""
        page = self._page

        # Snapshot pre-generation state: track all known clip IDs to detect new ones
        known_clip_ids = set()
        for resp in self._generation_responses:
            for c in resp.get("clips", []):
                known_clip_ids.add(c.get("id", ""))

        # Also snapshot feed-page-0 IDs as a stable diff-set for the feed-poll
        # fallback below — the network interceptor can be blind when Suno
        # rotates audio-URL patterns, but /api/feed/?page=0 is stable.
        feed_snapshot_ids: set[str] = set()
        feed_jwt = get_fresh_jwt()
        if feed_jwt:
            for c in _fetch_feed_page0(feed_jwt):
                cid = c.get("id", "")
                if cid:
                    feed_snapshot_ids.add(cid)
        # Wall-clock timestamp for the created_at guard: rules out ghost clips
        # from prior failed attempts that land late with the same title.
        gen_t0 = time.time()

        # Navigate if needed (stay on create page for session persistence)
        if "/create" not in page.url:
            page.goto(SUNO_CREATE_URL, wait_until="domcontentloaded")
            page.wait_for_timeout(4000)

        # Fill form and submit
        self._fill_form(title, style, instrumental)
        self._click_create()
        print(f"  Create clicked, waiting for generation...")

        # Wait for generation API response — extract only NEW clip IDs
        # Headed mode gets a long window so a human can solve a visual captcha
        clip_ids: list[str] = []
        detect_sec = 30 if self._headless else 180
        if not self._headless:
            print("  Headed mode: solve any captcha in the browser window (waiting up to 180s)...")
        deadline = time.monotonic() + detect_sec
        while time.monotonic() < deadline:
            page.wait_for_timeout(2000)
            # Check all responses for NEW clip IDs we haven't seen before
            for resp in self._generation_responses:
                for c in resp.get("clips", []):
                    cid = c.get("id", "")
                    if cid and cid not in known_clip_ids and cid not in clip_ids:
                        clip_ids.append(cid)
            if clip_ids:
                # Suno creates 2 clips per generation — take the first 2 new ones
                clip_ids = clip_ids[:2]
                print(f"  New clips (interceptor): {clip_ids}")
                break

        if not clip_ids and self._turnstile_state() == "held":
            # The gate never let the submit out, so there is nothing for the feed-poll to find:
            # say so now instead of polling 180 s and blaming the interceptor.
            shot = PROJECT_ROOT / "tmp" / f"suno_turnstile_{track_id}.png"
            try:
                page.screenshot(path=str(shot))
            except Exception:
                pass
            print("  TURNSTILE HELD: Cloudflare 'Verify you are human' is up and unsolved; "
                  "no generate request was sent, no credits spent. A human must tick it once in a "
                  f"HEADED generation run (`uv run tools/suno_api.py --headed --track-id {track_id}` "
                  "waits 180 s for the tick; --login stops before Create and never shows it). "
                  f"Screenshot: {shot}")
            return None

        if not clip_ids:
            # Interceptor blind — try feed-poll fallback before giving up.
            # Suno's stable REST feed surfaces clips even when the audio-URL
            # heuristic misses them (URL patterns drift with UI changes).
            print("  Interceptor timed out — falling back to feed-poll (up to 180s)...")
            fb_jwt = get_fresh_jwt() or feed_jwt
            if fb_jwt is None:
                print("  WARNING: no JWT for feed-poll fallback; treating as failure.")
                return None
            fb_deadline = time.monotonic() + 180
            fb_clip: dict | None = None
            title_lc = (title or "").strip().lower()
            while time.monotonic() < fb_deadline:
                time.sleep(5)
                for c in _fetch_feed_page0(fb_jwt):
                    cid = c.get("id", "")
                    if not cid or cid in feed_snapshot_ids:
                        continue  # existed before Create click
                    if c.get("status") != "complete":
                        continue  # placeholder audio_url during streaming
                    got_title = (c.get("title") or "").strip().lower()
                    if not title_lc:
                        continue
                    if not (title_lc in got_title or got_title in title_lc):
                        continue
                    # created_at guard: rule out ghost clips from prior failed
                    # attempts that Suno completes late with the same title.
                    ca = c.get("created_at", "")
                    if ca:
                        try:
                            from datetime import datetime as _dt
                            ts = _dt.fromisoformat(ca.replace("Z", "+00:00")).timestamp()
                            if ts < gen_t0 - 5:  # 5s clock skew allowance
                                continue
                        except ValueError:
                            pass  # unparseable timestamp — fall through on title-only
                    fb_clip = c
                    break
                if fb_clip:
                    break
            if fb_clip is None:
                print("  WARNING: feed-poll fallback found no matching clip.")
                page.reload(wait_until="domcontentloaded")
                page.wait_for_timeout(5000)
                return None
            print(f"  Feed-poll matched clip: {fb_clip.get('id', '?')[:12]} ({fb_clip.get('title')!r})")
            return {
                "audio_url": fb_clip["audio_url"],
                "media_urls": fb_clip.get("media_urls") or [],
                "title": fb_clip.get("title", title),
                "duration": float(fb_clip.get("duration") or 0),
                "id": fb_clip.get("id", ""),
            }

        # Poll for completion via REST API using ONLY our clip IDs
        jwt = get_fresh_jwt()
        headers = suno_headers(jwt)
        poll_deadline = time.monotonic() + MAX_POLL_SEC
        attempt = 0

        while time.monotonic() < poll_deadline:
            attempt += 1
            interval = _jittered_poll_interval()
            time.sleep(interval)
            elapsed = int(time.monotonic() - (poll_deadline - MAX_POLL_SEC))

            # Refresh JWT if needed
            fresh = get_fresh_jwt()
            if fresh:
                headers = suno_headers(fresh)

            try:
                poll_resp = requests.get(
                    f"{SUNO_API}/api/feed/",
                    headers=headers,
                    params={"ids": ",".join(clip_ids)},
                    timeout=15,
                )
                if poll_resp.status_code == 200:
                    feed = poll_resp.json()
                    if not isinstance(feed, list):
                        feed = feed.get("clips", feed.get("data", []))
                    # Suno returns 2 clips per generation and they can differ
                    # wildly in length (measured 2026-07-26: 37s vs 146s from
                    # one prompt). Returning the first to COMPLETE is biased
                    # toward the SHORT one — shorter audio finishes rendering
                    # sooner — so the pipeline was systematically picking the
                    # worst take. A 24s "boss theme" was the symptom.
                    # Collect all finished clips, then choose by duration.
                    done: list[dict] = []
                    failed = 0
                    for clip in feed:
                        cid = clip.get("id", "")
                        if cid not in clip_ids:
                            continue  # Skip clips not from this generation
                        if clip.get("status") == "complete" and clip.get("audio_url"):
                            done.append(clip)
                        elif clip.get("status") in ("error", "failed"):
                            failed += 1
                            print(f"  Clip {cid[:12]} failed: {clip.get('error_message', '?')}")

                    if failed and failed >= len(clip_ids):
                        return None  # every sibling errored

                    # Wait for the whole set while time remains, so the choice is
                    # real rather than whoever happened to finish first.
                    all_settled = (len(done) + failed) >= len(clip_ids)
                    time_left = poll_deadline - time.monotonic()
                    if done and (all_settled or time_left <= 45):
                        best = max(done, key=lambda c: float(c.get("duration") or 0))
                        if len(done) > 1:
                            spread = ", ".join(
                                f"{c.get('id','')[:8]}={float(c.get('duration') or 0):.0f}s"
                                for c in done)
                            print(f"  {len(done)} clips ready ({spread}) -> taking longest")
                        print(f"  Complete! ({elapsed}s) clip={best.get('id','')[:12]} "
                              f"dur={float(best.get('duration') or 0):.0f}s")
                        return {
                            "audio_url": best["audio_url"],
                            "media_urls": best.get("media_urls") or [],
                            "title": best.get("title", title),
                            "duration": float(best.get("duration") or 0),
                            "id": best.get("id", ""),
                        }
            except Exception as e:
                print(f"  Poll error: {e}")

            print(f"  Polling ({elapsed}s)...")

        print(f"  TIMEOUT after {MAX_POLL_SEC}s")
        page.screenshot(path=str(PROJECT_ROOT / "tmp" / f"timeout_{track_id}.png"))
        return None

    def login_flow(self) -> None:
        """Interactive login — user logs in, we save cookies."""
        page = self._page
        page.goto(SUNO_CREATE_URL, wait_until="domcontentloaded")
        print("Complete login in the browser window...")
        for _ in range(120):  # 10 minutes
            page.wait_for_timeout(5000)
            if page.locator("textarea").count() > 0:
                print("Login successful!")
                # Save cookies back to setenv.sh
                cookies = self._ctx.cookies("https://suno.com")
                relevant = {c["name"]: c["value"] for c in cookies if c["name"].startswith("__")}
                if relevant:
                    cookie_str = "; ".join(f"{k}={v}" for k, v in relevant.items())
                    setenv = PROJECT_ROOT / "setenv.sh"
                    if setenv.exists():
                        content = setenv.read_text()
                        if "SUNO_COOKIE=" in content:
                            content = re.sub(
                                r'^export SUNO_COOKIE=.*$',
                                f'export SUNO_COOKIE="{cookie_str}"',
                                content, flags=re.MULTILINE,
                            )
                        else:
                            content += f'\nexport SUNO_COOKIE="{cookie_str}"\n'
                        setenv.write_text(content)
                    print(f"Saved {len(relevant)} cookies.")
                return
        die("Login timed out after 10 minutes.")

    def close(self) -> None:
        try:
            if self._ctx:
                self._ctx.close()
        except Exception:
            pass
        try:
            if self._pw:
                self._pw.stop()
        except Exception:
            pass


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def resolve_media_url(clip: dict) -> tuple:
    """Pick a fetchable audio URL for a clip, newest delivery path first.

    Suno moved audio to CloudFront and left `audio_url` as a literal sentinel --
    https://studio-api.prod.suno.com/api/forbidden -- so the old field is dead for
    every clip, old and new. media_urls carries the live entries; the mp3 one 403s
    and m4a-opus serves 200. Returns (url, suffix).
    """
    prefer = ("m4a-opus", "m4a", "opus", "wav")
    media = clip.get("media_urls") or []
    for want in prefer:
        for m in media:
            if m.get("content_type") == want and m.get("url"):
                url = m["url"]
                return url, os.path.splitext(url.split("?")[0])[1] or ".m4a"
    for m in media:
        if m.get("url"):
            url = m["url"]
            return url, os.path.splitext(url.split("?")[0])[1] or ".m4a"
    legacy = clip.get("audio_url") or ""
    if legacy and "forbidden" not in legacy:
        return legacy, ".mp3"
    cid = clip.get("id") or ""
    if cid:
        try:
            jwt = get_fresh_jwt()
            r = requests.get(f"{SUNO_API}/api/clip/{cid}", headers=suno_headers(jwt), timeout=20)
            if r.status_code == 200:
                fresh = r.json()
                if fresh.get("media_urls"):
                    return resolve_media_url({"media_urls": fresh["media_urls"]})
        except Exception as exc:
            print(f"  clip re-fetch failed: {exc}")
    return "", ""


def align_import_loops(track_keys: list) -> None:
    """Make each new track's .import loop flag agree with its manifest entry.

    Godot writes loop=false into a freshly created .import, while every generated
    manifest entry declares loop=True. That mismatch hit 9 of 9 tracks generated on
    2026-08-26/27 and was aligned by hand each time. The runtime only survives it
    because _try_play_from_manifest overrides the .import value -- any code path that
    loads the OGG directly gets a boss theme that stops mid-fight.
    """
    if not track_keys:
        return
    # An editor-class `godot --import` inside a NETWORK pipeline couples two things the fleet
    # schedules separately: generation needs no engine, the import needs a box slot. Deferring
    # keeps a 10-minute guard run on another lane from contending with this.
    if os.environ.get("SUNO_SKIP_IMPORT") == "1":
        print("  SUNO_SKIP_IMPORT=1 — DEFERRED. The OGGs are downloaded and the manifest is")
        print("  written, but the .import sidecars are NOT aligned yet. In a box slot run:")
        print("    XDG_DATA_HOME=$PWD/tmp/xdg uv run tools/suno_api.py --align-import %s"
              % " ".join(track_keys))
        return
    print("  Importing so Godot writes the .import sidecars...")
    # ⛔ SANDBOXED user://. `--import` is EDITOR-CLASS -- it carries the same E flag as
    # --editor, and --headless means no window, not "not the editor". Unsandboxed it rotates
    # struktured's live godot.log crash trace and can write .recovery_mode_lock into his
    # profile. The sidecars this wants land in res:// either way, so the redirect costs
    # nothing. Caught by tools/check_user_data_sandboxed.py once its corpus included python.
    sandbox = PROJECT_ROOT / "tmp" / "xdg"
    sandbox.mkdir(parents=True, exist_ok=True)
    subprocess.run(
        ["godot", "--headless", "--audio-driver", "Dummy", "--import", "--quit"],
        cwd=str(PROJECT_ROOT), capture_output=True, timeout=900,
        env={**os.environ, "XDG_DATA_HOME": str(sandbox)},
    )
    manifest = json.loads((PROJECT_ROOT / "data" / "music_manifest.json").read_text())["tracks"]
    fixed, unresolved = [], []
    for key in track_keys:
        entry = manifest.get(key) or {}
        if not entry.get("loop") or not entry.get("file"):
            continue
        imp = PROJECT_ROOT / (entry["file"] + ".import")
        if not imp.exists():
            unresolved.append(key)
            continue
        text = imp.read_text()
        if "loop=false" in text:
            imp.write_text(text.replace("loop=false", "loop=true", 1))
            fixed.append(key)
    if fixed:
        print(f"  Aligned .import loop=true: {', '.join(fixed)}")
    if unresolved:
        print(f"  WARNING: no .import found for {', '.join(unresolved)} -- run --import and re-check")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Generate Cowardly Irregular music via Suno (fully automated)",
    )

    # Generation args
    gen = parser.add_argument_group("generation")
    gen.add_argument("--align-import", metavar="KEY", nargs="+", default=None,
                     help="Run ONLY the Godot import + loop alignment for these keys "
                          "(the deferred half of SUNO_SKIP_IMPORT=1). Needs a box slot.")
    gen.add_argument("--track-id", metavar="ID", nargs="+", default=None,
                     help="Track ID(s) — multiple ride one browser session (one captcha solve)")
    gen.add_argument("--title", default="")
    gen.add_argument("--style", default="")
    gen.add_argument("--prompt", default="")
    gen.add_argument("--instrumental", action="store_true", default=True)
    gen.add_argument("--no-instrumental", dest="instrumental", action="store_false")
    gen.add_argument("--world", metavar="N", help="World 1-6 or 'all'")
    gen.add_argument("--batch", action="store_true")
    gen.add_argument("--shared", action="store_true")
    gen.add_argument("--output-dir", type=Path, default=DEFAULT_OUTPUT_DIR)
    gen.add_argument("--preview", action="store_true")
    gen.add_argument("--skip-existing", action="store_true",
                     help="Skip tracks already in manifest (always skips pinned)")
    gen.add_argument("--regenerate", action="store_true",
                     help="Regenerate existing unpinned tracks (opposite of --skip-existing)")
    gen.add_argument("--weirdness", type=int, default=0, metavar="N",
                     help="Prompt variation level 0-5 (0=exact reroll, 5=significant mutation)")

    # Pin management
    pin = parser.add_argument_group("pin management")
    pin.add_argument("--pin", nargs="+", metavar="ID",
                     help="Pin tracks (protect from regeneration)")
    pin.add_argument("--unpin", nargs="+", metavar="ID",
                     help="Unpin tracks (allow regeneration)")
    pin.add_argument("--pin-all", action="store_true",
                     help="Pin all existing tracks")

    # Info / editing
    info = parser.add_argument_group("info & editing")
    info.add_argument("--list", action="store_true", dest="list_tracks",
                      help="List all tracks with pin/generation status")
    info.add_argument("--edit-prompts", action="store_true",
                      help="Open music_prompts.json in $EDITOR")

    # Browser
    browser_grp = parser.add_argument_group("browser")
    browser_grp.add_argument("--login", action="store_true",
                             help="Interactive login flow (headed)")
    browser_grp.add_argument("--headed", action="store_true",
                             help="Run browser with visible window (default: headless)")

    args = parser.parse_args()

    # --- Non-generation commands (no browser needed) ---

    if args.pin:
        pin_tracks(args.pin)
        return

    if args.unpin:
        unpin_tracks(args.unpin)
        return

    if args.pin_all:
        manifest = load_manifest()
        all_ids = list(manifest.get("tracks", {}).keys())
        if all_ids:
            pin_tracks(all_ids)
        else:
            print("No tracks to pin.")
        return

    if args.list_tracks:
        list_tracks()
        return

    if args.edit_prompts:
        edit_prompts()
        return

    if args.align_import:
        align_import_loops(list(args.align_import))
        return
    if not args.login and not args.batch and not args.shared and not args.track_id:
        die("--track-id required (or use --batch/--shared/--login/--list/--pin/--edit-prompts)")

    # Check credits
    if not args.login:
        jwt = get_fresh_jwt()
        credits_left = check_credits(jwt)
        print(f"Credits: {credits_left}")

    # Build queue
    if args.batch or args.shared:
        queue = build_batch_queue(args.world if args.batch else None, args.shared)

        # Filter: always skip pinned tracks
        manifest = load_manifest()
        existing = manifest.get("tracks", {})
        before = len(queue)
        pinned_skipped = 0
        filtered = []
        for t in queue:
            tid = t["track_id"]
            entry = existing.get(tid, {})
            if entry.get("pinned"):
                pinned_skipped += 1
                continue
            if args.skip_existing and tid in existing:
                continue
            if not args.regenerate and tid in existing:
                continue
            filtered.append(t)
        queue = filtered
        if pinned_skipped:
            print(f"Skipping {pinned_skipped} pinned track(s).")
        skipped = before - len(queue) - pinned_skipped
        if skipped > 0:
            print(f"Skipping {skipped} existing track(s).")
    elif args.login:
        queue = []
    else:
        world = int(args.world) if args.world else None
        queue = []
        for track_id in args.track_id:
            title, style, prompt = args.title, args.style, args.prompt
            if world:
                template = load_world_template(world, track_id)
                title = title or template.get("title", "")
                style = style or template.get("style", "")
                prompt = prompt or template.get("prompt", "")
            else:
                shared = load_prompts().get("shared_tracks", {})
                if track_id in shared:
                    entry = shared[track_id]
                    title = title or entry.get("title_template", "")
                    style = style or entry.get("style", "")
                    prompt = prompt or entry.get("prompt", "")
            if is_pinned(track_id):
                die(f"Track '{track_id}' is pinned. Use --unpin first.")
            queue.append({"track_id": track_id, "title": title, "style": style, "prompt": prompt})

    if not args.login and not queue:
        print("Nothing to generate.")
        return

    if queue:
        print(f"\nQueue: {len(queue)} track(s)")
        for i, t in enumerate(queue, 1):
            w_tag = f" [W{args.weirdness}]" if args.weirdness > 0 else ""
            print(f"  {i:2d}. {t['track_id']:30s} {t['title']}{w_tag}")
        credits_needed = len(queue) * 10
        print(f"Credits needed: ~{credits_needed}")

    # Launch browser — headless by default, headed for --login or --headed
    headless = not (args.login or args.headed)
    print(f"\nStarting browser ({'headless' if headless else 'headed'})...")
    browser = SunoBrowser(headless=headless)
    browser.start()

    if args.login:
        browser.login_flow()
        browser.close()
        return

    succeeded, failed = 0, []
    generated_keys: list = []
    try:
        for i, track in enumerate(queue, 1):
            # Inter-track delay (skip for first track)
            if i > 1:
                delay_s = random.randint(INTER_TRACK_MS[0], INTER_TRACK_MS[1]) / 1000
                print(f"\n  Waiting {delay_s:.0f}s before next track...")
                time.sleep(delay_s)

            print(f"\n{'=' * 60}")
            print(f"[{i}/{len(queue)}] {track['track_id']} — {track['title']}")
            print(f"{'=' * 60}")

            # Apply weirdness to prompts
            gen_title, gen_style, gen_prompt = apply_weirdness(
                track["title"], track["style"], track["prompt"],
                args.weirdness, take=i - 1,
            )
            if args.weirdness > 0:
                print(f"  Weirdness {args.weirdness}: title='{gen_title}', style='{gen_style[:60]}...'")

            result = browser.generate_track(
                track_id=track["track_id"],
                title=gen_title,
                style=gen_style,
                prompt=gen_prompt,
                instrumental=args.instrumental,
            )

            if not result:
                failed.append(track["track_id"])
                continue

            # Download and convert
            track_key = track["track_id"]
            ogg_path = args.output_dir / f"{track_key}.ogg"

            audio_url, _dl_suffix = resolve_media_url(result)
            if not audio_url:
                print(f"  FAILED: no fetchable media URL for {track_key} "
                      f"(audio_url={str(result.get('audio_url'))[:60]!r})")
                failed.append(track["track_id"])
                continue
            raw_path = args.output_dir / f"{track_key}{_dl_suffix or '.m4a'}"

            print(f"  Downloading: {audio_url[:80]}...")
            # The CDN returns 403 AccessDenied for a short window after a clip reports
            # complete -- the object is not public yet. The old code never checked the
            # status and wrote the XML error body to a .mp3, so the failure surfaced as
            # "ffmpeg: Failed to find two consecutive MPEG audio frames" three layers
            # downstream. Check, retry, and fail naming the real cause.
            raw_path.parent.mkdir(parents=True, exist_ok=True)
            dl_ok = False
            for attempt in range(1, 6):
                resp = requests.get(audio_url, timeout=120, stream=True)
                if resp.status_code == 200:
                    with raw_path.open("wb") as fh:
                        for chunk in resp.iter_content(65536):
                            fh.write(chunk)
                    head = raw_path.open("rb").read(5)
                    if head.startswith(b"<?xml") or head.startswith(b"<Error"):
                        print(f"  Attempt {attempt}: CDN returned an error document, not audio")
                        raw_path.unlink(missing_ok=True)
                    else:
                        dl_ok = True
                        break
                else:
                    print(f"  Attempt {attempt}: HTTP {resp.status_code} from the CDN")
                if attempt < 5:
                    time.sleep(attempt * 10)
            if not dl_ok:
                print(f"  FAILED: audio never became downloadable for {track_key} "
                      f"(clip exists on Suno; credits already spent -- re-run to re-fetch)")
                failed.append(track["track_id"])
                continue
            print(f"  Saved: {raw_path} ({raw_path.stat().st_size // 1024} KB)")

            convert_to_ogg(raw_path, ogg_path)
            duration = result.get("duration") or probe_duration(ogg_path)
            raw_path.unlink(missing_ok=True)

            # Preserve pinned status if track was already in manifest
            existing_entry = load_manifest().get("tracks", {}).get(track_key, {})
            entry = {
                "file": str(ogg_path.relative_to(PROJECT_ROOT)),
                "tier": "T1",
                "provider": "suno",
                "title": result.get("title", track["title"]),
                "prompt": track["prompt"],
                "style": track["style"],
                "model": "suno-v4",
                "duration": round(duration, 2),
                "loop": True,
                "generated_at": date.today().isoformat(),
            }
            if existing_entry.get("pinned"):
                entry["pinned"] = True
            update_manifest_atomic(track_key, entry)
            print(f"  Track ready: {ogg_path}")

            if args.preview:
                subprocess.run(["mpv", "--no-video", str(ogg_path)])

            succeeded += 1
            generated_keys.append(track_key)

    finally:
        browser.close()

    print(f"\n{'=' * 60}")
    align_import_loops(generated_keys)
    print(f"DONE: {succeeded}/{len(queue)} succeeded")
    if failed:
        print(f"Failed: {', '.join(failed)}")
        # EXIT NON-ZERO. This printed "DONE: 0/2 succeeded" and still exited 0, so a wrapper
        # that gates on the exit code treats a total failure as a success — the same
        # false-green class as a `;`-chained check. The caller must be able to branch.
        sys.exit(1)
    print(f"{'=' * 60}")


if __name__ == "__main__":
    main()
