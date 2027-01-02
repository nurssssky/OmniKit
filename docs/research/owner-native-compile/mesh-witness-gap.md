# MeshGradient direct ShapeStyle witness: measured gap

The compile-only [owner-native CI run 53283667171](https://github.com/nurssssky/OmniKit/actions/runs/53283667171)
at commit `55dec31814190b3bc6e2f3112b935bd5d6549b97` compiled the
source-owned `OwnerMesh` client against official iOS 18.5 and 26.5 SDKs.
Both relocation object import reports contain 22 distinct names with
`12MeshGradient` in the mangling. Of these, 21 are in the current
1,509-name SwiftUI adapter manifest. The same uncovered name occurs on both:

```
_$s7SwiftUI12MeshGradientVAA10ShapeStyleAAWP
```

The existing manifest contains the associated conformance descriptor
`_$s7SwiftUI12MeshGradientVAA10ShapeStyleAAMc`. This is a concrete
client-side import/manifest gap, not evidence that a system library lacks
the witness at runtime. The adapter's current Makefile puts MeshGradient
in the separately named, ABI-renamed provider module; it explicitly uses
the same-module primary-file approach for a different set of known
witnesses.

The independently runnable `tests/swiftui/test-mesh-witness-model-host.sh`
compiles an original minimal protocol and struct with Swift 5.8 Linux.
It reproduces the relevant compiler mechanism: a foreign resilient
conformance emitted the descriptor (Mc) but not a direct witness table
(WP), whereas the primary-file compile against the original own module
emitted both without re-emitting the protocol descriptor. This is a
compiler model, not an iOS SDK or SwiftUI protocol model. It does not
establish the exact legacy MeshGradient object's symbol, method layout,
Mach-O exports, binding, or runtime behavior.

Keep the direct witness unresolved rather than inventing the export.
The actual legacy Swift 5.8/iOS 16.5 provider must be compiled with its
real dependencies and its direct witness verified before changing the
export manifest or package build profile. Modern installed SDKs already
declare the native MeshGradient type and cannot by themselves validate
this legacy same-module build.
