"""Check the two-stage workflow with isolated files and no Apple tooling."""
from contextlib import redirect_stdout
import io
import json
import os
from pathlib import Path
import shutil
import tempfile
import unittest
from unittest.mock import patch

import update_demo as demo
from demo_support import PROJECT, FIXTURES, DEMO_FILENAME, DemoError


class UpdateDemoTests(unittest.TestCase):
    def setUp(self):
        build = PROJECT / ".build"
        build.mkdir(exist_ok=True)
        temporary = tempfile.TemporaryDirectory(prefix="update-demo-tests-", dir=build)
        self.root = Path(temporary.name).resolve()
        assert self.root.is_relative_to(build.resolve())
        self.addCleanup(temporary.cleanup)
        self.container = self.root / "app-data"
        self.results = self.container / "Documents" / "Results"
        self.results.mkdir(parents=True)
        self.old_source = self.results / DEMO_FILENAME
        shutil.copyfile(FIXTURES / demo.CASES["old"][0], self.old_source)
        self.saved = self.results / demo.SAVED_FILENAME
        self.old_json = json.dumps(demo.expected_report("old"), indent=2).encode()

    def save_old_json(self):
        # Mimic a completed app save. The production helper only observes this file.
        self.saved.write_bytes(self.old_json)

    def test_new_pdf_preserves_old_json_bytes_timestamp_and_source(self):
        self.save_old_json()
        original_pdf = self.old_source.read_bytes()
        os.utime(self.saved, (100, 100))
        timestamp = self.saved.stat().st_mtime_ns
        destination = demo.add_newer_report(self.container)
        self.assertEqual(self.saved.read_bytes(), self.old_json)
        self.assertEqual(self.saved.stat().st_mtime_ns, timestamp)
        self.assertEqual(self.old_source.read_bytes(), original_pdf)
        self.assertEqual(destination.read_bytes(), (FIXTURES / demo.CASES["new"][0]).read_bytes())
        self.assertEqual({p.name for p in self.results.iterdir()},
                         {DEMO_FILENAME, demo.NEW_FILENAME, demo.SAVED_FILENAME})

    def test_new_pdf_ranks_after_existing_pdf_without_changing_collection_dates(self):
        self.save_old_json()
        os.utime(self.old_source, (2_000_000_000, 2_000_000_000))
        destination = demo.add_newer_report(self.container)
        self.assertGreater(destination.stat().st_mtime, self.old_source.stat().st_mtime)
        self.assertEqual(json.loads(self.saved.read_bytes())["report"]["date"], "27.04.2016")

    def test_missing_saved_json_requires_finishing_the_old_stage(self):
        with self.assertRaises(DemoError):
            demo.add_newer_report(self.container)
        self.assertEqual(list(self.results.iterdir()), [self.old_source])

    def test_wrong_saved_report_is_not_replaced(self):
        other = json.dumps(demo.expected_report("new")).encode()
        self.saved.write_bytes(other)
        with self.assertRaises(DemoError):
            demo.add_newer_report(self.container)
        self.assertEqual(self.saved.read_bytes(), other)
        self.assertFalse((self.results / demo.NEW_FILENAME).exists())

    def test_different_new_demo_filename_is_not_overwritten(self):
        self.save_old_json()
        destination = self.results / demo.NEW_FILENAME
        destination.write_bytes(b"another file")
        with self.assertRaises(DemoError):
            demo.add_newer_report(self.container)
        self.assertEqual(destination.read_bytes(), b"another file")
        self.assertEqual(self.saved.read_bytes(), self.old_json)

    def test_wait_observes_the_app_save_instead_of_creating_json(self):
        self.assertFalse(self.saved.exists())
        with patch.object(demo.time, "sleep", side_effect=lambda _: self.save_old_json()) as sleep:
            data = demo.wait_for_saved_report(self.container, "old")
        sleep.assert_called_once()
        self.assertEqual(data, self.old_json)

    def test_wait_expires_when_the_app_has_not_generated_json(self):
        with self.assertRaises(DemoError):
            demo.wait_for_saved_report(self.container, "old", timeout=0)
        self.assertFalse(self.saved.exists())

    def test_verify_stage_only_observes_saved_json(self):
        self.saved.write_bytes(json.dumps(demo.expected_report("new")).encode())
        before = self.saved.read_bytes()
        with patch.object(demo, "require_mac"), \
             patch.object(demo, "locate_app", return_value=("demo.app", self.container)), \
             patch.object(demo, "build_validator") as build, \
             patch.object(demo, "stop_app") as stop, \
             patch.object(demo, "launch_app") as launch, redirect_stdout(io.StringIO()):
            self.assertEqual(demo.main(["verify"]), 0)
        build.assert_not_called()
        stop.assert_not_called()
        launch.assert_not_called()
        self.assertEqual(self.saved.read_bytes(), before)


if __name__ == "__main__":
    unittest.main()
