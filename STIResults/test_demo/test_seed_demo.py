"""Test the demo helper with isolated files and mocked Apple commands on any host."""

from contextlib import redirect_stdout, redirect_stderr
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import seed_demo as demo


class DemoSeedTests(unittest.TestCase):
    def setUp(self):
        # Keep all disposable test content under the project's ignored build folder.
        build = demo.PROJECT / ".build"
        build.mkdir(exist_ok=True)
        self.temporary = tempfile.TemporaryDirectory(prefix="demo-tests-", dir=build)
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.source = self.root / "source.pdf"
        self.source.write_bytes(b"%PDF-1.7\nfictional copy test\n")
        self.container = self.root / "container"
        self.results = self.container / "Documents" / "Results"
        self.results.mkdir(parents=True)

    def test_copy_preserves_source_saved_json_and_unrelated_pdf(self):
        saved = self.results / demo.SAVED_FILENAME
        saved.write_bytes(b"existing saved results")
        other = self.results / "other.pdf"
        other.write_bytes(b"another fixture")
        result = demo.copy_fixture(self.source, self.container)
        self.assertEqual(result.read_bytes(), self.source.read_bytes())
        self.assertEqual(saved.read_bytes(), b"existing saved results")
        self.assertEqual(other.read_bytes(), b"another fixture")
        self.assertEqual(self.source.read_bytes(), b"%PDF-1.7\nfictional copy test\n")

    def test_repeated_run_keeps_one_copy_and_refreshes_only_its_modification_time(self):
        result = demo.copy_fixture(self.source, self.container)
        os.utime(result, (100, 100))
        demo.copy_fixture(self.source, self.container)
        self.assertEqual(list(self.results.iterdir()), [result])
        self.assertGreater(result.stat().st_mtime, 100)

    def test_different_existing_destination_is_never_overwritten(self):
        target = self.results / demo.DEMO_FILENAME
        target.write_bytes(b"a different PDF")
        with self.assertRaises(demo.DemoError):
            demo.copy_fixture(self.source, self.container)
        self.assertEqual(target.read_bytes(), b"a different PDF")

    def test_redirected_results_directory_is_refused(self):
        self.results.rmdir()
        outside = self.root / "outside"
        outside.mkdir()
        try:
            self.results.symlink_to(outside, target_is_directory=True)
        except OSError as error:
            self.skipTest("Host does not allow test symlinks: " + str(error))
        with self.assertRaises(demo.DemoError):
            demo.copy_fixture(self.source, self.container)
        self.assertEqual(list(outside.iterdir()), [])

    def test_failed_validation_never_invokes_simulator_or_copies(self):
        with patch.object(demo.sys, "platform", "darwin"), \
             patch.object(demo, "verify_pdf", side_effect=demo.DemoError("bad fixture")), \
             patch.object(demo, "run_tool") as tool, \
             patch.object(demo, "copy_fixture") as copy, redirect_stderr(io.StringIO()):
            self.assertEqual(demo.main([]), 1)
        tool.assert_not_called()
        copy.assert_not_called()

    def test_no_launch_uses_xcode_identifier_and_selected_simulator(self):
        settings = [{"target": "STIResults", "buildSettings": {"PRODUCT_BUNDLE_IDENTIFIER": "example.demo"}}]
        with patch.object(demo.sys, "platform", "darwin"), \
             patch.object(demo, "verify_pdf"), \
             patch.object(demo, "run_tool", side_effect=[json.dumps(settings), str(self.container)]) as tool, \
             patch.object(demo.subprocess, "run"), redirect_stdout(io.StringIO()):
            self.assertEqual(demo.main(["--simulator", "synthetic-udid", "--no-launch"]), 0)
        self.assertEqual(tool.call_args_list[1].args[0],
                         ["xcrun", "simctl", "get_app_container", "synthetic-udid", "example.demo", "data"])
        self.assertEqual((self.results / demo.DEMO_FILENAME).read_bytes(),
                         (demo.FIXTURES / "fictional_sti_report.pdf").read_bytes())

    def test_verify_only_never_accesses_the_simulator(self):
        with patch.object(demo.sys, "platform", "darwin"), patch.object(demo, "verify_pdf") as verify, \
             patch.object(demo, "run_tool") as tool:
            self.assertEqual(demo.main(["--verify-only"]), 0)
        verify.assert_called_once()
        tool.assert_not_called()

    def test_empty_container_output_is_refused_before_stopping_app_or_copying(self):
        with patch.object(demo.sys, "platform", "darwin"), patch.object(demo, "verify_pdf"), \
             patch.object(demo, "run_tool", return_value=""), \
             patch.object(demo.subprocess, "run") as subprocess_run, redirect_stderr(io.StringIO()):
            self.assertEqual(demo.main(["--bundle-id", "example.demo"]), 1)
        subprocess_run.assert_not_called()
        self.assertEqual(list(self.results.iterdir()), [])

    def test_unsupported_host_does_not_invoke_apple_tools(self):
        with patch.object(demo.sys, "platform", "win32"), patch.object(demo, "verify_pdf") as verify, \
             patch.object(demo, "run_tool") as tool, redirect_stderr(io.StringIO()):
            self.assertEqual(demo.main([]), 1)
        verify.assert_not_called()
        tool.assert_not_called()


if __name__ == "__main__":
    unittest.main()
