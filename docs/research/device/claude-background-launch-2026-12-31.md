# Claude 1.261204.19 on iPadOS 16.7.16

The iPad6,4 research launch reached UIKit's launch completion twice. The
main queue reported background state and zero connected scenes two seconds
after loading the observer. No scene connection or activation was observed.
Opening `com.anthropic.claude` via `uiopen` during the second run did not
produce either notification in the observed process. The test used a
directly spawned process. A visible launch through SpringBoard remains
unverified.

## Call sites

The unmodified research carriers failed in different orders across runs.
The arm64 branch immediately before each return address identified a stub
in the executable's indirect symbol table. The shared zero slots alone
could not identify the imports.

| Return offset | Stub offset | Previous target | Import |
| --- | --- | --- | --- |
| 0x127dc0 | 0x373edb0 | libFdn + 0x4000 | URLComponents.init(string:encodingInvalidCharacters:) |
| 0x3145f34 | 0x374f310 | libCore + 0x99e0 | swift_coroFrameAlloc |

The URL call passed true. The frame request was 40 bytes. A separate
instrumented run emitted success markers from both bodies without logging
input strings. A standalone client passed six URL cases. The adapter can
reject valid URLs that iOS 16 rewrites. The allocator follows the local
Swift 6.4 Linux runtime's one-byte minimum for malloc.

## Configuration

The existing excdbg_v2 setup used the device's pairs.txt with two temporary
substitutions, libFdn.dylib to libURL.dylib and libCore.dylib to libCor2.dylib.
The latter was the output of core-extras/build-combined.sh. The original
carriers and pairs.txt were preserved. Additional libraries were libFixTq,
libFixTq2, libUIKitCompat, libAVAudioCompat and the LaunchLifecycle observer.
The observer produced the following output in both runs.

```text
LIFECYCLE UIApplicationDidFinishLaunchingNotification
LIFECYCLE state=2 scenes=0
```

The normal OmniKit 0.0.1-1+debug package was built separately and was not
installed. These results apply only to the research process. They do not
establish normal package launch, foreground operation or widget support.

## Foreground request on 2026-12-31

The installed package was 0.0.1-23+debug. Launch Services registered
com.anthropic.claude as a user application. Its manifest supports multiple
scenes. In a separate test the main queue requested a new scene once after
UIKit reported launch completion. FrontBoard declined the request under
both root and mobile. The mobile run with the extended observer reported

```text
LIFECYCLE UIApplicationDidFinishLaunchingNotification
LIFECYCLE requesting scene uid=501
LIFECYCLE rejected domain=FBSWorkspaceErrorDomain code=2
LIFECYCLE state=2 scenes=0 active=0 visibleKeyWindows=0
```

The localized error stated that the host declined to create a scene.
Opening the registered claude:// URL did not activate this process. A
separate standalone FrontBoard client received FBSOpenApplicationErrorDomain
code 3 for lack of valid user activity. That result belongs to the standalone
client. It does not explain the failure of a launch from the home screen.
No new Claude crash report was available after the uiopen tests. System
launch logs for a normal icon tap are still needed.

## SpringBoard and direct launch comparison

The USB system log on 2026-12-31 identified two distinct processes. On
iPadOS 16.7.16 with OmniKit 0.0.1-23+debug, directly spawned Claude PID
3020 completed UIKit launch as mobile. FrontBoard declined its scene
request at 13:02:32 local time with FBSWorkspaceErrorDomain code 2.
At 13:02:50 a separate uiopen request started PID 3035. RunningBoard
reported termination (6, 1, 6), and ReportCrash recorded the missing
image /System/Library/Frameworks/Symbols.framework/Symbols. PID 3020
remained stopped in the background. PID 3014 had failed on the same
image earlier. The two failures occur at different launch stages.
A physical icon tap was not observed.

Three disposable clients built with the [binding control](../../../tools/research/binding-gate/build_claude_client.py)
ran as mobile with the installed experimental adapters. The input came
from the main executable's arm64 symbol listing. Eight weak Observations
imports were excluded. The 16 Symbols names matched the existing fixture.

| Client | Observed provider or failure |
| --- | --- |
| Six libraries, 39 strong imports | 16 Symbols, 9 Observation, 8 Synchronization, 6 re-exported by Swift Darwin |
| Same imports plus static storage bound to SwiftCore | dyld could not find _$ss20__StaticArrayStorageCN in system libswiftCore |
| Identical storage object linked to the adapter | All 39 plus libOmniKitStaticArrays for storage |

The static array adapter was present in both storage tests. Only the
link-time provider changed. These controls check addresses, not behavior.
They do not establish which failure would follow Symbols in a real
SpringBoard launch. The installed application was left unchanged.
