"""Deterministic host checks. No VM or waiting required."""
from pathlib import Path
from tempfile import TemporaryDirectory
import importlib.util
import json
import unittest
from unittest.mock import patch

path = Path(__file__).resolve().parents[2]/'usegoodai-codex-installer/quick-connect/tools/windows10_chinese_vm.py'
spec = importlib.util.spec_from_file_location('desktop_vm', path)
vm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vm)


class IdleTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.report = self.root/'shared/report'
        self.report.mkdir(parents=True)
        self.storage = self.root/'storage'
        self.storage.mkdir()
        quiet = patch('builtins.print')
        quiet.start()
        self.addCleanup(quiet.stop)
        self.now = 0
        clock = patch.object(vm.time, 'monotonic', lambda: self.now)
        clock.start()
        self.addCleanup(clock.stop)
        self.watch = vm.Progress()

    def observe(self, tick, step):
        self.now = tick
        (self.report/'stage.txt').write_text(step)
        return self.watch.observe(self.report, self.storage)

    def test_screens_and_repeated_text_do_not_extend_idle_timeout(self):
        self.assertEqual(self.observe(0, 'start'), 600)
        (self.report/'last-desktop.png').touch()
        self.assertEqual(self.observe(599, 'start'), 1)
        with self.assertRaisesRegex(vm.NoProgress, 'start'):
            self.observe(600, 'start')

    def test_advancing_cases_and_stages_extend_progress_only_once(self):
        self.observe(0, 'boot')
        self.assertEqual(self.observe(500, 'installer'), 600)
        self.assertEqual(self.observe(650, 'boot'), 450)
        cases = self.report/'report.json'
        cases.write_text(json.dumps({'cases':[1]}))
        self.assertEqual(self.observe(800, 'installer'), 600)
        cases.write_text('{')
        self.assertEqual(self.observe(1300, 'installer'), 100)
        cases.write_text(json.dumps({'cases':[1]}))
        with self.assertRaises(vm.NoProgress):
            self.observe(1400, 'installer')

    def test_retry_has_no_previous_completion_or_screens(self):
        def guest(root, version, extra, attempt):
            if attempt == 1:
                (self.report/'last-desktop.png').touch()
                (self.report/'completion.json').write_text('{}')
                raise vm.NoProgress('stalled')
            self.assertFalse((self.report/'completion.json').exists())
            first = self.report/'failed-first-attempt'
            self.assertTrue((first/'last-desktop.png').is_file())
            self.assertEqual((first/'timeout.txt').read_text(), 'stalled')
        with patch.object(vm, 'run_guest', side_effect=guest) as execute, patch.object(vm, 'run'):
            vm.run_with_retry(self.root, '11', {})
            self.assertEqual(execute.call_count, 2)

    def test_repeated_stall_fails_and_assertions_are_never_retried(self):
        with patch.object(vm, 'run_guest', side_effect=vm.NoProgress('stalled')) as execute, patch.object(vm, 'run'):
            with self.assertRaises(vm.NoProgress):
                vm.run_with_retry(self.root, '10', {})
            self.assertEqual(execute.call_count, 2)
            self.assertTrue((self.report/'timeout.txt').exists())
        with patch.object(vm, 'run_guest', side_effect=AssertionError('bad UI')) as execute:
            with self.assertRaises(AssertionError):
                vm.run_with_retry(self.root, '10', {})
            self.assertEqual(execute.call_count, 1)


if __name__ == '__main__':
    unittest.main()
