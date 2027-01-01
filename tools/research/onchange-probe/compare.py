import argparse
import json
from pathlib import Path
import re


NATIVE = 'onChange(of:initial:)'
FALLBACK = 'OmniKit.TwoValueOnChange'
COMPAT = 'OmniKit.onChange(overloads)'


def events(trace, implementation):
    if (trace['completed'] is not True or trace['reference'] != implementation
            or trace['schemaVersion'] != 1 or trace['matrixVersion'] != 1):
        raise ValueError('Wrong implementation, incomplete trace or unknown schema')
    result = []
    for case in trace['scenarios']:
        previous = 0
        for step in case['steps']:
            render = step['renderGenerations']
            if step['frames'] < 1 or (render <= previous and step['step'] != 'removed-settled'):
                raise ValueError(f"Missing render: {case['scenario']} {step['step']}")
            if step['step'] in ('ignored-field', 'tracked-field') and step['equalityComparisons'] < 1:
                raise ValueError('Custom equality was not exercised')
            pairs = []
            offsets = []
            for event in step['observations']:
                if not previous < event['render'] <= render:
                    raise ValueError('Callback outside the current render interval')
                pairs.append((event['old'], event['new']))
                # Render pass of each delivery relative to the previous step's
                # renderGeneration: a provider passing every (old, new) pair in
                # the wrong pass must still diverge. Baselines deliver on the
                # first body evaluation of the step, so each offset is 1.
                offsets.append(event['render'] - previous)
            if implementation == COMPAT:
                renders = [event['render'] for event in step['observations']]
                if step.get('zeroArgumentRenders') != renders:
                    raise ValueError(f"Zero-argument callbacks differ: {case['scenario']} {step['step']}")
            previous = render
            result.append((case['scenario'], case['initial'], case['observedKind'],
                           step['step'], pairs, offsets, step.get('weakObjectAlive')))
    return result


PROVIDER = 'ProbeProvider.probeChange'


def check_traces(traces):
    baseline = events(json.loads(Path(__file__).with_name('apple-18.5.json').read_text()), NATIVE)
    for trace, name in traces:
        actual = events(trace, name)
        if len(actual) != 23 or len(actual) != len(baseline):
            raise ValueError(f'{name}: incomplete matrix ({len(actual)} steps)')
        for expected, observed in zip(baseline, actual):
            if expected != observed:
                raise ValueError(f'{name}: expected {expected}, observed {observed}')


def compare(native, fallback, provider=None):
    traces = [(native, NATIVE), (fallback, FALLBACK)]
    if provider is not None:
        traces.append((provider, PROVIDER))
    check_traces(traces)


def check_embedded(trace, pid=None, os_version='16.7.16'):
    host = trace.get('host')
    if not isinstance(host, dict) or host.get('activeKeyWindow') is not True:
        raise ValueError('Expected a visible key window in a foreground scene')
    if type(host.get('importsChecked')) is not int or host['importsChecked'] != 40:
        raise ValueError('Expected all 39 strong imports and static storage')
    recorded = host.get('processID')
    if type(recorded) is not int or recorded < 1 or (pid is not None and recorded != pid):
        raise ValueError(f'Invalid or stale process ID: {recorded!r}')
    version = host.get('osVersion')
    if not isinstance(version, str) or not re.search(
            rf'(?<![\d.]){re.escape(os_version)}(?![\d.])', version):
        raise ValueError(f'Expected iPadOS {os_version}, got {version!r}')
    check_traces([(trace, COMPAT)])


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--embedded', action='store_true', help='Require the embedded app and its foreground checks')
    parser.add_argument('--pid', type=int, help='Live process ID of the embedded client')
    parser.add_argument('--os-version', help='Expected embedded device version (default 16.7.16)')
    parser.add_argument('paths', type=Path, nargs='+')
    args = parser.parse_args()
    if len(args.paths) > 3 or (args.embedded and len(args.paths) != 1):
        parser.error('Supply one client trace, or native and fallback traces with an optional provider trace')
    if not args.embedded and (args.pid is not None or args.os_version is not None):
        parser.error('--pid and --os-version require --embedded')
    traces = [json.loads(path.read_text()) for path in args.paths]
    if any(not isinstance(trace, dict) for trace in traces):
        raise ValueError('Expected JSON trace objects')
    if args.embedded:
        check_embedded(traces[0], args.pid, args.os_version or '16.7.16')
        print(f"PASS: foreground key window, 40 imports, PID {traces[0]['host']['processID']}")
    elif len(traces) == 1:
        check_traces([(traces[0], COMPAT)])
    else:
        compare(*traces)
    print('PASS: 23 steps matched Apple callback pairs and weak lifetime')
