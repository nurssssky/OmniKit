import json
from pathlib import Path
import unittest
from copy import deepcopy

from compare import check_embedded, check_traces, compare, COMPAT, FALLBACK, PROVIDER


class ComparisonTests(unittest.TestCase):
    def compat_trace(self):
        trace = json.loads(Path(__file__).with_name('apple-18.5.json').read_text())
        trace['reference'] = COMPAT
        for case in trace['scenarios']:
            for step in case['steps']:
                step['zeroArgumentRenders'] = [entry['render'] for entry in step['observations']]
        return trace

    def test_embedded_requires_the_foreground_run_and_all_imports(self):
        trace = self.compat_trace()
        host = dict(activeKeyWindow=True, importsChecked=40, processID=123,
                    osVersion='Version 16.7.16 (Build 20H392)')
        check_embedded(dict(trace, host=host), 123)
        for field, invalid in (
                ('activeKeyWindow', False), ('activeKeyWindow', 1),
                ('importsChecked', 39), ('importsChecked', 40.0),
                ('processID', 122), ('processID', 0), ('processID', True),
                ('osVersion', '16.7.160'), ('osVersion', '116.7.16'), ('osVersion', None)):
            with self.subTest(field=field, invalid=invalid), self.assertRaises(ValueError):
                check_embedded(dict(trace, host={**host, field: invalid}), 123)
        with self.assertRaises(ValueError):
            check_embedded(trace)
        with self.assertRaises(ValueError):
            check_embedded(dict(trace, host=host, completed=False))

    def test_both_overloads_deliver_in_the_same_render(self):
        trace = self.compat_trace()
        check_traces([(trace, COMPAT)])
        for renders in ([], [999], [1, 1], None):
            with self.subTest(renders=renders):
                broken = deepcopy(trace)
                broken['scenarios'][1]['steps'][0]['zeroArgumentRenders'] = renders
                with self.assertRaisesRegex(ValueError, 'Zero-argument'):
                    check_traces([(broken, COMPAT)])

    def test_separate_provider(self):
        native = json.loads(Path(__file__).with_name('apple-18.5.json').read_text())
        fallback = dict(native, reference=FALLBACK)
        provider = dict(native, reference='ProbeProvider.probeChange')
        compare(native, fallback, provider)
        for invalid in (fallback, native, dict(provider, completed=False)):
            with self.assertRaises(ValueError):
                compare(native, fallback, invalid)

    def test_trace_contract(self):
        native = json.loads(Path(__file__).with_name('apple-18.5.json').read_text())
        control = dict(native, reference=FALLBACK)
        compare(native, control)
        for path, replacement in [
            (('completed',), False),
            (('reference',), native['reference']),
            (('scenarios',), native['scenarios'][:-1]),
            (('scenarios', 4, 'steps', 1, 'equalityComparisons'), 0),
            (('scenarios', 4, 'steps', 2, 'observations', 0, 'old'), 'stale'),
            (('scenarios', 5, 'steps', 1, 'renderGenerations'), 1),
            (('scenarios', 6, 'steps', 2, 'weakObjectAlive'), True),
            (('scenarios', 1, 'steps', 1, 'observations', 0, 'render'), 1),
        ]:
            with self.subTest(path=path):
                trace = deepcopy(control)
                parent = trace
                for key in path[:-1]:
                    parent = parent[key]
                parent[path[-1]] = replacement
                with self.assertRaises(ValueError):
                    compare(native, trace)

    def test_render_offset_evidence(self):
        native = json.loads(Path(__file__).with_name('apple-18.5.json').read_text())
        fallback = dict(native, reference=FALLBACK)
        provider = deepcopy(dict(native, reference=PROVIDER))

        def provider_with(changes):
            trace = deepcopy(provider)
            for path, value in changes:
                parent = trace
                for key in path[:-1]:
                    parent = parent[key]
                parent[path[-1]] = value
            return trace

        # One observation delivered one render pass later within its step. The
        # step is widened so the callback stays inside the interval, and the
        # pairs are unchanged: only the render offset (1 -> 2) can catch it.
        with self.subTest(case='observation one pass later, still inside interval'):
            with self.assertRaises(ValueError):
                compare(native, fallback, provider_with([
                    (('scenarios', 2, 'steps', 1, 'observations', 0, 'render'), 3),
                    (('scenarios', 2, 'steps', 1, 'renderGenerations'), 3),
                ]))

        # A step's renderGenerations widened so its callback lands in a later
        # render pass: the ordered offsets shift (1 -> 3) with identical pairs.
        with self.subTest(case='renderGenerations change shifts offsets'):
            with self.assertRaises(ValueError):
                compare(native, fallback, provider_with([
                    (('scenarios', 3, 'steps', 2, 'renderGenerations'), 5),
                    (('scenarios', 3, 'steps', 2, 'observations', 0, 'render'), 5),
                ]))

        # Control: an unmodified provider trace still matches the baseline.
        compare(native, fallback, provider)
