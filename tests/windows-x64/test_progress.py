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

    def test_fresh_step_on_last_poll_counts(self):
        self.observe(0, 'boot')
        self.assertEqual(self.observe(590, 'boot'), 10)
        self.assertEqual(self.observe(600, 'ready'), 600)

    def test_only_growth_above_high_water_counts_before_sign_in(self):
        disk = self.storage/'guest.img'
        disk.write_bytes(b'a' * 1048576)
        self.observe(0, 'setup')
        disk.write_bytes(b'b' * 1024)
        self.assertEqual(self.observe(250, 'setup'), 350)
        disk.write_bytes(b'c' * 1048576)
        self.assertEqual(self.observe(300, 'setup'), 300)
        disk.write_bytes(b'd' * 2097152)
        self.assertEqual(self.observe(500, 'setup'), 600)
        (self.report/'environment.json').write_text('{}')
        self.observe(550, 'setup')
        disk.write_bytes(b'e' * 3145728)
        self.assertEqual(self.observe(600, 'setup'), 550)

    def test_small_host_metadata_writes_do_not_disguise_a_stall(self):
        metadata = self.storage/'setup.log'
        self.observe(0, 'setup')
        for now in range(60, 600, 60):
            with metadata.open('ab') as f:
                f.write(b'x' * 4096)
            self.assertEqual(self.observe(now, 'setup'), 600-now)
        with self.assertRaises(vm.NoProgress):
            self.observe(600, 'setup')

    def test_failed_assertion_before_stall_is_not_retryable(self):
        (self.report/'failure.txt').write_text('launch failed')
        with patch.object(vm, 'run_guest', side_effect=vm.NoProgress('stalled')) as execute:
            with self.assertRaisesRegex(RuntimeError, 'already reported'):
                vm.run_with_retry(self.root, '11', {})
            self.assertEqual(execute.call_count, 1)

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


    def test_diagnostics_keep_their_scope_and_never_override_failures(self):
        (self.report/'environment.json').write_text(json.dumps({
            'architecture': 'AMD64', 'productType': 1, 'session': 1, 'caption': 'Windows 10'
        }))
        (self.report/'completion.json').write_text('{"passed":true}')
        (self.report/'scope.txt').write_text('Diagnostics only', encoding='utf-8-sig')
        with patch.dict(vm.os.environ, GITHUB_RUN_ID='fixture', GITHUB_SHA='test'), \
                patch.object(vm, 'run', return_value=vm.subprocess.CompletedProcess([], 0, '', '')), \
                patch('builtins.print') as output:
            self.storage.rmdir()
            vm.run_guest(self.root, '10', {}, 1)
            output.assert_called_once_with('Windows 10: Diagnostics only', flush=True)
            self.storage.rmdir()
            (self.report/'failure.txt').write_text('failed')
            with self.assertRaisesRegex(RuntimeError, 'did not pass'):
                vm.run_guest(self.root, '10', {}, 1)

    def test_stalled_vm_start_has_same_limit_and_one_retry(self):
        self.storage.rmdir()
        attempts = []

        def docker(args, **options):
            if args[:2] == ['docker', 'run']:
                attempts.append(options['timeout'])
                raise vm.subprocess.TimeoutExpired(args, options['timeout'])
            if args[0] == 'sudo':
                self.storage.rmdir()
            return vm.subprocess.CompletedProcess(args, 0, '', '')

        with patch.dict(vm.os.environ, GITHUB_RUN_ID='fixture', GITHUB_SHA='test'), \
                patch.object(vm, 'run', side_effect=docker):
            with self.assertRaisesRegex(vm.NoProgress, 'starting Windows VM'):
                vm.run_with_retry(self.root, '11', {})
        self.assertEqual(attempts, [600, 600])
        self.assertTrue((self.report/'failed-first-attempt/timeout.txt').exists())

    def test_host_stops_stalled_guest_before_clean_retry(self):
        # The real host polling loop runs on a virtual clock. The guest is
        # alive and screenshots keep arriving without any test progress.
        self.storage.rmdir()
        actions = []

        def docker(args, **options):
            if args[:2] == ['docker', 'run']:
                actions.append(('start', self.now))
                (self.report/'stage.txt').write_text('same screen')
            elif args[:2] == ['docker', 'inspect']:
                (self.report/'last-desktop.png').touch()
            elif args[:2] == ['docker', 'rm']:
                actions.append(('stop', self.now))
            elif args[0] == 'sudo':
                self.assertEqual(args[-1], str(self.storage))
                self.storage.rmdir()
            else:
                self.assertEqual(args[:2], ['docker', 'logs'])
            return vm.subprocess.CompletedProcess(args, 0, stdout='true', stderr='')

        def advance(seconds):
            self.now += seconds

        with patch.dict(vm.os.environ, GITHUB_RUN_ID='fixture', GITHUB_SHA='test'), \
                patch.object(vm, 'run', side_effect=docker), patch.object(vm.time, 'sleep', advance):
            with self.assertRaisesRegex(vm.NoProgress, 'same screen'):
                vm.run_with_retry(self.root, '10', {})
        self.assertEqual(actions, [('start', 0), ('stop', 600), ('start', 600), ('stop', 1200)])
        for attempt in [self.report/'failed-first-attempt', self.report]:
            self.assertIn('same screen', (attempt/'timeout.txt').read_text())
            self.assertTrue((attempt/'last-desktop.png').is_file())


if __name__ == '__main__':
    unittest.main()
