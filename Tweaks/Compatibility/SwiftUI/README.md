# SwiftUI compatibility adapters

This experimental arm64 library provides SwiftUI compatibility entry points
missing on iOS 16. The following list is a historical overview; consult the
current implementation and test fixture before relying on its individual
fallback descriptions.

## Verification status (2027-01-01)

Package `0.0.1-133+debug` built with the experimental compatibility and UIKit
flags. The extracted SwiftUI provider contains exactly 1,506 declared exports;
all 34 previously missing strong text-rendering names from the historical
Claude survey are present. This is name-level coverage, not verification of
modern SDK ABI, rendering behavior, native two-level binding or app launch.
See `docs/research/adapter-catalog.json` for the frozen evidence.
The independently rebuilt cloud package `0.0.1-1+debug` (counter restarted)
with the character-index fix and invalidatable content has exactly 1,509
exports in both the extracted symbol table and export trie. Historical
strong survey matching is 583/627 (44 remain); the SDK/client and device
runtime gates still apply. The cloud counter is not an upgrade version.

The TextRenderer implementation exposes layout, line, run and glyph
collections, custom attributes, measurement and drawing. The focused owned
client exercises real rendering, state, attributes, wrapping and baselines;
its runtime and modern SDK linkage require a subsequent verified device run.

The experimental `View.invalidatableContent(_:)` and
`RedactionReasons.invalidated` bridge uses a compatibility-only marker and
conditional opacity when that marker is the sole redaction reason. Native
placeholder/privacy behavior is preserved; nested opt-in content is styled
once. It does not claim the newer OS's raw marker value, WidgetKit lifecycle,
or ability to undo ancestor opacity for individual descendants. The owned
client tests restoration and untouched siblings; device behavior is unverified.

## Historical adapter overview

- `ContentTransition.symbolEffect` (`SymbolContentTransition.swift`): automatic
  effects degrade to `.identity` and all others to `.opacity` because SwiftUI
  16 cannot express symbol timing or layer options. Adoption is opt-in through
  `OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1` for the separate library or
  `OMNIKIT_DIRECT_TEST=1` for the same-module test, where the `Symbols` import
  is skipped. See the [direct test](../../../tools/research/symbols-abi-probe/direct/README.md).
- `View.onChange(of:initial:_:)` (`OnChange.swift`): both two-value and
  zero-value overloads backed by `Combine.Just` and per-modifier history.
- `WindowGroup.init(id:title:lazyContent:)` (`WindowGroupContent.swift`):
  forwards to the corresponding iOS 16 `WindowGroup` initializers.
- `ToolbarItemPlacement.topBarLeading` and `topBarTrailing`
  (`ToolbarPlacement.swift`): forwards to `.navigationBarLeading` and
  `.navigationBarTrailing`.
- `Path.union(_:eoFill:)` and `Path.subtracting(_:eoFill:)`
  (`PathOperations.swift`): delegates to iOS 16 `CGPath.__union(other:eoFill:)`
  and `CGPath.__subtracting(other:eoFill:)`.
- `View.navigationDestination(item:destination:)`
  (`NavigationDestinationItem.swift`): bridges optional-item binding to iOS 16
  `navigationDestination(isPresented:destination:)`.
- `View.toolbarBackgroundVisibility(_:for:)`
  (`ToolbarBackgroundVisibility.swift`): applies iOS 16
  `toolbarBackground(_:for:)` for each requested placement (defaulting to
  `.automatic` when none are given).
- `Text.foregroundStyle(_:)` (`TextForegroundStyle.swift`): applies
  `foregroundColor` when given a `Color`; otherwise returns `self`.
- `View.scrollClipDisabled(_:)` (`ScrollClipDisabled.swift`) and
  `View.scrollTargetLayout(isEnabled:)` (`ScrollTargetLayout.swift`):
  no-op fallbacks returning `self` (SwiftUI 16 lacks scroll-clip disabling and
  scroll target layouts).
- `View.scrollPosition(id:anchor:)` (`ScrollPosition.swift`): wraps
  `ScrollViewReader` and scrolls to the bound identifier when it changes.
- `View.onScrollVisibilityChange(threshold:_:)` (`ScrollVisibilityChange.swift`):
  approximates scroll visibility thresholds with `onAppear` / `onDisappear`.
- `View.containerRelativeFrame` (all 3 overloads,
  `ContainerRelativeFrame.swift`): returns `self` because SwiftUI 16 lacks
  enclosing scroll-container frame sizing.
- `ContentTransition.numericText(value:)` (`NumericTextTransition.swift`):
  forwards to iOS 16 `.numericText(countsDown: false)`.
- `UnitCurve` (`UnitCurve.swift`): cubic Bézier curve presets (`linear`,
  `easeIn`, `easeOut`, `easeInOut`) and `value(at:)` via Newton-Raphson with
  bisection fallback.
- `Spring` (`Spring.swift`): `init(duration:bounce:)` computing `mass`,
  `stiffness`, and `damping`.
- `ToolbarTitleDisplayMode` and `View.toolbarTitleDisplayMode(_:)`
  (`ToolbarTitleDisplayMode.swift`): maps to iOS 16
  `navigationBarTitleDisplayMode(_:)`.
- `ToolbarDefaultItemKind` and `View.toolbar(removing:)`
  (`ToolbarDefaultItemKind.swift`): no-op fallback returning `self`.
- `ContentMarginPlacement` and both `View.contentMargins` overloads
  (`ContentMargins.swift`): no-op fallback returning `self`.
- `ContainerBackgroundPlacement` and `View.containerBackground(_:for:)`
  (`ContainerBackground.swift`): maps `.navigation` to iOS 16
  `toolbarBackground(_:for: .navigationBar)` and returns `self` otherwise.
- `AnimationCompletionCriteria` and
  `withAnimation(_:completionCriteria:_:completion:)`
  (`AnimationCompletion.swift`): runs iOS 16 `withAnimation` and dispatches
  `completion` asynchronously on the main queue.
- `SensoryFeedback` (`SensoryFeedback.swift`): value type providing
  `.success`, `.warning`, `.error`, and `.selection`.
- `CoordinateSpaceProtocol` (`CoordinateSpaceProtocol.swift`):
  `LocalCoordinateSpace`, `GlobalCoordinateSpace`, `NamedCoordinateSpace`
  (`.local`, `.global`, `.named(_:)`, `.scrollView`),
  `GeometryProxy.frame(in:)` / `bounds(of:)`, `DragGesture`,
  `SpatialTapGesture`, `View.coordinateSpace(_:)`,
  `View.onTapGesture(count:coordinateSpace:perform:)`, and
  `View.onContinuousHover(coordinateSpace:perform:)` forwarding to iOS 16
  `CoordinateSpace`.
- `ScrollTargetBehavior` (`ScrollTargetBehavior.swift`):
  `PagingScrollTargetBehavior`, `ViewAlignedScrollTargetBehavior`
  (`LimitBehavior`), and `View.scrollTargetBehavior(_:)` returning `self`.
- `ScrollGeometry`, `ScrollPhase`, `View.onScrollPhaseChange(_:)`, and
  `View.onScrollGeometryChange(for:of:action:)` (`ScrollGeometry.swift`):
  value types and no-op modifier fallbacks returning `self`.
- `VisualEffect` (`VisualEffect.swift`): `EmptyVisualEffect` and chained
  `scaleEffect`, `blur`, `offset`, and `opacity` visual-effect descriptors.
- `ScrollPosition` (`ScrollPositionType.swift`): `init(idType:)`,
  `init(idType:edge:)`, `scrollTo(edge:)`, and `View.scrollPosition(_:anchor:)`
  returning `self`.
- `ScrollTransitionPhase`, `ScrollTransitionConfiguration`, and
  `View.scrollTransition(_:axis:transition:)` (`ScrollTransition.swift`):
  value types and fallback modifier returning `self`.
- `Shader`, `ShaderFunction`, `ShaderLibrary`, and
  `View.colorEffect(_:isEnabled:)` (`ShaderFallback.swift`): value types and
  no-op fallback returning `self` (SwiftUI 16 lacks Metal shader modifiers).
- `CustomHoverEffect`, `HighlightHoverEffect`, and
  `View.hoverEffect(_:isEnabled:)` (`HoverEffect.swift`): forwards enabled
  effects to iOS 16 `.hoverEffect(.highlight)`.
- `PlaceholderContentView`, `View.animation(_:body:)`, and
  `View.transaction(_:body:)` (`PlaceholderContentView.swift`): placeholder
  view and fallback modifiers returning `self`.
- `Transition` (`Transition.swift`): `IdentityTransition`,
  `OpacityTransition`, `MoveTransition`, `OffsetTransition`,
  `BlurReplaceTransition`, `combined(with:)`, `animation(_:)`, and
  `AnyTransition.init(_:)` mapped onto iOS 16 `AnyTransition` via
  `_OmniLegacyTransitionConvertible` (without touching `AnyTransitionBox`).
- `Keyframes` (`Keyframes.swift`): `KeyframeTrackContent`, `Keyframes`,
  `LinearKeyframe`, `CubicKeyframe`, `SpringKeyframe`, `KeyframeTrack`,
  `KeyframeTrackContentBuilder`, `KeyframesBuilder`, and
  `View.keyframeAnimator(initialValue:trigger:content:keyframes:)` returning
  `self`.
- `SafeAreaPaddingModifier` (`SafeAreaPaddingModifier.swift`): applies iOS 16
  `padding(insets)` / `padding(edges)`.
- `_ValueTransactionModifier` (`ValueTransactionModifier.swift`): applies
  iOS 16 `transaction(transform)`.
- `StrokeShapeView` and `StrokeBorderShapeView` (`StrokeShapeView.swift`):
  overlays `shape.stroke(...)` / `shape.strokeBorder(...)` over `background`.
- `Double: Animatable` and `CGFloat: Animatable`
  (`AnimatableConformances.swift`).
- `Color.resolve(in:)` (`ColorResolve.swift`): resolves `Color` via
  `UIColor.resolvedColor(with:)` for `environment.colorScheme` into `@frozen`
  `Color.Resolved` linear sRGB floats.
- `LimitedAvailabilityToolbarContent`
  (`LimitedAvailabilityToolbarContent.swift`): `@frozen` wrapper storing
  erased `ToolbarContent` and returning an empty customizable toolbar item.
- `LayoutDirectionBehavior` and `Shape.layoutDirectionBehavior`
  (`LayoutDirectionBehavior.swift`).
- `_GeometryGroupEffect` (`GeometryGroupEffect.swift`).
- `IsSelectionEnabledTraitKey` and `ListSectionSpacingTraitKey`
  (`ListTraitKeys.swift`).
- `TransactionKey` and `Transaction.subscript` (`TransactionKey.swift`):
  returns `K.defaultValue` on get and no-ops on set because iOS 16
  `Transaction.plist` is opaque.
- `UIGestureRecognizerRepresentable`,
  `UIGestureRecognizerRepresentableContext`, and `View.gesture(_:)`
  (`UIGestureRecognizerRepresentable.swift`): protocol/context metadata and
  no-op view modifier returning `self`.
- `Bindable` (`Bindable.swift`): `@dynamicMemberLookup` wrapper producing real
  `Binding` instances from `ReferenceWritableKeyPath` (zero runtime imports
  from `libswiftObservation.dylib`).

Symbol aliases are declared explicitly in `aliases.txt`.

`tests/swiftui/test-packaged-device.sh` checks explicit package export/name
binding and runs the owned client on `iPad6,4` (`iPadOS 16.7.16`) when the
required SDK, compiler and authorized device are available. With
`OMNIKIT_SWIFTUI_LINK_ONLY=1` it performs only host linkage checks, without
SSH; this cannot establish runtime behavior. No third-party app launch or
full iOS 18 ABI equivalence is claimed.
