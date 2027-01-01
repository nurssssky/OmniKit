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
5.8 arm64 compile/link and owner-source Linux value tests passed.

An owner-authorized iPad also passed the independent legacy-client value
test against the two actual, byte-unchanged providers extracted from
the opt-in package 0.0.1-138~textselection+debug (SHA-256
2df6ae40bac4a73162f8cf8425e7994a55cdbf97782c9e2bc7cb842d93ed0dd0).
The two adjacent libraries retained their ordinary own @rpath identities
and original package signatures. The client had exactly 38 companion
and 8 Core two-level imports, with 6 companion-to-Core RangeSet imports.
The native invocation exited successfully and emitted:

```text
TEXT_SELECTION_VALUE_CLIENT_PASS insertion=empty single=unicode multi=disjoint hash=consistent copy=preserved
```

This verifies the opt-in providers' value/link contract for this owned
legacy-compiled fixture only. It does not establish a modern SDK-built
client ABI, native TextField or TextEditor selection bindings, actual app
launch, installed-package behavior, or native affinity equivalence. The
experimental companion remains opt-in.

Host test: tests/swiftui/test-textselection-host.sh.
Explicit link test: tests/swiftui/test-textselection-link.sh <staged-libraries>
[<new-output-directory>].
The latter builds an independently linked owner client and checks exact
provider bindings; it does not install, sign or execute an iOS binary.
With a second argument, it retains the unsigned ARM64
TextSelectionValueClient.arm64.unsigned, both byte-exact own provider
dylibs, and a relative-path sha256.txt manifest in a fresh directory
outside the checkout and staged libraries. The parent must already exist;
the destination must not exist, including an empty directory or symlink.
No existing file is replaced. Omitting the second argument retains the
original temporary-build cleanup behavior. Keep the two original dylib
names adjacent to the client for any separately authorized native
verification; no system library replacement or loader override is needed.
