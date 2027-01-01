# Experimental TextSelection value companion

Opt-in, direct-link value API only. Requires all three flags:
OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1,
OMNIKIT_EXPERIMENTAL_CORE_EXTRAS=1, and
OMNIKIT_EXPERIMENTAL_TEXT_SELECTION=1.
Early launch is rejected. The root SwiftUI source wildcard and its export
manifest are unchanged. The companion installs under /Library/OmniKit with
its distinct @rpath/libOmniKitSwiftUITextSelection.dylib install name and
links to the already-built, existing libOmniKitSwiftCore.dylib. No system
framework replacement, global preload, duplicate RangeSet object or app hook.

TextSelection and Indices hold exact String.Index ranges (including an
insertion point), actual normalized RangeSet values and value equality/hash.
The standalone affinity property reports automatic, awaiting actual native
initializer/default-context behavior comparison. There is no TextField or
TextEditor selection binding, selection UI, text edit synchronization or
native affinity integration. Current survey's two TextField selection
initializer imports remain unresolved.

The allowlist covers symbols emitted and used by a separate owner-controlled
value client; it is not an asserted complete modern SDK ABI. Isolated Swift
5.8 arm64 compile/link and owner-source Linux value tests passed. A modern
SDK-built client and actual iOS runtime behavior still require verification;
the experimental companion must not be treated as installed-app compatibility
or native-equivalent selection.

Host test: tests/swiftui/test-textselection-host.sh.
Explicit link test: tests/swiftui/test-textselection-link.sh <staged-libraries>.
The latter builds independently linked owner client and inspects exact
provider identities; it does not install or execute an iOS binary.
