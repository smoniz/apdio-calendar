import base64
import datetime as dt
import hashlib
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import yaml
from PIL import Image
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import build  # noqa: E402

STAMP = dt.datetime(2026, 12, 21, 12, 0, tzinfo=dt.timezone.utc)

VALID = {
    "id": "or-healthcare",
    "title": {"pt": "Aplicações de IO na Saúde; edição 1, Coimbra", "en": "OR Applications in Healthcare"},
    "summary": {"pt": "Um dia de casos práticos."},
    "type": "workshop",
    "format": "in-person",
    "start": "2026-11-06T09:30",
    "end": "2026-11-06T17:00",
    "organiser": {"name": "APDIO", "type": "apdio"},
    "venue": {"city": "Coimbra", "region": "centro"},
    "website": "https://www.apdio.pt/",
    "language": ["pt"],
    "topics": ["healthcare"],
    "important_dates": [{"kind": "registration-close", "date": "2026-10-30"}],
}


class PipelineTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root)
        shutil.copytree(ROOT / "schema", self.root / "schema")

    def write(self, event, year="2026", name=None):
        path = self.root / "events" / year / f"{name or event['id']}.yaml"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(yaml.safe_dump(event, allow_unicode=True), encoding="utf-8")

    def errors(self, **changes):
        self.write({**VALID, **changes})
        return build.load_all(self.root)[2]

    def test_repository_events_are_valid(self):
        self.assertEqual(build.load_all(ROOT)[2], [])

    def test_valid_event_passes(self):
        self.assertEqual(self.errors(), [])

    def test_rejections(self):
        cases = {
            "html": {"summary": {"pt": "Olá <script>alert(1)</script>"}},
            "img tag": {"description": {"pt": "<img src=x onerror=alert(1)>"}},
            "http url": {"website": "http://www.apdio.pt/"},
            "javascript url": {"registration_url": "javascript:alert(1)"},
            "markdown js link": {"description": {"pt": "[clique](javascript:alert(1))"}},
            "markdown http link": {"description": {"pt": "[clique](http://example.org)"}},
            "bare http link in text": {"description": {"pt": "Ver http://example.org"}},
            "unknown topic": {"topics": ["astrology"]},
            "unknown type": {"type": "party"},
            "unknown field": {"push_to_all": True},
            "end before start": {"end": "2026-11-06T08:00"},
            "mixed date and time": {"end": "2026-11-06"},
            "impossible date": {"start": "2026-02-30T09:30"},
            "bad timezone": {"timezone": "Mars/Olympus"},
            "control character": {"summary": {"pt": "a\x07b"}},
            "missing portuguese title": {"title": {"en": "Only English"}},
        }
        for name, change in cases.items():
            with self.subTest(name):
                self.assertNotEqual(self.errors(**change), [])

    def test_in_person_event_needs_venue(self):
        event = {k: v for k, v in VALID.items() if k != "venue"}
        self.write(event)
        self.assertTrue(any("venue is required" in e for e in build.load_all(self.root)[2]))

    def test_id_must_match_file_and_year_folder(self):
        self.write(VALID, name="other-name")
        self.assertTrue(any("must equal the file name" in e for e in build.load_all(self.root)[2]))
        shutil.rmtree(self.root / "events")
        self.write(VALID, year="2027")
        self.assertTrue(any("events/2026/" in e for e in build.load_all(self.root)[2]))

    def test_non_yaml_file_is_rejected(self):
        self.write(VALID)
        (self.root / "events" / "2026" / "payload.html").write_text("<html>")
        self.assertTrue(any("only .yaml" in e for e in build.load_all(self.root)[2]))

    def test_invalid_events_publish_nothing(self):
        self.write({**VALID, "website": "http://insecure.example"})
        out = self.root / "dist"
        self.assertNotEqual(build.build(out, self.root, STAMP), [])
        self.assertFalse(out.exists())

    def test_build_refuses_to_replace_foreign_folder(self):
        self.write(VALID)
        out = self.root / "precious"
        out.mkdir()
        (out / "thesis.txt").write_text("keep me")
        self.assertNotEqual(build.build(out, self.root, STAMP), [])
        self.assertTrue((out / "thesis.txt").exists())

    def test_build_outputs_and_manifest_hashes(self):
        self.write(VALID)
        out = self.root / "dist"
        self.assertEqual(build.build(out, self.root, STAMP), [])
        manifest = json.loads((out / "manifest.json").read_text())
        self.assertIn("e/or-healthcare/index.html", manifest["files"])
        for name, info in manifest["files"].items():
            self.assertEqual(hashlib.sha256((out / name).read_bytes()).hexdigest(), info["sha256"])

        event = json.loads((out / "events.json").read_text(encoding="utf-8"))["events"][0]
        self.assertFalse(event["all_day"])
        self.assertEqual(event["start_utc"], "2026-11-06T09:30:00Z")  # Lisbon is UTC in November
        self.assertEqual(event["status"], "scheduled")
        self.assertFalse((out / "manifest.json.sig").exists())
        # A rebuild replaces a previous build.
        self.assertEqual(build.build(out, self.root, STAMP), [])

    def test_summer_time_is_converted_to_utc(self):
        self.write({**VALID, "start": "2026-07-20T09:00", "end": "2026-07-20T18:00"})
        _, events, errors = build.load_all(self.root)
        self.assertEqual(errors, [])
        self.assertEqual(build.feed_event(events[0])["start_utc"], "2026-07-20T08:00:00Z")

    def test_ics_format(self):
        self.write(VALID)
        out = self.root / "dist"
        build.build(out, self.root, STAMP)
        raw = (out / "calendar.pt.ics").read_bytes()
        self.assertTrue(raw.endswith(b"END:VCALENDAR\r\n"))
        self.assertNotIn(b"\n", raw.replace(b"\r\n", b""))
        for line in raw.split(b"\r\n"):
            self.assertLessEqual(len(line), 75)
        text = raw.decode("utf-8").replace("\r\n ", "")  # unfold
        self.assertIn("SUMMARY:Aplicações de IO na Saúde\\; edição 1\\, Coimbra", text)
        self.assertIn("DTSTART:20261106T093000Z", text)
        self.assertIn("UID:or-healthcare-registration-close-2026-10-30@apdio.pt", text)
        self.assertIn("DTSTART;VALUE=DATE:20261030\r\nDTEND;VALUE=DATE:20261031", text)
        self.assertIn("SUMMARY:OR Applications in Healthcare", (out / "calendar.en.ics").read_text(encoding="utf-8"))

    def test_all_day_end_is_exclusive(self):
        self.write({**VALID, "start": "2026-11-06", "end": "2026-11-08"})
        out = self.root / "dist"
        build.build(out, self.root, STAMP)
        text = (out / "calendar.pt.ics").read_text(encoding="utf-8")
        self.assertIn("DTSTART;VALUE=DATE:20261106", text)
        self.assertIn("DTEND;VALUE=DATE:20261109", text)

    def test_share_page_escapes_text(self):
        event = build.feed_event({**VALID, "title": {"pt": 'A & B "citação"'}})
        page = build.share_page(event, build.load_yaml(ROOT / "schema" / "taxonomies.yaml"))
        self.assertIn("A &amp; B &quot;citação&quot;", page)
        self.assertIn("default-src 'none'", page)
        self.assertNotIn("<script", page)

    def image(self, name="or-healthcare.jpg", size=(1600, 900), year="2026", **save):
        path = self.root / "events" / year / name
        path.parent.mkdir(parents=True, exist_ok=True)
        Image.new("RGB", size, (200, 30, 120)).save(path, **save)
        return path

    def test_image_is_reencoded_in_two_sizes_with_hashes(self):
        exif = Image.Exif()
        exif[0x010F] = "SecretCameraMaker"
        self.image(exif=exif)
        self.assertIn(b"SecretCameraMaker", (self.root / "events/2026/or-healthcare.jpg").read_bytes())
        self.write({**VALID, "image": "or-healthcare.jpg", "image_alt": {"pt": "Sala de conferências"},
                    "image_credit": "APDIO"})
        out = self.root / "dist"
        self.assertEqual(build.build(out, self.root, STAMP), [])
        event = json.loads((out / "events.json").read_text(encoding="utf-8"))["events"][0]
        self.assertNotIn("image_alt", event)
        self.assertEqual(event["image"]["alt"], {"pt": "Sala de conferências"})
        self.assertEqual(event["image"]["credit"], "APDIO")
        manifest = json.loads((out / "manifest.json").read_text())["files"]
        for name, size in (("large", (1280, 720)), ("thumb", (256, 144))):
            info = event["image"][name]
            data = (out / info["path"]).read_bytes()
            self.assertEqual(hashlib.sha256(data).hexdigest(), info["sha256"])
            self.assertEqual(manifest[info["path"]]["sha256"], info["sha256"])
            self.assertNotIn(b"SecretCameraMaker", data)  # metadata is stripped
            with Image.open(out / info["path"]) as im:
                self.assertEqual((im.format, im.size), ("JPEG", size))
            self.assertEqual((info["width"], info["height"]), size)
        self.assertIn('img-src', (out / "e/or-healthcare/index.html").read_text())

    def test_transparent_png_is_flattened(self):
        path = self.root / "events/2026/or-healthcare.png"
        path.parent.mkdir(parents=True)
        Image.new("RGBA", (800, 400), (0, 0, 0, 0)).save(path)
        self.write({**VALID, "image": "or-healthcare.png", "image_alt": {"pt": "Fundo"}})
        out = self.root / "dist"
        self.assertEqual(build.build(out, self.root, STAMP), [])
        thumb = next((out / "img").glob("*.thumb.*.jpg"))
        with Image.open(thumb) as im:
            self.assertGreater(min(im.convert("RGB").getpixel((10, 10))), 240)  # white, not black

    def test_image_rejections(self):
        def errors(event_change, make):
            shutil.rmtree(self.root / "events", ignore_errors=True)
            make()
            self.write({**VALID, **event_change})
            return build.load_all(self.root)[2]

        ok = {"image": "or-healthcare.jpg", "image_alt": {"pt": "Sala de conferências"}}
        folder = self.root / "events" / "2026"

        def text_file():
            folder.mkdir(parents=True)
            (folder / "or-healthcare.jpg").write_text("<script>alert(1)</script>")

        def truncated():
            path = self.image()
            path.write_bytes(path.read_bytes()[:400])

        def huge():
            path = self.image()
            path.write_bytes(path.read_bytes() + b"\0" * (2 * 1024 * 1024))

        cases = {
            "missing file": (ok, lambda: None),
            "not an image": (ok, text_file),
            "truncated": (ok, truncated),
            "png content in jpg": (ok, lambda: self.image(format="PNG")),
            "too small": (ok, lambda: self.image(size=(120, 80))),
            "too large in bytes": (ok, huge),
            "name differs from id": ({"image": "other.jpg"}, lambda: self.image(name="other.jpg")),
            "unused image": ({}, lambda: self.image(name="leftover.png")),
            "svg not allowed": ({"image": "or-healthcare.svg"}, lambda: None),
            "alt without image": ({"image_alt": {"pt": "x"}}, lambda: None),
            "image without alt": ({"image": "or-healthcare.jpg"}, self.image),
        }
        for name, (change, make) in cases.items():
            with self.subTest(name):
                self.assertNotEqual(errors(change, make), [])
        self.assertEqual(errors(ok, self.image), [])

    def test_manifest_signature_verifies(self):
        self.write(VALID)
        key = Ed25519PrivateKey.generate()
        raw = serialization.Encoding.Raw
        secret = base64.b64encode(
            key.private_bytes(raw, serialization.PrivateFormat.Raw, serialization.NoEncryption())
        ).decode()
        out = self.root / "dist"
        with mock.patch.dict("os.environ", {"APDIO_SIGNING_KEY": secret}):
            self.assertEqual(build.build(out, self.root, STAMP), [])
        signature = base64.b64decode((out / "manifest.json.sig").read_bytes())
        key.public_key().verify(signature, (out / "manifest.json").read_bytes())  # raises if wrong


if __name__ == "__main__":
    unittest.main()
