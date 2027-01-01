# Experimental Swift Concurrency compatibility adapters

This arm64 library supplies Swift Concurrency entry points missing on iOS 16,
backed by the iOS 16.5 SDK's `_Concurrency` primitives and runtime symbols:

- `withCheckedContinuation(isolation:function:_:)` and
  `withCheckedThrowingContinuation(isolation:function:_:)`
  (`CheckedContinuation.swift`, `CheckedThrowingContinuation.swift`)
- `AsyncStream.makeStream`, `AsyncThrowingStream.makeStream`, and
  `AsyncStream.Iterator.next(isolation:)` /
  `AsyncThrowingStream.Iterator.next(isolation:)` (`Stream.swift`)
- `withTaskGroup(of:returning:isolation:body:)`,
  `withThrowingTaskGroup(of:returning:isolation:body:)`, `TaskGroup.next`,
  `TaskGroup.waitForAll`, `TaskGroup.Iterator.next`,
  `ThrowingTaskGroup.next`, and `ThrowingTaskGroup.Iterator.next`
  (`TaskGroup.swift`)
- `withTaskCancellationHandler(operation:onCancel:isolation:)`
  (`TaskCancellationHandler.swift`)
- `GlobalActor.assertIsolated(_:file:line:)` (`GlobalActorIsolation.swift`)
- `Task.startOnMainActor(priority:operation:)` for `Failure == Never` and
  `Failure == any Error` (`TaskStartOnMainActor.swift`)
- `withDiscardingTaskGroup(returning:isolation:body:)`,
  `withThrowingDiscardingTaskGroup(returning:isolation:body:)`,
  `DiscardingTaskGroup.{cancelAll(),isCancelled}`, and
  `ThrowingDiscardingTaskGroup.{cancelAll(),isCancelled}`
  (`DiscardingTaskGroup.swift`)
- `UnownedJob.init(_: consuming ExecutorJob)`,
  `UnownedJob.init(_: consuming Job)`, and `ExecutorJob.init(_: UnownedJob)`
  (`ExecutorJob.swift`, single-pointer identity casts)
- `TaskExecutor` protocol descriptors / `asUnownedTaskExecutor()` and
  `withTaskExecutorPreference(_:isolation:operation:)` (`TaskExecutor.swift`)
- `swift_job_run_on_task_executor` (`JobRuntime.c`, forwarding to iOS 16
  `swift_job_run`)

Build on Linux with the Theos iOS 16.5 SDK, Swift 6, and the SwiftPM Darwin
SDK bundle. Set `OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1` and
`OMNIKIT_EXPERIMENTAL_CONCURRENCY=1` when running `make package`.
`OMNIKIT_DARWIN_BUNDLE` and `OMNIKIT_SWIFT6` can override the default tools.

Clients must explicitly link `libOmniKitConcurrency.dylib`. It is absent from
ordinary and early-launch packages. `DiscardingTaskGroup` is backed by iOS 16
`TaskGroup<Void>` (child results are drained on `waitForAll` rather than
incrementally discarded by the runtime). `withTaskExecutorPreference` runs
`operation` on the caller's `isolation` without switching task executors (iOS
16 `AsyncTask` has no task-executor preference slot). Conforming a client type
directly to iOS 18's `Executor` / `TaskExecutor` also references
`Executor.enqueue(Job)` / `Executor.enqueue(ExecutorJob)` `Tq` descriptors;
synthetic out-of-band descriptors trigger `libswiftCore`'s
`generic witness table ... contains out-of-bounds requirement descriptor`
abort on `iPad6,4` and are intentionally excluded. Typed-throws
`AsyncIteratorProtocol.next(isolation:)` and arm64e remain outside this
adapter's current scope.

```sh
THEOS=/path/to/theos bash tests/concurrency/test-packaged-device.sh /path/to/experimental.deb root@192.168.0.190
```

Package `0.0.1-69+debug` passed on `iPad6,4` (`iPadOS 16.7.16`) with all 50
exports in `exports.txt` verified against iOS 16.5 `libswiftCore` and
`libswift_Concurrency`:

```text
CHECKED_CONTINUATION_PASS immediate=42 actor=1,2
STREAM_PASS dropped=1 sum=42 finish=nil
THROWING_STREAM_PASS value=held error=7 finish=nil
GROUP_PASS sum=42 drained=true childError=9
THROWING_CONTINUATION_PASS value=17 error=2
CANCELLATION_PASS pending=1 active=1
START_ON_MAIN_ACTOR_PASS plain=21 throwing=42
DISCARDING_GROUP_PASS result=77 cancelled=true error=5
TASK_EXECUTOR_PASS pref=99 error=3 jobRoundTrip=ok
CONCURRENCY_COMPLETE
```
