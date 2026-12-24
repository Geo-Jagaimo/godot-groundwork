"""Offline regression tests for release packaging and metadata updates."""

from contextlib import chdir
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

import release


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.info = {
            "tag_name": "v1.0.4",
            "draft": False,
            "prerelease": False,
            "published_at": "2026-12-24T15:02:47Z",
            "html_url": "https://example.org/releases/tag/v1.0.4",
            "body": "## What's Changed\r\n* Fixed terrain\r\n",
            "assets": [],
        }

    def test_package_uses_tag_and_rerun_is_idempotent(self):
        root = Path(__file__).resolve().parents[1]
        tmp = Path(self.enterContext(TemporaryDirectory()))
        self.enterContext(chdir(tmp))
        self.enterContext(patch.dict(os.environ, GITHUB_EVENT_NAME="workflow_dispatch"))
        for name in (*release.FIELDS, ".gitattributes", "LICENSE", "README.md"):
            Path(name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy(root / name, name)
        for name in release.FIELDS:
            file = Path(name)
            file.write_text(release.stamp(name, file.read_text(), "1.0.3"))
        tests = Path("addons/groundwork/tests")
        tests.mkdir()
        (tests / "test.gd").touch()
        subprocess.run(["git", "init", "-q"], check=True)
        subprocess.run(["git", "add", "."], check=True)
        subprocess.run(["git", "-c", "user.name=Test", "-c", "user.email=test@example.org",
                        "-c", "commit.gpgsign=false", "commit", "-qm", "Fixture"], check=True)
        subprocess.run(["git", "tag", "v1.0.4"], check=True)

        Path("README.md").write_text("Newer main checkout")
        log = Path("CHANGELOG.md")
        log.write_text("# Changelog\n\n## [1.0.3]\n")
        release.prepare("v1.0.4", self.info, tmp)
        package = tmp / release.ASSET
        with ZipFile(package) as archive:
            self.assertEqual(archive.read("README.md"), (root / "README.md").read_bytes())
            self.assertIn("LICENSE", archive.namelist())
            self.assertNotIn("addons/groundwork/tests/test.gd", archive.namelist())
            for name in release.FIELDS:
                self.assertEqual(archive.read(name), Path(name).read_bytes())
                self.assertIn(b"1.0.4", archive.read(name))
        self.assertIn("## [1.0.4](https://example.org/releases/tag/v1.0.4) (2026-12-24)", log.read_text())
        self.assertIn("### What's Changed\n* Fixed terrain", log.read_text())
        digest = "sha256:" + hashlib.sha256(package.read_bytes()).hexdigest()
        self.info["assets"] = [{"name": release.ASSET, "digest": digest}]
        retry = tmp / "retry"
        retry.mkdir()
        release.prepare("v1.0.4", self.info, retry)
        self.assertFalse((retry / release.ASSET).exists())
        self.assertEqual(log.read_text().count("## [1.0.4]"), 1)
        self.info["assets"][0]["digest"] = "different"
        with self.assertRaisesRegex(ValueError, "Refusing to replace"):
            release.prepare("v1.0.4", self.info, retry)

    def test_backfill_preserves_newer_version_and_orders_numerically(self):
        cfg = 'version="1.0.10"'
        self.assertEqual(release.stamp(release.PLUGIN, cfg, "1.0.4", keep_newer=True), cfg)
        text = "# Changelog\n\n## [1.0.10]\n\n## [1.0.3]\n"
        result = release.changelog(text, "1.0.4", self.info)
        self.assertLess(result.index("[1.0.10]"), result.index("[1.0.4]"))
        self.assertLess(result.index("[1.0.4]"), result.index("[1.0.3]"))

    def test_blank_notes_use_generated_notes(self):
        self.info["body"] = None
        with patch("subprocess.check_output", return_value="## Updates\n* New map") as api:
            result = release.changelog("# Changelog\n\n## [1.0.3]\n", "1.0.4", self.info)
        self.assertIn("tag_name=v1.0.4", api.call_args.args[0])
        self.assertIn("### Updates\n* New map", result)

    def test_validate_tag_before_api_call(self):
        for tag in ("1.0.5", "v1.0.5"):
            with patch("subprocess.check_output", return_value="{}") as api, patch("release.prepare"):
                release.main(tag, ".")
                self.assertTrue(api.call_args.args[0][-1].endswith(f"/tags/{tag}"))
        for tag in ("", "main", "1.0.05", "1.0.5-beta", "../1.0.5", "1.0.5\n"):
            with self.subTest(tag=tag), self.assertRaises(SystemExit):
                release.main(tag, ".")

    def test_refuse_draft_prerelease_or_wrong_tag(self):
        for change in ({"draft": True}, {"prerelease": True}, {"tag_name": "other"}):
            with self.subTest(change=change), self.assertRaises(ValueError):
                release.prepare("v1.0.4", self.info | change, Path("."))

    def test_missing_or_ambiguous_field_fails(self):
        for cfg in ("", 'version="1.0.3"\nversion="1.0.3"'):
            with self.assertRaises(ValueError):
                release.stamp(release.PLUGIN, cfg, "1.0.4")
