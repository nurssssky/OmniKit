# Owner-only ordinary native loader diagnostic calibrator

A standalone research control for ordinary loader diagnostics using only an
owner-authored executable and uniquely named owner-authored dylibs. It is not
a production adapter, package dependency, system identity, application
modification, interception, injection, loader override, or security/signing
mechanism. It identifies no third-party app's failure and does not repair one.
Nothing in the normal build or package imports these files.

## Controlled ordinary linker contract

The client links once against the correct own provider, with ordinary install
identity `@rpath/libOmniKitOwnerLoaderCalibrator_7cb3a1de.dylib` and two
relative search paths in declared order: `@executable_path/primary`, then
`@executable_path/fallback`. Its required function has a strong non-lazy data
pointer checked in the actual bind table. Constructor and main both call it
and require 7321. Correct and incompatible providers are separately compiled
from source; no binary editing or platform library identity is used. Only
the ordinary system C runtime dependency is needed.

Each generated scenario has byte-identical unsigned client bytes and fresh
private primary/fallback folders. Only the presence/version of this uniquely
named owned library differs.

| Scenario | Primary | Fallback | Calibrated result |
| --- | --- | --- | --- |
| good-primary | correct | absent | constructor then main positive markers, exit zero |
| missing-image | absent | absent | ordinary `Library not loaded` for exact own install identity, missing-file reason, nonzero |
| good-fallback | absent | correct | constructor then main positive markers, exit zero |
| missing-export | incompatible own provider | correct | ordinary `Symbol not found` for exact own required function and expected own provider, nonzero |

Optional `--include-missing-export-only` makes one additional separate case
with incompatible own primary and absent fallback from the same artifacts;
use only if a future runtime unexpectedly reports positive in missing-export.
Such a positive result is an unexpected observation, **not** accepted by the
calibrated expected result check. The optional negative control is not needed
when the original four cases match.

## Host build / classifier

An authorized legacy iOS16.5 SDK and compatible ARM64 compiler/linker under
THEOS are required, plus host `llvm-nm` and `llvm-objdump`. From this directory:

```sh
python3 -m unittest discover -s . -p 'test_*.py'
THEOS=/authorized/legacy/toolchain bash build-owned-loader-calibrator.sh /private/unused/output
```

The builder requires an unused private directory **outside** this checkout;
it outputs only own unsigned artifacts and host linker evidence there. It
checks same unique install identity, exact export lists, own required import
as a strong non-lazy data pointer in a two-level executable, dependency lists,
relative search order, equal client bytes, and source/artifact SHA-256. Theos's
host compiler support-library environment is for the build tools only; no
target executable is launched by this script. No SDK, generated binary, log,
credential, or device-specific file belongs in the repository. The successful
host-link marker explicitly says `runtime=not-run`.

The observation verifier is a read-only text classifier of explicitly supplied
own fixture stdout/stderr and the actual exit status. It never launches a
process or accesses any device. For a captured own fixture observation:

```sh
python3 verify_runtime_observation.py good-primary /private/own-stdout /private/own-stderr 0
```

Positive stdout must contain exactly the constructor then main marker, zero
exit and empty stderr. Negative output must name the exact owned missing image
and missing-file reason, or exact required symbol and expected own provider;
nonzero status with no positive marker. Code-signing, invalid object, unrelated,
permission or ambiguous diagnostics are unclassified, not a calibration PASS.
The Python unittest uses invented diagnostic strings only; it is not native
execution evidence. No automatic device runner or signing procedure is included.

## Verification status

A historical owner-authorized iPad execution of the original source-linked
ordinary fixtures verified all four calibrated outcomes above: both positives,
exact own missing-image, and exact own missing-symbol even with correct fallback.
This was a separate controlled native run; no device logs or signatures are
included. The optional fifth case is not claimed as executed. Current host
classifier tests and the source/build recipe do not recreate or claim a fresh
native result; a new ARM64 build needs the authorized SDK/toolchain, and any
new runtime result needs separate authorized owner execution. No inference
about arbitrary app compatibility, system libraries or loader modifications.
