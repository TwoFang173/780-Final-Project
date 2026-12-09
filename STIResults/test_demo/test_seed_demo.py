"""Exercise destructive demo setup only in isolated, project-owned temporary folders."""
from contextlib import redirect_stderr, redirect_stdout
import argparse
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import clear_demo
import demo_support as support
import seed_demo as demo

class DemoTests(unittest.TestCase):
    def setUp(self):
        build = support.PROJECT / ".build"
        build.mkdir(exist_ok=True)
        temporary = tempfile.TemporaryDirectory(prefix="demo-reset-tests-", dir=build)
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        self.container = self.root / "app-data"
        self.results = self.container / "Documents" / "Results"
        self.results.mkdir(parents=True)
        self.pool = self.root / "Sample PDF"
        self.pool.mkdir()
        self.source = self.pool / "first.pdf"
        self.source.write_bytes(b"%PDF-1.7 first sample")
        (self.pool / "second.PDF").write_bytes(b"%PDF-1.7 second sample")
        (self.pool / "notes.txt").write_text("not a PDF")
        self.args = argparse.Namespace(simulator="demo-udid", bundle_id="demo.app", no_launch=True)

    def populate(self):
        (self.results / "old.pdf").write_bytes(b"old PDF")
        (self.results / "mystatus_stiresults_display.json").write_bytes(b"old JSON")
        (self.results / ".hidden").write_bytes(b"hidden")
        nested = self.results / "nested"
        nested.mkdir()
        (nested / "other.pdf").write_bytes(b"nested PDF")

    def test_clear_removes_all_entries_and_keeps_folder_and_container_siblings(self):
        self.populate()
        sibling = self.container / "Documents" / "keep.txt"
        sibling.write_bytes(b"outside Results")
        folder, count = support.clear_results(self.container)
        self.assertEqual(count, 4)
        self.assertEqual(list(folder.iterdir()), [])
        self.assertEqual(sibling.read_bytes(), b"outside Results")

    def test_random_seed_replaces_old_pdf_and_json_with_exactly_one_source_copy(self):
        self.populate()
        before = {p.name:p.read_bytes() for p in self.pool.iterdir()}
        target, count = demo.replace_with_sample(self.source, self.container)
        self.assertEqual(count,4)
        self.assertEqual(list(self.results.iterdir()),[target])
        self.assertEqual(target.read_bytes(),self.source.read_bytes())
        self.assertEqual(before,{p.name:p.read_bytes() for p in self.pool.iterdir()})

    def test_repeated_seed_can_load_a_different_pdf_without_previous_saved_json(self):
        demo.replace_with_sample(self.source,self.container)
        (self.results/'mystatus_stiresults_display.json').write_bytes(b"cache")
        second=self.pool/'second.PDF'
        target,_=demo.replace_with_sample(second,self.container)
        self.assertEqual(list(self.results.iterdir()),[target])
        self.assertEqual(target.read_bytes(),second.read_bytes())

    def test_source_inside_results_is_refused_before_deletion(self):
        source=self.results/'inside.pdf';source.write_bytes(b"keep")
        with self.assertRaises(support.DemoError):demo.replace_with_sample(source,self.container)
        self.assertEqual(source.read_bytes(),b"keep")

    def test_discovery_accepts_all_pdf_extensions_and_ignores_other_files(self):
        self.assertEqual([p.name for p in demo.sample_pdfs(self.pool)],["first.pdf","second.PDF"])

    def test_empty_pool_does_not_clear_results(self):
        empty=self.root/'empty';empty.mkdir()
        self.populate()
        with patch.object(demo,'require_mac'),redirect_stderr(io.StringIO()):
            self.assertEqual(demo.main(['--samples-dir',str(empty)]),1)
        self.assertTrue((self.results/'old.pdf').exists())

    def test_failed_native_validation_never_resolves_or_clears_simulator(self):
        with patch.object(demo,'require_mac'),patch.object(demo,'build_validator'),              patch.object(demo,'verify_pdf',side_effect=support.DemoError('invalid')),              patch.object(demo,'locate_app') as locate,patch.object(demo,'replace_with_sample') as replace,              redirect_stderr(io.StringIO()):
            self.assertEqual(demo.main(['--samples-dir',str(self.pool)]),1)
        locate.assert_not_called();replace.assert_not_called()

    def test_random_choice_uses_whole_pool_and_selected_simulator(self):
        second=self.pool/'second.PDF'
        with patch.object(demo,'require_mac'),patch.object(demo,'build_validator'),              patch.object(demo,'verify_pdf') as verify,patch.object(demo.random,'choice',return_value=second) as choose,              patch.object(demo,'locate_app',return_value=('demo.app',self.container)),              patch.object(demo,'stop_app') as stop,patch.object(demo,'launch_app'),redirect_stdout(io.StringIO()):
            self.assertEqual(demo.main(['--samples-dir',str(self.pool),'--simulator','demo-udid','--no-launch']),0)
        self.assertEqual(set(choose.call_args.args[0]),set(demo.sample_pdfs(self.pool)))
        self.assertEqual(verify.call_args.args[0],second)
        stop.assert_called_once_with('demo-udid','demo.app')
        self.assertEqual((self.results/support.DEMO_FILENAME).read_bytes(),second.read_bytes())

    def test_verify_all_checks_every_pdf_without_simulator_access(self):
        with patch.object(demo,'require_mac'),patch.object(demo,'build_validator'),              patch.object(demo,'verify_pdf') as verify,patch.object(demo,'locate_app') as locate:
            self.assertEqual(demo.main(['--samples-dir',str(self.pool),'--verify-all']),0)
        self.assertEqual({call.args[0] for call in verify.call_args_list},set(demo.sample_pdfs(self.pool)))
        locate.assert_not_called()

    def test_clear_macro_stops_before_clearing_then_launches(self):
        self.populate();events=[]
        def stop(*args):events.append('stop')
        def clear(container):
            events.append('clear');return support.clear_results(container)
        with patch.object(clear_demo,'require_mac'),patch.object(clear_demo,'locate_app',return_value=('demo.app',self.container)),              patch.object(clear_demo,'stop_app',side_effect=stop),patch.object(clear_demo,'clear_results',side_effect=clear),              patch.object(clear_demo,'launch_app',side_effect=lambda *a:events.append('launch')),redirect_stdout(io.StringIO()):
            self.assertEqual(clear_demo.main([]),0)
        self.assertEqual(events,['stop','clear','launch'])
        self.assertEqual(list(self.results.iterdir()),[])

    def test_relative_or_filesystem_root_container_is_refused(self):
        for path in [Path('.'),Path(self.root.anchor)]:
            with self.assertRaises(support.DemoError):support.checked_results(path)

    def test_redirected_results_directory_is_refused(self):
        self.results.rmdir();outside=self.root/'outside';outside.mkdir()
        try:self.results.symlink_to(outside,target_is_directory=True)
        except OSError as error:self.skipTest('Host disallows test symlinks: '+str(error))
        with self.assertRaises(support.DemoError):support.clear_results(self.container)
        self.assertEqual(list(outside.iterdir()),[])

    def test_child_symlink_is_unlinked_without_deleting_its_target(self):
        outside=self.root/'outside.txt';outside.write_bytes(b"keep")
        try:(self.results/'link').symlink_to(outside)
        except OSError as error:self.skipTest('Host disallows test symlinks: '+str(error))
        support.clear_results(self.container)
        self.assertEqual(outside.read_bytes(),b"keep")

    def test_non_absolute_simctl_output_is_refused(self):
        with patch.object(support,'run_tool',return_value=''),self.assertRaises(support.DemoError):
            support.locate_app(self.args)

    def test_host_guard_refuses_before_any_tool_execution(self):
        with patch.object(support.sys,'platform','win32'),patch.object(support,'run_tool') as tool:
            with self.assertRaises(support.DemoError):support.require_mac()
        tool.assert_not_called()

if __name__ == '__main__':unittest.main()
