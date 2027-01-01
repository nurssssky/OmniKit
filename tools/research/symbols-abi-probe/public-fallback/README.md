# Owned-client public SF Symbols fallback

This standalone research fixture is an intentionally **source-level** iOS 16
fallback for an app whose developer owns and builds its source. It is not a
`Symbols.framework` replacement, Swift ABI adapter, package, application hook,
loader fix, or implementation of Apple's exact animation curves. It uses no
private framework or install name and has no interaction with the existing
experimental Symbols or SwiftUI libraries.

## What is implemented

- `SymbolFallbackPlan.h/.c`: deterministic elapsed-time sampling. Pulse changes
  opacity; bounce changes whole-image scale; replace crossfades outgoing and
  incoming images. Speed affects per-cycle time. Repeat counts can be finite
  or continuous (except replacement). Completion returns the current image to
  opacity and scale 1, and the previous image to opacity 0. Reduce Motion
  immediately settles and finishes the effect.
- `OwnedSymbolViewController.h/.m`: optional UIKit fixture. It displays the
  runtime-provided `bell` and `bell.fill` system symbols, animating the view's
  `alpha` and transform using a `CADisplayLink` on the main run loop. No symbol
  artwork is copied. Stop, disappearance and Reduce Motion clear the loop.
- `test-plan.c` and `test-plan.sh`: portable C tests for numerical behavior.

The local speed range 0.1–8.0 and base durations (pulse 0.7 seconds, scale
bounce 0.5 seconds, replace 0.25 seconds) are own design choices, not assertions
about Apple timings. The implementation lacks per-layer playback, system
selection of automatic effects, and Magic Replace's shape morphing. For apps
that need variable color, a distinct iOS 16 public API is
`UIImage(systemName:variableValue:configuration:)`; it supports only symbols
with variable-value rendering. This fixture does not attempt to simulate exact
variable-color effect behavior.

## Run the portable contract tests

From the repository root:

```sh
sh tools/research/symbols-abi-probe/public-fallback/test-plan.sh
```

This builds and tests the planner with a host C11 compiler and math library. It
never uses an attached device and does not change installed packages. A passing
result checks output values, not UIKit rendering or Apple's implementation.

## Optional owned visual client

In a normal Xcode UIKit application whose source you control, target iOS 16,
add `SymbolFallbackPlan.h/.c` and `OwnedSymbolViewController.h/.m` to the app
source target, and use `OMKOwnedSymbolViewController` as a root or presented
controller. Build and run using Apple's normal app development/simulator
workflow. Run the following acceptance checks on both iOS 16 and iOS 17+:

1. Tap **Pulse continuously**: the live bell image repeatedly dims and restores;
   tap **Stop** and verify full opacity and no continuing effect.
2. Tap **Bounce twice**: scale increases twice and then settles at its original
   size. The button intentionally uses speed 1.5.
3. Tap **Replace with crossfade**: two bell variants alternate with a visible
   crossfade, ending with only the new image visible. Repeat promptly to check
   that an interrupted effect does not leave an outgoing image behind.
4. Enable Reduce Motion. Each effect must settle immediately, and replacing
   shows the new image without animation. A dismissed controller stops updates.

The UI layer has **not** been built or run in the current headless Linux
workspace (no Xcode, Apple SDK or UIKit). The host contract result is therefore
separate from pending UI validation.

## Public API basis

Apple introduced the Symbols effect APIs in iOS 17 and macOS Sonoma:
[Animate symbols in your app, WWDC23](https://developer.apple.com/videos/play/wwdc2023/10258/).
The older platforms already provide system-symbol image display; for example
[configuring and displaying symbol images](https://developer.apple.com/documentation/uikit/configuring-and-displaying-symbol-images-in-your-ui),
[variable-value UIImage initializer](https://developer.apple.com/documentation/uikit/uiimage/init(systemname:variablevalue:configuration:)),
and [SwiftUI contentTransition](https://developer.apple.com/documentation/swiftui/view/contenttransition(_:)).
An owned source-level modern implementation may use `if #available(iOS 17, *)`
to choose the real symbol effects and this separate approximation on iOS 16;
never add a required newer system framework dependency to an older target.
