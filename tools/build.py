#!/usr/bin/env python3
"""Validate events/**/*.yaml and build the static feeds served by the CDN.

    python tools/build.py --check        validate only (used on pull requests)
    python tools/build.py --out dist     validate, then build the feeds

The feeds are read-only files: events.json for the app, ICS calendars, one
share page per event, re-encoded event images, and manifest.json with the
SHA-256 of every file. When
APDIO_SIGNING_KEY is set, manifest.json is signed with Ed25519 so the app can
reject feeds that did not come from this pipeline.
"""
from __future__ import annotations

import argparse
import base64
import datetime as dt
import hashlib
import html
import json
import os
import re
import shutil
import sys
from pathlib import Path
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

import io

import yaml
from jsonschema import Draft202012Validator
from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parent.parent
UID_DOMAIN = "apdio.pt"
DEFAULT_TZ = "Europe/Lisbon"
LANGS = ("pt", "en")

RAW_HTML = re.compile(r"<\s*[A-Za-z/!?]")
CONTROL = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f]")
MD_LINK = re.compile(r"\]\(\s*([^)\s]*)")
IMAGE_FORMATS = {".jpg": "JPEG", ".jpeg": "JPEG", ".png": "PNG"}
IMAGE_MAX_BYTES = 2 * 1024 * 1024
IMAGE_MIN_SIZE = (400, 150)  # wide conference banners are common
IMAGE_LARGE = 1280
IMAGE_THUMB = 256
Image.MAX_IMAGE_PIXELS = 40_000_000  # refuse decompression bombs

UNSAFE_LINK = re.compile(r"\b(http://|javascript:|vbscript:|file:/)", re.I)


# ---------------------------------------------------------------- loading

def _plain(value):
    """YAML turns unquoted dates into date objects; the schema wants strings."""
    if isinstance(value, dt.datetime):
        return value.strftime("%Y-%m-%dT%H:%M")
    if isinstance(value, dt.date):
        return value.isoformat()
    if isinstance(value, dict):
        return {k: _plain(v) for k, v in value.items()}
    if isinstance(value, list):
        return [_plain(v) for v in value]
    return value


def load_yaml(path: Path):
    with path.open(encoding="utf-8") as fh:
        return _plain(yaml.safe_load(fh))


def _strings(value, where=""):
    if isinstance(value, str):
        yield where, value
    elif isinstance(value, dict):
        for k, v in value.items():
            yield from _strings(v, f"{where}/{k}")
    elif isinstance(value, list):
        for i, v in enumerate(value):
            yield from _strings(v, f"{where}/{i}")


def parse_when(text: str):
    """Return (all_day, date | naive datetime). Raises ValueError on bad dates."""
    if "T" in text:
        return False, dt.datetime.strptime(text, "%Y-%m-%dT%H:%M")
    return True, dt.date.fromisoformat(text)


# ------------------------------------------------------------- validation

def check_event(ev, path: Path, tax: dict, validator) -> list[str]:
    if not isinstance(ev, dict):
        return ["file must contain one YAML mapping"]
    errors = [
        f"{'/'.join(map(str, e.path)) or '(root)'}: {e.message}"
        for e in sorted(validator.iter_errors(ev), key=lambda e: list(map(str, e.path)))
    ]
    if errors:
        return errors

    if ev["id"] != path.stem:
        errors.append(f"id '{ev['id']}' must equal the file name '{path.stem}'")
    if path.parent.name != ev["start"][:4]:
        errors.append(f"file must be in folder events/{ev['start'][:4]}/ (year of start)")

    def in_tax(group, value, where):
        if value not in tax[group]:
            errors.append(f"{where}: '{value}' is not in taxonomy '{group}'")

    in_tax("type", ev["type"], "type")
    in_tax("organiser_type", ev["organiser"]["type"], "organiser/type")
    if "venue" in ev:
        in_tax("region", ev["venue"]["region"], "venue/region")
    for v in ev.get("topics", []):
        in_tax("topic", v, "topics")
    for v in ev.get("audience", []):
        in_tax("audience", v, "audience")
    for d in ev.get("important_dates", []):
        in_tax("important_date", d["kind"], "important_dates/kind")
        try:
            dt.date.fromisoformat(d["date"])
        except ValueError:
            errors.append(f"important_dates: '{d['date']}' is not a real date")

    # Text is published to every phone: no markup, no odd characters, https links only.
    for where, text in _strings(ev):
        if CONTROL.search(text):
            errors.append(f"{where}: control characters are not allowed")
        if RAW_HTML.search(text):
            errors.append(f"{where}: HTML is not allowed; use plain text or Markdown")
        for target in MD_LINK.findall(text):
            if not target.startswith("https://"):
                errors.append(f"{where}: link '{target}' must start with https://")
        for link in UNSAFE_LINK.findall(text):
            errors.append(f"{where}: '{link}' links are not allowed; use https://")

    try:
        ZoneInfo(ev.get("timezone", DEFAULT_TZ))
    except (ZoneInfoNotFoundError, ValueError):
        errors.append(f"timezone: '{ev['timezone']}' is not a known time zone")
    try:
        start_day, start = parse_when(ev["start"])
        end_day, end = parse_when(ev["end"])
    except ValueError:
        errors.append("start/end: not a real date or time")
    else:
        if start_day != end_day:
            errors.append("start/end: use dates for both, or date and time for both")
        elif end < start:
            errors.append("end is before start")

    if "image" in ev:
        if Path(ev["image"]).stem != ev["id"]:
            errors.append(f"image must be named '{ev['id']}.jpg' or '{ev['id']}.png'")
        else:
            problem = check_image(path.parent / ev["image"])
            if problem:
                errors.append(f"image: {problem}")
        if "image_alt" not in ev:
            errors.append("image_alt is required with an image (it describes the picture for screen readers)")
    elif "image_alt" in ev or "image_credit" in ev:
        errors.append("image_alt and image_credit need an image")

    if ev["format"] != "online" and "venue" not in ev:
        errors.append("venue is required unless format is 'online'")
    return errors


def check_image(path: Path) -> str | None:
    """Return what is wrong with the image file, or None when it is acceptable."""
    if not path.is_file():
        return f"file '{path.name}' not found next to the event"
    if path.stat().st_size > IMAGE_MAX_BYTES:
        return f"file is larger than {IMAGE_MAX_BYTES // 1024 // 1024} MB"
    try:
        with Image.open(path) as im:
            kind, size = im.format, im.size
            im.verify()
        with Image.open(path) as im:
            im.load()  # decode fully: verify() alone misses truncated data
    except Exception as exc:  # Pillow raises many types for damaged or hostile files
        return f"not a readable image ({type(exc).__name__})"
    if kind != IMAGE_FORMATS[path.suffix]:
        return f"content is {kind}, which does not match the file extension"
    if size[0] < IMAGE_MIN_SIZE[0] or size[1] < IMAGE_MIN_SIZE[1]:
        return f"must be at least {IMAGE_MIN_SIZE[0]}x{IMAGE_MIN_SIZE[1]} pixels, is {size[0]}x{size[1]}"
    return None


def render_image(path: Path) -> dict[str, tuple[bytes, tuple[int, int]]]:
    """Re-encode an event image as plain JPEG in two sizes.

    Decoding and re-encoding drops EXIF data (camera, GPS position) and anything
    else hidden in the original file, so only pixels reach the public feed.
    """
    with Image.open(path) as original:
        im = ImageOps.exif_transpose(original).convert("RGBA")
    flat = Image.new("RGB", im.size, (255, 255, 255))
    flat.paste(im, mask=im.getchannel("A"))
    large = flat.copy()
    large.thumbnail((IMAGE_LARGE, IMAGE_LARGE), Image.LANCZOS)
    # Scaled, never cropped: logos and posters lose text when cut to a square.
    thumb = flat.copy()
    thumb.thumbnail((IMAGE_THUMB, IMAGE_THUMB), Image.LANCZOS)
    out = {}
    for name, picture in (("large", large), ("thumb", thumb)):
        buffer = io.BytesIO()
        picture.save(buffer, "JPEG", quality=82, optimize=True)
        out[name] = (buffer.getvalue(), picture.size)
    return out


def load_all(root: Path = ROOT):
    """Return (taxonomies, events, errors). Events are empty when errors exist."""
    tax = load_yaml(root / "schema" / "taxonomies.yaml")
    schema = json.loads((root / "schema" / "event.schema.json").read_text(encoding="utf-8"))
    validator = Draft202012Validator(schema)
    events, errors, seen = [], [], {}
    files = [p for p in sorted((root / "events").rglob("*")) if not p.is_dir()]
    images = {p for p in files if p.suffix in IMAGE_FORMATS}
    for path in files:
        rel = path.relative_to(root)
        if path in images:
            continue
        if path.suffix != ".yaml":
            errors.append(f"{rel}: only .yaml files and event images are allowed in events/")
            continue
        try:
            ev = load_yaml(path)
        except yaml.YAMLError as exc:
            errors.append(f"{rel}: invalid YAML: {str(exc).splitlines()[0]}")
            continue
        problems = check_event(ev, path, tax, validator)
        if not problems and ev["id"] in seen:
            problems.append(f"id '{ev['id']}' is already used by {seen[ev['id']]}")
        errors += [f"{rel}: {p}" for p in problems]
        if isinstance(ev, dict) and isinstance(ev.get("image"), str):
            images.discard(path.parent / ev["image"])
        if not problems:
            seen[ev["id"]] = rel
            events.append(ev)
    errors += [f"{p.relative_to(root)}: image is not used by any event" for p in sorted(images)]
    return tax, ([] if errors else events), errors


# ------------------------------------------------------------------ feeds

def feed_event(ev: dict) -> dict:
    out = dict(ev)
    out.setdefault("status", "scheduled")
    out.setdefault("timezone", DEFAULT_TZ)
    all_day, start = parse_when(ev["start"])
    out["all_day"] = all_day
    if not all_day:
        tz = ZoneInfo(out["timezone"])
        _, end = parse_when(ev["end"])
        for key, value in (("start_utc", start), ("end_utc", end)):
            out[key] = value.replace(tzinfo=tz).astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    return out


def loc(text: dict, lang: str) -> str:
    return text.get(lang) or text["pt"]


def ics_text(text: str) -> str:
    text = text.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,")
    return text.replace("\r\n", "\\n").replace("\n", "\\n")


def ics_fold(line: str) -> str:
    """Fold to 75 octets per line (RFC 5545 3.1) without splitting a character."""
    parts, cur = [], b""
    for ch in line:
        enc = ch.encode("utf-8")
        if len(cur) + len(enc) > 75:
            parts.append(cur.decode("utf-8"))
            cur = b" " + enc
        else:
            cur += enc
    parts.append(cur.decode("utf-8"))
    return "\r\n".join(parts)


def _ics_date(day: dt.date) -> str:
    return day.strftime("%Y%m%d")


def vevents(ev: dict, lang: str, tax: dict, stamp: dt.datetime) -> list[str]:
    title = loc(ev["title"], lang)
    dtstamp = "DTSTAMP:" + stamp.strftime("%Y%m%dT%H%M%SZ")
    link = ev.get("website") or ev.get("registration_url")
    lines = ["BEGIN:VEVENT", f"UID:{ev['id']}@{UID_DOMAIN}", dtstamp]
    if ev["all_day"]:
        lines += [
            "DTSTART;VALUE=DATE:" + _ics_date(dt.date.fromisoformat(ev["start"])),
            "DTEND;VALUE=DATE:" + _ics_date(dt.date.fromisoformat(ev["end"]) + dt.timedelta(days=1)),
        ]
    else:
        lines += [
            "DTSTART:" + re.sub(r"[-:]", "", ev["start_utc"]),
            "DTEND:" + re.sub(r"[-:]", "", ev["end_utc"]),
        ]
    lines.append("SUMMARY:" + ics_text(title))
    description = "\n\n".join(p for p in (loc(ev["summary"], lang) if "summary" in ev else "", link or "") if p)
    if description:
        lines.append("DESCRIPTION:" + ics_text(description))
    if "venue" in ev:
        venue = ev["venue"]
        lines.append("LOCATION:" + ics_text(", ".join(venue[k] for k in ("name", "address", "city") if k in venue)))
    if link:
        lines.append("URL:" + link)
    lines.append("STATUS:" + ("CANCELLED" if ev["status"] == "cancelled" else "CONFIRMED"))
    lines.append("END:VEVENT")

    for item in ev.get("important_dates", []):
        day = dt.date.fromisoformat(item["date"])
        label = tax["important_date"][item["kind"]][lang]
        lines += [
            "BEGIN:VEVENT",
            f"UID:{ev['id']}-{item['kind']}-{item['date']}@{UID_DOMAIN}",
            dtstamp,
            "DTSTART;VALUE=DATE:" + _ics_date(day),
            "DTEND;VALUE=DATE:" + _ics_date(day + dt.timedelta(days=1)),
            "SUMMARY:" + ics_text(f"{label}: {title}"),
        ]
        if "note" in item:
            lines.append("DESCRIPTION:" + ics_text(loc(item["note"], lang)))
        lines += ["TRANSP:TRANSPARENT", "END:VEVENT"]
    return lines


def calendar(events: list[dict], lang: str, tax: dict, stamp: dt.datetime) -> str:
    name = "Calendário APDIO" if lang == "pt" else "APDIO Calendar"
    lines = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        f"PRODID:-//APDIO//Calendar//{lang.upper()}",
        "CALSCALE:GREGORIAN",
        "METHOD:PUBLISH",
        "X-WR-CALNAME:" + ics_text(name),
    ]
    for ev in events:
        lines += vevents(ev, lang, tax, stamp)
    lines.append("END:VCALENDAR")
    return "\r\n".join(ics_fold(line) for line in lines) + "\r\n"


def share_page(ev: dict, tax: dict) -> str:
    """Web fallback for shared links. Everything is escaped; no scripts are used."""
    e = html.escape
    when = ev["start"] if ev["start"] == ev["end"] else f"{ev['start']} – {ev['end']}"
    where = ", ".join(ev["venue"][k] for k in ("name", "city") if k in ev.get("venue", {})) or "Online"
    blocks = []
    if isinstance(ev.get("image"), dict):
        alt = loc(ev["image"]["alt"], "pt") if "alt" in ev["image"] else ""
        blocks.append(f'<img src="../../{e(ev["image"]["large"]["path"], quote=True)}" alt="{e(alt, quote=True)}">')
    for lang in LANGS:
        if lang not in ev["title"]:
            continue
        body = loc(ev.get("summary", {"pt": ""}), lang)
        blocks.append(
            f'<section lang="{lang}"><h1>{e(ev["title"][lang])}</h1>'
            f"<p>{e(tax['type'][ev['type']][lang])} · {e(when.replace('T', ' '))} · {e(where)}</p>"
            + (f"<p>{e(body)}</p>" if body else "")
            + "</section>"
        )
    links = [f'<a href="event.{lang}.ics">ICS ({lang.upper()})</a>' for lang in LANGS]
    for key, label in (("website", "Website"), ("registration_url", "Inscrição / Registration")):
        if key in ev:
            links.append(f'<a rel="noopener noreferrer" href="{e(ev[key], quote=True)}">{label}</a>')
    return (
        '<!doctype html><html lang="pt"><head><meta charset="utf-8">'
        '<meta name="viewport" content="width=device-width, initial-scale=1">'
        "<meta http-equiv=\"Content-Security-Policy\" content=\"default-src 'none'; img-src 'self'; style-src 'unsafe-inline'\">"
        '<meta name="referrer" content="no-referrer">'
        f"<title>{e(ev['title']['pt'])}</title>"
        "<style>body{font:16px/1.5 system-ui,sans-serif;max-width:40rem;margin:2rem auto;padding:0 1rem}"
        "a{display:inline-block;margin:0 1rem .5rem 0}img{max-width:100%;height:auto;border-radius:8px}"
        "</style></head><body>"
        + "".join(blocks)
        + "<p>" + "".join(links) + "</p></body></html>\n"
    )


def build(out: Path, root: Path = ROOT, stamp: dt.datetime | None = None) -> list[str]:
    """Build the feeds into `out`. Returns validation errors; nothing is written if any."""
    tax, events, errors = load_all(root)
    if errors:
        return errors
    if out.exists():
        if any(out.iterdir()) and not (out / "manifest.json").exists():
            return [f"{out} exists and is not a previous build; refusing to replace it"]
        shutil.rmtree(out)
    stamp = stamp or dt.datetime.fromtimestamp(
        int(os.environ.get("SOURCE_DATE_EPOCH", dt.datetime.now(dt.timezone.utc).timestamp())), dt.timezone.utc
    )
    sources = {ev["id"]: root / "events" / ev["start"][:4] / ev["image"] for ev in events if "image" in ev}
    events = sorted((feed_event(ev) for ev in events), key=lambda ev: (ev["start"], ev["id"]))

    files: dict[str, bytes] = {}
    for ev in events:
        alt, credit = ev.pop("image_alt", None), ev.pop("image_credit", None)
        if ev["id"] not in sources:
            continue
        image = {}
        for name, (data, (width, height)) in render_image(sources[ev["id"]]).items():
            digest = hashlib.sha256(data).hexdigest()
            # The hash in the name lets CDNs cache images forever and never serve a stale one.
            out_path = f"img/{ev['id']}.{name}.{digest[:12]}.jpg"
            files[out_path] = data
            image[name] = {"path": out_path, "sha256": digest, "width": width, "height": height}
        if alt:
            image["alt"] = alt
        if credit:
            image["credit"] = credit
        ev["image"] = image
    feed = {"schema": 1, "generated": stamp.strftime("%Y-%m-%dT%H:%M:%SZ"), "taxonomies": tax, "events": events}
    files["events.json"] = json.dumps(feed, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode("utf-8")
    for lang in LANGS:
        files[f"calendar.{lang}.ics"] = calendar(events, lang, tax, stamp).encode("utf-8")
    for ev in events:
        files[f"e/{ev['id']}/index.html"] = share_page(ev, tax).encode("utf-8")
        for lang in LANGS:
            files[f"e/{ev['id']}/event.{lang}.ics"] = calendar([ev], lang, tax, stamp).encode("utf-8")

    manifest = {
        "schema": 1,
        "generated": feed["generated"],
        "files": {name: {"sha256": hashlib.sha256(data).hexdigest(), "bytes": len(data)} for name, data in sorted(files.items())},
    }
    files["manifest.json"] = json.dumps(manifest, sort_keys=True, separators=(",", ":")).encode("utf-8")

    key = os.environ.get("APDIO_SIGNING_KEY")
    if key:
        from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

        signature = Ed25519PrivateKey.from_private_bytes(base64.b64decode(key)).sign(files["manifest.json"])
        files["manifest.json.sig"] = base64.b64encode(signature) + b"\n"

    for name, data in files.items():
        target = out / name
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    return []


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true", help="validate only")
    mode.add_argument("--out", type=Path, help="folder to build the feeds into")
    parser.add_argument("--require-signature", action="store_true", help="fail when APDIO_SIGNING_KEY is not set")
    args = parser.parse_args(argv)

    if args.require_signature and not os.environ.get("APDIO_SIGNING_KEY"):
        print("error: APDIO_SIGNING_KEY is not set", file=sys.stderr)
        return 1
    errors = load_all()[2] if args.check else build(args.out)
    for error in errors:
        print(f"error: {error}", file=sys.stderr)
    if errors:
        return 1
    print("events are valid" if args.check else f"built {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
