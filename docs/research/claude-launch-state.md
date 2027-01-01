# Claude launch state

Проверка 2026-12-31 — [SpringBoard запускает отдельный процесс, который завершается при загрузке Symbols](device/claude-background-launch-2026-12-31.md#springboard-and-direct-launch-comparison). Ниже сохранена история предыдущих сбоев.

Перенесено из корневого `CONTINUE.md` для соблюдения `tests/repository/check_layout.py`.

Состояние на 2026-12-21 (включая `6dee37f`, `f305450`, `f70716c`). Эксперимент:
запуск Claude на iPad6,4 / iPadOS 16.7.16 через launchpatch-цепочку и самодельные
Swift-карриеры (`/var/jb/tmp/np/*.dylib`). Подробности — в `docs/research/device/`.

## Что уже работает

- dyld, `libobjc` map_images, `+initialize`, загрузка бандла SnowBoard, GCD-потоки.
- `libCore.dylib`: реальные тела metadata-точек входа, `swift_conformsToProtocol2`,
  `swift_getOpaqueTypeConformance2`, `swift_getOpaqueTypeMetadata2`,
  extended function-type metadata, typed-throw hook, 12 Array AnyObject
  специализаций, Never Codable witnesses, `__StaticArrayStorageCN`,
  `String._validate`.
- `libSwiftUIc.dylib`: `LazyState` и `Bindable` metadata настоящие (были zero-stubs).
- base-patch SG_READ_ONLY (фикс SIGBUS в `__objc_protorefs`), TAPI-reexports
  (фикс SIGILL в `bzero`).

## Текущая точка отказа

1. До `6dee37f` — `docs/research/device/claude-slowalloc-trap-2026-12-21.md`:

```
swift_slowAlloc.cold.1  <- trap "Could not allocate memory"
  swift_slowAlloc
  MetadataAllocator::Allocate
  _getWitnessTable
  TargetProtocolConformanceDescriptor::getWitnessTable
  swift_conformsToProtocolMaybeInstantiateSuperclasses
  swift_conformsToProtocol
  Claude+0x4bf28
```

Плюс до этого на главном потоке: `swift_getAssociatedTypeWitnessSlowImpl ->
swift::fatalError` из настоящего `SwiftUI+0x24700`.

Оба — нехватка Swift-6-конформансов SwiftUI-протоколов, которые iOS 16.7
runtime не может построить.

2. В `6dee37f` добавлены черновые пустые объявления 9 SwiftUI-протоколов в
   `tools/research/ordinal-patch-probe/swiftui-extras/Protocols.swift`; по
   сообщению коммита краш сместился на `diagnostic fatalError out-of-bounds
   requirement descriptor` (отдельный device `.ips` отчёт ещё не добавлен).
   В `f305450`/`f70716c` в `.github/workflows/symbols.yml` добавлен ручной job
   `sdk_interfaces` для выгрузки iOS 18.5 `.swiftinterface` файлов
   (`SwiftUI`, `Swift`, `Foundation`, `UIKit`).

3. Гигиена и прогресс 2026-12-30:
   - `tools/research/theos-setup/setup-theos.sh` — идемпотентная установка
     Theos + `iPhoneOS16.5.sdk` (`--sdk-from`) + Swift 5.8 + Arch Linux
     `compat/libncurses.so.6`.
   - `swiftui-extras/Protocols.swift` — все 9 протоколов + `ShapeView` привязаны
     к настоящим дескрипторам iOS 16 (`EnvironmentKey`, `Animatable`, `View`,
     `Text`, `Never: View`, `UIKit.UIMutableTraits`).
   - `swiftui-extras/Types.swift` — 51 номинальный тип (`LazyState.Storage`,
     `Text.LayoutKey.AnchoredLayout` и др.).
   - `swiftui-extras/Modifiers.swift` — no-op `View` / `Transition` /
     `VisualEffect` / `PresentationSizing` / `MatchedTransitionSourceConfiguration`
     extensions, включая `View.environment(_:)` для `Observation.Observable`
     (реэкспорт из `liblibObservationc.dylib`).
   - Итог в `libSwiftUIc.dylib`: **210 реальных экспортов** (было 2).
   - **Исчезли**: все 3 ObjC duplicate-class warning (убраны дубли
     `libOmniKitStaticArrays.dylib` и `libswiftObservation.dylib` из
     `DYLD_INSERT_LIBRARIES`), `out-of-bounds` на `UITraitBridgedEnvironmentKey`
     и `failed to demangle witness for associated type 'Body' in conformance
     'ClaudeScene: Scene'`.
   - **Текущая точка отказа (обновлено 2026-12-30, позднее):**
     - `libCore.dylib`: исправлен `swiftself` (`x20`) во всех 12 специализациях `Array`/`ContiguousArray`.
     - `libConc.dylib`: убрано затенение 31 реальной функции `libswift_Concurrency.tbd`, добавлены `AsyncStream.makeStream`, `AsyncThrowingStream.makeStream`, `next(isolation:)`.
     - `liblibSynchronizationc.dylib`: реэкспорт реального `/var/jb/Library/OmniKit/libswiftSynchronization.dylib`.
     - `liblib_errnoc.dylib`, `liblib_signalc.dylib`, `liblib_stdioc.dylib`: чистые реэкспорты `libswiftDarwin.tbd`.
     - `libNetworkc.dylib`: реэкспорт `libswiftNetwork.tbd` (49/54 символов стали реальными).
     - `liblib_StringProcessingc.dylib`: реализован `_RegexFactory.ignoreCapturesInTypedOutput`.
     - `liblibDispatchc.dylib`: реализованы `OS_dispatch_queue_serial.init`, `AttributesVMa`/`VMn`/`SetAlgebra` (`Mc`), `asUnownedSerialExecutor`.
     - `libFixTq.dylib`: constructor-фильтр `__TEXT,__swift5_proto`, обнуляющий 230 out-of-bounds iOS 17 `Tq` записей.
     - `libUIKitCompat.dylib`: категория `UITraitCollection (OmniKitCompat)` для `traitCollectionWithTraits:` и `traitCollectionByModifyingTraits:`.
     - `excdbg`: arm64 Mach exception-port отладчик (`tools/research/ordinal-patch-probe/excdbg.c`, коммит `08abd52`) с резолвом образов из dyld shared cache (`TASK_DYLD_INFO`), дампом регистров/памяти и frame-pointer backtrace.
     - `launchpatch.c`: добавлен динамический сброс `SG_READ_ONLY` у `__DATA_CONST` через `OMNIKIT_CLEAR_DATA_CONST_RO=1` (коммит `997f19b`) и исправлен формат `printf` (`e2938c7`).
     - **Текущий краш (обновлено, снят `excdbg_v2` по Wi-Fi `root@192.168.0.190`):**
       - `EXC type=10 code_cnt=2 code0=0xa100002 code1=0x...`
       - **Причина локализована и доказана экспериментально:** трамплин `libConc.dylib + 0x4840` (`_$sScI4next9isolation7ElementQzSgScA_pSgYi_tYa7FailureQzYKFTj`) переходит в `libswift_Concurrency.dylib + 0x218d4` (`x16`), где выполняются:
         `ldr x8, [x2, #0x10]; ldp w9, w0, [x8]; sxtw x9, w9; add x1, x9, x8; ... br x3`.
       - Перестановка `x1`/`x2` (`mov x1, x4; mov x2, x3`) напрямую поменяла `x1` и `x2` в дампе; у переданной witness table `[x2 + 0x10]` лежит `Struct` metadata (`flags=0x200`), а не `Tu`, поэтому `pc = [x2+0x10] + 0x200` (адрес в куче).
       - Проверка немедленного async-возврата из `libConc.dylib + 0x4840`:
         - с `ldr x22, [x22, #0]` (`task-791`) → `freed pointer was not the last allocation` в `Claude + 0x18ab850`;
         - без `ldr x22, [x22, #0]` (`task-782`, `x22 = child_ctx`) → `swift_task_dealloc` проходит чисто, выполнение продвигается до `libswift_Concurrency.dylib + 0x2dcbc` → `libobjc.A.dylib + 0x50fc` (`x19 = 0`, `x0 = 0`, т.к. `Optional<Element>.none` не записан в `x0`).
       - Также по `mem[x0]` подтверждено, что Claude доходит до инициализации телеметрии (`"iPad6,4","memory_size":2066612224,...`, `KSMachineContext.c`).
       - По дескрипторам в `excdbg` (`2fe87dd`) идентифицирован конкретный тип: **`AsyncMapSequence.Iterator`** (`desc = 0x19f8fb790`, parent `desc = 0x19f8fb734`).
       - В iOS 16.5 `libswift_Concurrency.tbd` присутствуют настоящие `_$ss16AsyncMapSequenceV8IteratorV4nextq_SgyYaKF` / `Tu` и `_$sScI4next7ElementQzSgyYaKFTj`.
       - Дизассемблирование `tools/research/ordinal-patch-probe/conc-extras/next_isolation.swift` (`6c92f8c`, Swift 5.8) подтвердило, что `_$sScI4next7ElementQzSgyYaKFTj` ожидает `x1 = Self metadata`, `x2 = PWT` (`AsyncIteratorProtocol`), `x20 = inout self`, а в `task-831` у переданной witness table `x3` по смещению `[x3 + 0x10]` лежит `Struct` metadata (`desc = 0x19f8fc880`), а не `Tu` (при этом `x3` совпадает с полем `x4 + 0x20`, т.е. это generic-requirement PWT базовой последовательности внутри `AsyncMapSequence.Iterator`, а не witness table самого `AsyncMapSequence.Iterator: AsyncIteratorProtocol`; нужен `swift_conformsToProtocol(x4, &_$sScIMp)`).

## Что дальше (по порядку)

1. **Забрать артефакт `sdk-interfaces`** (iOS 18.5 `.swiftinterface`) и заполнить
   `Protocols.swift` точными наследованиями/требованиями/associated constraints
   (плюс добавить `ShapeView`), не угадывая порядок дескрипторов.
2. **Разобрать `Claude+0x4bf28`** — какой протокол запрашивается и для какого
   типа. Это реальный вход в проблему; без него любые правки — догадки.
3. **Найти вызовы `swift_getAssociatedTypeWitness` из настоящих кадров SwiftUI**
   (imageIndex 68 в crash-репорте) и выписать, какие associated type'ы
   отсутствуют.
4. **Реализовать недостающие SwiftUI-конформансы/witness tables** в карриере
   (`tools/research/ordinal-patch-probe/swiftui-extras/`), начиная с тех, что
   вызываются из выживших кадров SwiftUI.
5. **Убрать дубли классов** (benign, но должно быть чисто):
   `_TtCs20__StaticArrayStorage` (libCore.dylib vs libOmniKitStaticArrays.dylib),
   `ObservationRegistrar.ValueObservationStorage` (obs-real.dylib vs ...).
   Либо не вставлять пакетированные адаптеры, либо убрать дубли из карриеров.
6. После каждого изменения — пересобрать карриер, залить в `/var/jb/tmp/np/`,
   перезапустить цепочку, записать `.forced-by-frida` отчёт в `docs/research/device/`.

## Полезные артефакты

- `docs/research/device/claude-swiftui-extras-2026-12-20.md` — предыдущий разбор.
- `docs/research/device/claude-lazy-state-carrier-2026-12-20.md` — как собран
  текущий `libSwiftUIc.dylib`.
- `tools/research/ordinal-patch-probe/swiftui-extras/build-carrier.sh` — сборка
  карриера (`--push`).
- `tools/research/theos-setup/setup-theos.sh` — воспроизводимая установка Theos,
  iPhoneOS 16.5 SDK и Swift 5.8 (как в `.github/workflows/symbols.yml`).
- На устройстве: `/var/jb/tmp/np/libSwiftUIc.dylib.bak-frida` — исходный
  карриер (md5 `0832a7aefa7eb9320bdabbf87d56a3f1`), можно пересобрать через
  `auto-carriers.py build /System/Library/Frameworks/SwiftUI.framework/SwiftUI`.
- `/var/containers` и `/var/jb/Library` не модифицировались.
