import SwiftUI

// Host-only context construction: these two internal initializers are
// normally supplied by SwiftUI's scroll machinery, not by an app client.
// This helper creates geometry for the public-client module to consume.
public func makeFactoryContexts(axes: Axis.Set) -> (ScrollTargetBehaviorContext, ScrollTargetBehaviorPropertiesContext) {
    var environment = EnvironmentValues()
    environment.horizontalSizeClass = .compact
    environment.verticalSizeClass = .regular
    let viewport = CGSize(width: 100, height: 100)
    let frames = (0..<10).map { index in CGRect(x: index * 100, y: index * 100, width: 60, height: 60) }
    let context = ScrollTargetBehaviorContext(
        originalTarget: ScrollTarget(rect: CGRect(origin: .zero, size: viewport)),
        velocity: .zero, contentSize: CGSize(width: 1000, height: 1000), containerSize: viewport,
        axes: axes, environment: environment, targets: frames)
    return (context, ScrollTargetBehaviorPropertiesContext(environment: environment, axes: axes))
}
