#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
source "$here/../../Tweaks/Compatibility/Concurrency/toolchain.sh"
package=${1:?Supply the libraries-only package}
# Run compile, link and exact package ABI checks on the host without SSH.
# Runtime PASS markers require the default mode and an authorized owned device.
link_only=${OMNIKIT_SWIFTUI_LINK_ONLY:-0}
[[ $link_only == 0 || $link_only == 1 ]] || { echo 'OMNIKIT_SWIFTUI_LINK_ONLY must be 0 or 1' >&2; exit 2; }
[[ -f "$modern_sdk/SDKSettings.json" && -d "$swift_resources" ]] || {
    echo 'Missing authorized modern iOS SDK / Swift resources; set OMNIKIT_DARWIN_BUNDLE.' >&2
    exit 2
}
command -v "${OMNIKIT_SWIFT6:-swiftc}" >/dev/null || {
    echo 'Missing modern Swift compiler; set OMNIKIT_SWIFT6.' >&2
    exit 2
}
tablet=${2:-root@192.168.0.190}
ssh_opts=(-o BatchMode=yes -o ConnectTimeout=6 -o ServerAliveInterval=1 -o ServerAliveCountMax=30)
[[ -f "$HOME/.ssh/ipad" ]] && ssh_opts+=(-i "$HOME/.ssh/ipad")
work=$(mktemp -d)
remote=
cleanup() {
    if [[ $remote =~ ^/var/jb/tmp/omnikit-swiftui\.[a-zA-Z0-9]{6}$ ]]; then
        ssh "${ssh_opts[@]}" "$tablet" "rm -rf '$remote'" ||
            ssh "${ssh_opts[@]}" "$tablet" "rm -rf '$remote'" ||
            echo "Could not remove temporary SwiftUI client at $remote" >&2
    fi
    rm -rf "$work"
}
trap cleanup EXIT

dpkg-deb -x "$package" "$work/package"
cp "$work/package/var/jb/Library/OmniKit/"libOmniKit{SwiftUI,Symbols,SwiftMetadata,Resources}.dylib "$work/"
cp "$work/package/var/jb/Library/OmniKit/libswiftObservation.dylib" "$work/"
for pair in SwiftUI:SwiftUI Resources:DeveloperToolsSupport; do
    llvm-nm -gjU "$work/libOmniKit${pair%:*}.dylib" | sort > "$work/exports"
    diff -u "$here/../../Tweaks/Compatibility/${pair#*:}/exports.txt" "$work/exports"
done
legacy_sdk="$THEOS/sdks/iPhoneOS16.5.sdk"
# The modern SDK lists LazyState in the export table but omits its public
# interface. Give the Swift 6 client just its declarations. The resulting
# client must resolve every call from the package, including Storage.value.
mkdir -p "$work/interfaces"
swiftc_bin="$THEOS/toolchain/linux/iphone/bin/swiftc"
"$swiftc_bin" -resource-dir "$THEOS/toolchain/linux/iphone/lib/swift" \
    -target arm64-apple-ios16.0 -sdk "$legacy_sdk" -parse-as-library \
    -module-name LazyClientTypes -Xfrontend -module-abi-name -Xfrontend SwiftUI \
    -enable-library-evolution -swift-version 5 -emit-module \
    -emit-module-path "$work/LazyClientTypes.swiftmodule" \
    -emit-module-interface-path "$work/interfaces/LazyClientTypes.swiftinterface" \
    "$here/../../Tweaks/Compatibility/SwiftUI/LazyState.swift"
compile_client 18.0 -Onone -I "$work/interfaces" -whole-module-optimization "$here/"{SwiftUIClient,NavigationItemHostedClient,SpringClient,ScrollClient,ScrollIDPositionClient,ScrollPositionEdgePublicClient,TransitionClient,EnvironmentClient,FeedbackClient,ColorClient,ContentClient,EffectClient,ShapeClient,SubviewClient,LazyStateClient,GestureClient,GestureDisposalPublicClient,AnimationClock,KeyframeClient,KeyframeInterruptionClient,TransactionClient,PhaseClient,ScrollTargetClient,ContainerClient,PresentationClient,MeshClient,ShaderClient,KeyPressClient,SearchClient,ControlStyleClient,TextRendererClient,TextBaselinePublicClient,InvalidatableContentClient}.swift -o "$work/SwiftUIClient.o"
"${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}" -arch arm64 \
    -platform_version ios 16.0 16.5 -syslibroot "$legacy_sdk" \
    -L"$legacy_sdk/usr/lib/swift" -ignore_auto_link \
    "$work/SwiftUIClient.o" "$work/libOmniKitSwiftUI.dylib" "$work/libOmniKitSymbols.dylib" "$work/libOmniKitSwiftMetadata.dylib" "$work/libOmniKitResources.dylib" "$work/libswiftObservation.dylib" \
    "$swift_resources/clang/lib/darwin/libclang_rt.ios.a" \
    -framework SwiftUI -framework Foundation -framework Combine -framework CoreGraphics -framework UIKit \
    -lswiftCore -lswiftFoundation -lswiftUIKit -lswiftCoreGraphics -lswift_Concurrency -lswiftObjectiveC \
    -lSystem -lobjc -rpath @executable_path \
    -o "$work/SwiftUIClient"
# SDK 18.4 additions are weak imports in an 18.0 client. Their provider
# still needs to match the package exactly, including protocol requirements.
llvm-nm -um "$work/SwiftUIClient" | awk '/\(undefined\) (weak )?external .* \(from libOmniKitSwiftUI\)/ {print $(NF-2)}' \
    | sort -u > "$work/bindings"
llvm-nm -uj "$work/SwiftUIClient.o" | sort -u > "$work/imports"
comm -12 "$work/imports" "$here/../../Tweaks/Compatibility/SwiftUI/exports.txt" > "$work/expected"
diff -u "$work/expected" "$work/bindings"
echo "SWIFTUI_BOUND_COUNT=$(wc -l < "$work/bindings")"
# TextRenderer is introduced through a modern SDK inline modifier and protocol
# witnesses; the compiled client must bind the missing entries to the package.
for sym in \
    '_$s7SwiftUI12TextRendererMp' \
    '_$s7SwiftUI12TextRendererP4draw6layout2inyAA0C0V6LayoutV_AA15GraphicsContextVztFTq' \
    '_$s7SwiftUI13TextAttributeMp' \
    '_$s7SwiftUI4TextV15customAttributeyACxAA0cE0RzlF' \
    '_$s7SwiftUI15GraphicsContextV4draw_7optionsyAA4TextV6LayoutV4LineV_AI14DrawingOptionsVtF' \
    '_$s7SwiftUI15GraphicsContextV4draw_7optionsyAA4TextV6LayoutV3RunV_AI14DrawingOptionsVtF' \
    '_$s7SwiftUI15GraphicsContextV4draw_7optionsyAA4TextV6LayoutV8RunSliceV_AI14DrawingOptionsVtF' \
    '_$s7SwiftUI4TextV6LayoutV3RunVyxSgxmcAA0C9AttributeRzluig' \
    '_$s7SwiftUI4TextV9LayoutKeyVAA010PreferenceE0AAWP' \
    '_$s7SwiftUI9TextProxyV12sizeThatFitsySo6CGSizeVAA16ProposedViewSizeVF'; do
    grep -Fxq "$sym" "$work/bindings" || { echo "Missing TextRenderer binding: $sym" >&2; exit 1; }
done
grep -Fq '25_TextRendererViewModifierVyxGAA0eF0AAMc' "$work/bindings"
# The compiler may emit a setter or a modify accessor for an inout mutation.
grep -Eq 'RunSliceV3runAE0E0V(vM|vs)$' "$work/bindings"
grep -Eq 'RunSliceV7indicesSnySiG(vM|vs)$' "$work/bindings"
for sym in \
    '_$s7SwiftUI16RedactionReasonsV11invalidatedACvgZ' \
    '_$s7SwiftUI4ViewPAAE20invalidatableContentyQrSbF' \
    '_$s7SwiftUI4ViewPAAE20invalidatableContentyQrSbFQOMQ'; do
    grep -Fxq "$sym" "$work/bindings" || { echo "Missing invalidatableContent binding: $sym" >&2; exit 1; }
done
grep -Fq '17CustomHoverEffectP4body7content' "$work/bindings"
grep -Fq '24PaletteControlGroupStyleVACycfC' "$work/bindings"
grep -Fq '4ViewPAAE15textEditorStyle' "$work/bindings"
grep -Fq '15TextEditorStyleP8makeBody' "$work/bindings"
grep -Fq '4ViewPAAE33searchPresentationToolbarBehavior' "$work/bindings"
grep -Fq '4ViewPAAE10searchable4text11isPresented' "$work/bindings"
grep -Fq '8KeyPressV9modifiers' "$work/bindings"
grep -Fq '4ViewPAAE10onKeyPress_6phases' "$work/bindings"
grep -Fq '4ViewPAAE10onKeyPress4keys' "$work/bindings"
grep -Fq '13KeyEquivalentV2eeoi' "$work/bindings"
grep -Fq '6ShaderV8ArgumentV10colorArray' "$work/bindings"
grep -Fq '12VisualEffectPAAE05colorD0' "$work/bindings"
grep -Fq '6ShaderV8ArgumentV4data' "$work/bindings"
grep -Fq '6ShaderV7compile2asyAC9UsageTypeV_tYaKFTu' "$work/bindings"
grep -Fq '12MeshGradientV6ColorsO08resolved' "$work/bindings"
grep -Fq '12MeshGradientV5width6height' "$work/bindings"
grep -Fq '4ViewPAAE7popover11isPresented16attachmentAnchor7content' "$work/bindings"
grep -Fq '4ViewPAAE7popover4item16attachmentAnchor7content' "$work/bindings"
grep -Fq '18PresentationSizingPAAE6fitted' "$work/bindings"
grep -Fq '18PresentationSizingP12proposedSize' "$work/bindings"
grep -Fq '30onScrollTargetVisibilityChange6idType' "$work/bindings"
grep -Fq '31ViewAlignedScrollTargetBehaviorV05LimitG0V11alwaysByOne' "$work/bindings"
grep -Fq '20ScrollTargetBehaviorP06updateD0' "$work/bindings"
grep -Fq '27ScrollTargetBehaviorContextV13dynamicMember' "$work/bindings"
grep -Fq '13phaseAnimator_7trigger7content' "$work/bindings"
grep -Fq '13PhaseAnimatorV_7content9animation' "$work/bindings"
grep -Fq '11TransactionV22addAnimationCompletion' "$work/bindings"
grep -Fq '14TransactionKeyPAAE12_valuesEqual' "$work/bindings"
grep -Fq '16KeyframeTimelineV5value4time' "$work/bindings"
grep -Fq '16KeyframeTimelineV5value8progress' "$work/bindings"
grep -Fq '27KeyframeTrackContentBuilderV10buildArray' "$work/bindings"
grep -Fq '16keyframeAnimator12initialValue9repeating' "$work/bindings"
grep -Fq '12MoveKeyframeVyACyxGxcfC' "$work/bindings"
grep -Fq '9LazyStateV12wrappedValueACyxGxyXA_tcfC' "$work/bindings"
grep -Fq '9LazyStateV7StorageO5valuey' "$work/bindings"
grep -Fq '5GroupV8subviews9transform' "$work/bindings"
grep -Fq '30_ContainerValueWritingModifierVyxGAA04ViewF0AAMc' "$work/bindings"
grep -Fxq '_$s7SwiftUI11WindowGroupV2id5title11lazyContentACyxGSSSg_AA4TextVSgxyctcfC' "$work/bindings"
grep -Fxq '_$s7SwiftUI20ToolbarItemPlacementV13topBarLeadingACvgZ' "$work/bindings"
grep -Fxq '_$s7SwiftUI20ToolbarItemPlacementV14topBarTrailingACvgZ' "$work/bindings"
grep -Fxq '_$s7SwiftUI4PathV11subtracting_6eoFillA2C_SbtF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4PathV5union_6eoFillA2C_SbtF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4ViewPAAE21navigationDestination4item11destinationQrAA7BindingVyqd__SgG_qd_0_qd__ctSHRd__AaBRd_0_r0_lF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4ViewPAAE27toolbarBackgroundVisibility_3forQrAA0F0O_AA16ToolbarPlacementVdtF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4TextV15foregroundStyleyACxAA05ShapeE0RzlF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4ViewPAAE18scrollClipDisabledyQrSbF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4ViewPAAE18scrollTargetLayout9isEnabledQrSb_tF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4ViewPAAE14scrollPosition2id6anchorQrAA7BindingVyqd__SgG_AA9UnitPointVSgtSHRd__lF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4ViewPAAE22containerRelativeFrame_5count4span7spacing9alignmentQrAA4AxisO3SetV_S2i12CoreGraphics7CGFloatVAA9AlignmentVtF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4ViewPAAE22containerRelativeFrame_9alignmentQrAA4AxisO3SetV_AA9AlignmentVtF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4ViewPAAE22containerRelativeFrame_9alignment_QrAA4AxisO3SetV_AA9AlignmentV12CoreGraphics7CGFloatVAN_AGtctF' "$work/bindings"
grep -Fxq '_$s7SwiftUI4ViewPAAE24onScrollVisibilityChange9threshold_QrSd_ySbctF' "$work/bindings"
for sym in \
    '_$s7SwiftUI4PathV10normalized6eoFillACSb_tF' \
    '_$s7SwiftUI4PathV12intersection_6eoFillA2C_SbtF' \
    '_$s7SwiftUI19AccessibilityTraitsV8isToggleACvgZ' \
    '_$s7SwiftUI5ImageVyAC21DeveloperToolsSupport0C8ResourceVcfC' \
    '_$s7SwiftUI5ColorVyAC21DeveloperToolsSupport0C8ResourceVcfC' \
    '_$s7SwiftUI33LimitedAvailabilityToolbarContentVAA0eF0AAWP' \
    '_$s7SwiftUI33LimitedAvailabilityToolbarContentVAA012CustomizableeF0AAWP' \
    '_$s7SwiftUI20_GeometryGroupEffectVAA12ViewModifierAAMc' \
    '_$s7SwiftUI13withAnimation_18completionCriteria_0E0xAA0D0VSg_AA0d10CompletionF0VxyKXEyyctKlF' \
    '_$s7SwiftUI15SensoryFeedbackV7successACvgZ' \
    '_$s7SwiftUI15SensoryFeedbackV9selectionACvgZ' \
    '_$s7SwiftUI17ContentTransitionV11numericText5valueACSd_tFZ' \
    '_$s7SwiftUI22ContentMarginPlacementV06scrollC0ACvgZ' \
    '_$s7SwiftUI22ContentMarginPlacementV16scrollIndicatorsACvgZ' \
    '_$s7SwiftUI22ContentMarginPlacementV9automaticACvgZ' \
    '_$s7SwiftUI23ToolbarTitleDisplayModeV6inlineACvgZ' \
    '_$s7SwiftUI27AnimationCompletionCriteriaV17logicallyCompleteACvgZ' \
    '_$s7SwiftUI27AnimationCompletionCriteriaV7removedACvgZ' \
    '_$s7SwiftUI28ContainerBackgroundPlacementV10navigationACvgZ' \
    '_$s7SwiftUI4ViewPAAE14contentMargins__3forQrAA4EdgeO3SetV_12CoreGraphics7CGFloatVSgAA22ContentMarginPlacementVtF' \
    '_$s7SwiftUI4ViewPAAE14contentMargins__3forQrAA4EdgeO3SetV_AA0G6InsetsVAA22ContentMarginPlacementVtF' \
    '_$s7SwiftUI4ViewPAAE19containerBackground_3forQrqd___AA09ContainerE9PlacementVtAA10ShapeStyleRd__lF' \
    '_$s7SwiftUI4ViewPAAE23toolbarTitleDisplayModeyQrAA07ToolbarefG0VF' \
    '_$s7SwiftUI4ViewPAAE7toolbar8removingQrAA22ToolbarDefaultItemKindVSg_tF' \
    '_$s7SwiftUI6SpringV8duration6bounceACSd_SdtcfC' \
    '_$s7SwiftUI9UnitCurveV5value2atS2d_tF' \
    '_$s7SwiftUI9UnitCurveV6linearACvgZ' \
    '_$s7SwiftUI9UnitCurveV7easeOutACvgZ' \
    '_$s7SwiftUI11DragGestureV15minimumDistance15coordinateSpaceAC12CoreGraphics7CGFloatV_xtcAA010CoordinateH8ProtocolRzlufC' \
    '_$s7SwiftUI12VisualEffectPAAE05scaleD0_6anchorQr12CoreGraphics7CGFloatV_AA9UnitPointVtF' \
    '_$s7SwiftUI12VisualEffectPAAE4blur6radius6opaqueQr12CoreGraphics7CGFloatV_SbtF' \
    '_$s7SwiftUI12VisualEffectPAAE6offset1x1yQr12CoreGraphics7CGFloatV_AItF' \
    '_$s7SwiftUI12VisualEffectPAAE7opacityyQrSdF' \
    '_$s7SwiftUI13GeometryProxyV5frame2inSo6CGRectVx_tAA23CoordinateSpaceProtocolRzlF' \
    '_$s7SwiftUI13GeometryProxyV6bounds2ofSo6CGRectVSgAA20NamedCoordinateSpaceV_tF' \
    '_$s7SwiftUI14ScrollGeometryV13contentOffsetSo7CGPointVvg' \
    '_$s7SwiftUI17SpatialTapGestureV5count15coordinateSpaceACSi_xtcAA010CoordinateH8ProtocolRzlufC' \
    '_$s7SwiftUI23CoordinateSpaceProtocolPA2A05LocalcD0VRszrlE5localAEvgZ' \
    '_$s7SwiftUI23CoordinateSpaceProtocolPA2A05NamedcD0VRszrlE10scrollViewAEvgZ' \
    '_$s7SwiftUI23CoordinateSpaceProtocolPA2A05NamedcD0VRszrlE5namedyAEqd__SHRd__lFZ' \
    '_$s7SwiftUI23CoordinateSpaceProtocolPA2A06GlobalcD0VRszrlE6globalAEvgZ' \
    '_$s7SwiftUI26PagingScrollTargetBehaviorVACycfC' \
    '_$s7SwiftUI31ViewAlignedScrollTargetBehaviorV05limitG0A2C05LimitG0V_tcfC' \
    '_$s7SwiftUI4ViewPAAE12onTapGesture5count15coordinateSpace7performQrSi_qd__ySo7CGPointVctAA010CoordinateI8ProtocolRd__lF' \
    '_$s7SwiftUI4ViewPAAE15coordinateSpaceyQrAA015NamedCoordinateE0VF' \
    '_$s7SwiftUI4ViewPAAE17onContinuousHover15coordinateSpace7performQrqd___yAA0F5PhaseOctAA010CoordinateH8ProtocolRd__lF' \
    '_$s7SwiftUI4ViewPAAE19onScrollPhaseChangeyQryAA0eF0O_AFtcF' \
    '_$s7SwiftUI4ViewPAAE20scrollTargetBehavioryQrqd__AA06ScrolleF0Rd__lF' \
    '_$s7SwiftUI4ViewPAAE22onScrollGeometryChange3for2of6actionQrqd__m_qd__AA0eF0Vcyqd___qd__tctSQRd__lF' \
    '_$s7SwiftUI13ShaderLibraryV6bundleyACSo8NSBundleCFZ' \
    '_$s7SwiftUI14ScrollPositionV6idType4edgeACxm_AA4EdgeOtcSHRzs8SendableRzlufC' \
    '_$s7SwiftUI14ScrollPositionV8scrollTo4edgeyAA4EdgeO_tF' \
    '_$s7SwiftUI21ScrollTransitionPhaseO10isIdentitySbvg' \
    '_$s7SwiftUI29ScrollTransitionConfigurationV11interactiveACvgZ' \
    '_$s7SwiftUI4ViewPAAE11colorEffect_9isEnabledQrAA6ShaderV_SbtF' \
    '_$s7SwiftUI4ViewPAAE11hoverEffect_9isEnabledQrqd___SbtAA011CustomHoverE0Rd__lF' \
    '_$s7SwiftUI4ViewPAAE11transaction_4bodyQryAA11TransactionVzc_qd__AA018PlaceholderContentC0VyxGXEtAaBRd__lF' \
    '_$s7SwiftUI4ViewPAAE14scrollPosition_6anchorQrAA7BindingVyAA06ScrollE0VG_AA9UnitPointVSgtF' \
    '_$s7SwiftUI4ViewPAAE16scrollTransition_4axis10transitionQrAA06ScrollE13ConfigurationV_AA4AxisOSgqd__AA17EmptyVisualEffectV_AA0hE5PhaseOtYbctAA0lM0Rd__lF' \
    '_$s7SwiftUI4ViewPAAE9animation_4bodyQrAA9AnimationVSg_qd__AA018PlaceholderContentC0VyxGXEtAaBRd__lF' \
    '_$s7SwiftUI6ShaderV8ArgumentV6_floatyAESfFZ' \
    '_$s7SwiftUI6ShaderV8ArgumentV7_float2yAESf_SftFZ' \
    '_$s7SwiftUI10TransitionPAAE8combined4withQrqd___tAaBRd__lF' \
    '_$s7SwiftUI10TransitionPAAE9animationyQrAA9AnimationVSgF' \
    '_$s7SwiftUI13AnyTransitionVyACxcAA0D0RzlufC' \
    '_$s7SwiftUI14MoveTransitionV4edgeAcA4EdgeO_tcfC' \
    '_$s7SwiftUI16OffsetTransitionVyACSo6CGSizeVcfC' \
    '_$s7SwiftUI17OpacityTransitionVACycfC' \
    '_$s7SwiftUI18IdentityTransitionVACycfC' \
    '_$s7SwiftUI21BlurReplaceTransitionV13ConfigurationV6downUpAEvgZ' \
    '_$s7SwiftUI21BlurReplaceTransitionV13configurationA2C13ConfigurationV_tcfC' \
    '_$s7SwiftUI13KeyframeTrackV_7contentACyxq_q0_Gs15WritableKeyPathCyxq_G_q0_yXEtcfC' \
    '_$s7SwiftUI13CubicKeyframeV_8duration13startVelocity03endG0ACyxGx_SdxSgAHtcfC' \
    '_$s7SwiftUI14LinearKeyframeV_8duration11timingCurveACyxGx_SdAA04UnitG0VtcfC' \
    '_$s7SwiftUI14SpringKeyframeV_8duration6spring13startVelocityACyxGx_SdSgAA0C0VxSgtcfC' \
    '_$s7SwiftUI23SafeAreaPaddingModifierV5edges6insetsAcA4EdgeO3SetV_AA0I6InsetsVSgtcfC' \
    '_$s7SwiftUI25_ValueTransactionModifierV5value9transformACyxGx_yAA0D0VzctcfC' \
    '_$s7SwiftUI4ViewPAAE16keyframeAnimator12initialValue7trigger7content9keyframesQrqd___qd_0_qd_1_AA018PlaceholderContentC0VyxG_qd__tYbcqd_2_qd__ct0G0Qyd_2_Rsd__SQRd_0_AaBRd_1_AA9KeyframesRd_2_r2_lF' \
    '_$s7SwiftUI5ColorV7resolve2inAC8ResolvedVAA17EnvironmentValuesV_tF' \
    '_$s7SwiftUI11TransactionVy5ValueQzxmcAA0C3KeyRzluig' \
    '_$s7SwiftUI11TransactionVy5ValueQzxmcAA0C3KeyRzluis' \
    '_$s7SwiftUI8BindableV12wrappedValuexvg' \
    '_$s7SwiftUI8BindableV14projectedValueACyxGvg' \
    '_$s7SwiftUI8BindableVAARlzC11Observation10ObservableRzlE12wrappedValueACyxGx_tcfC' \
    '_$s7SwiftUI8BindableVAARlzClE13dynamicMemberAA7BindingVyqd__Gs24ReferenceWritableKeyPathCyxqd__G_tcluig' \
    '_$s7SwiftUI23LayoutDirectionBehaviorO7mirrorsACvgZ' \
    '_$s7SwiftUI4ViewPAAE7gestureyQrqd__AA32UIGestureRecognizerRepresentableRd__lF'; do
    grep -Fxq "$sym" "$work/bindings" || { echo "Missing binding: $sym" >&2; exit 1; }
done
"$OMNIKIT_LDID" -S "$work/SwiftUIClient"

# Compile a separate client for the supported iOS 16 deployment target.
# The two calls to iOS 18 animate must bind to our adapters. The compiler
# marks newer protocol requirements as weak imports, so the iOS 16 runtime
# can skip them without seeing invalid descriptors from a separate library.
compile_client 16.0 -Onone -Xfrontend -disable-availability-checking \
    "$here/ModernProtocols.swift" -o "$work/ModernProtocols.o"
sdk_version=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["Version"])' "$modern_sdk/SDKSettings.json")
"${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}" -arch arm64 \
    -platform_version ios 16.0 "$sdk_version" -syslibroot "$modern_sdk" \
    -L"$modern_sdk/usr/lib/swift" -ignore_auto_link "$work/ModernProtocols.o" \
    "$work/libOmniKitSwiftUI.dylib" "$work/libOmniKitSwiftMetadata.dylib" \
    "$swift_resources/clang/lib/darwin/libclang_rt.ios.a" \
    -framework SwiftUI -framework Foundation -framework CoreGraphics -framework UIKit \
    -lswiftCore -lswiftFoundation -lswiftUIKit -lswiftCoreGraphics -lswift_Concurrency -lswiftObjectiveC \
    -lSystem -lobjc -rpath @executable_path -o "$work/ModernProtocols"
llvm-nm -um "$work/ModernProtocols" > "$work/modern-imports"
awk '/weak external .*Tq \(from SwiftUI\)/ {print $4}' "$work/modern-imports" > "$work/requirements"
[[ $(wc -l < "$work/requirements") == 4 ]]
for requirement in '19UIViewRepresentableP14_layoutOptions' '29UIViewControllerRepresentableP14_layoutOptions' \
    '5ShapeP23layoutDirectionBehavior' '6LayoutP05_makeC4View'; do
    grep -Fq "$requirement" "$work/requirements"
done
awk '/weak external .* \(from libOmniKitSwiftUI\)/ {print $4}' "$work/modern-imports" | sort > "$work/defaults"
grep -E 'RepresentablePAAE14_layoutOptions|RepresentableContextV7animate|5ShapePAAE23layoutDirectionBehavior|6LayoutPAAE05_makeC4View' \
    "$here/../../Tweaks/Compatibility/SwiftUI/exports.txt" > "$work/defaults-expected"
[[ $(wc -l < "$work/defaults-expected") == 6 ]]
diff -u "$work/defaults-expected" "$work/defaults"
"$OMNIKIT_LDID" -S "$work/ModernProtocols"

# Cross-check static conformances and default implementations directly in
# an independent Swift 5.8 client built against the iOS 16.5 SDK.
clang_bin="$THEOS/toolchain/linux/iphone/bin/clang"
"$clang_bin" -target arm64-apple-ios16.1 -isysroot "$legacy_sdk" -O2 -Wall -Wextra -Werror \
    -c "$here/StaticWitnesses.c" -o "$work/witnesses.o"
printf '%s\n' '_Bool checkStaticWitnesses(void);' 'const void *toolbarType(void);' > "$work/witnesses.h"
"$swiftc_bin" -resource-dir "$THEOS/toolchain/linux/iphone/lib/swift" \
    -target arm64-apple-ios16.1 -sdk "$legacy_sdk" -Onone -parse-as-library \
    -import-objc-header "$work/witnesses.h" \
    -emit-object "$here/LayoutClient.swift" -o "$work/layout.o"
"${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}" -arch arm64 \
    -platform_version ios 16.1 16.5 -syslibroot "$legacy_sdk" -L"$legacy_sdk/usr/lib/swift" \
    "$work/layout.o" "$work/witnesses.o" "$work/libOmniKitSwiftUI.dylib" -framework SwiftUI -framework UIKit \
    -framework Foundation -lswiftCore -lSystem -lobjc -rpath @executable_path -o "$work/LayoutClient"
llvm-nm -um "$work/LayoutClient" | awk '/\(from libOmniKitSwiftUI\)/ && /RepresentablePAAE14_layoutOptions|6LayoutPAAE05_makeC4View/ {print $3}' | sort > "$work/layout-bindings"
grep -E 'RepresentablePAAE14_layoutOptions|6LayoutPAAE05_makeC4View' "$here/../../Tweaks/Compatibility/SwiftUI/exports.txt" > "$work/layout-expected"
[[ $(wc -l < "$work/layout-expected") == 3 ]]
diff -u "$work/layout-expected" "$work/layout-bindings"
"$OMNIKIT_LDID" -S "$work/LayoutClient"
mkdir -p "$work/res"
ln -s "$THEOS/toolchain/linux/iphone/lib/swift/clang" "$work/res/clang"
"$swiftc_bin" -resource-dir "$work/res" -target arm64-apple-ios16.0 -sdk "$legacy_sdk" \
    -O -parse-as-library -module-name RfErr -emit-object \
    "$here/../../tools/research/runtime-functions-probe/errtype.swift" -o "$work/errtype.o"
"$clang_bin" -target arm64-apple-ios16.0 -isysroot "$legacy_sdk" -O2 -c \
    "$here/../swiftcore/test_runtime_functions.c" -o "$work/rf.o"
"${LD64_LLD:-$(command -v ld64.lld || echo "$darwin_bundle/toolset/bin/orig/ld64.lld")}" -arch arm64 \
    -platform_version ios 16.0 16.5 -syslibroot "$legacy_sdk" \
    -L"$legacy_sdk/usr/lib/swift" \
    "$work/rf.o" "$work/errtype.o" "$work/libOmniKitSwiftMetadata.dylib" \
    -lswiftCore -lSystem -rpath @executable_path \
    -o "$work/test_runtime_functions"
"$OMNIKIT_LDID" -S "$work/test_runtime_functions"
llvm-nm -um "$work/test_runtime_functions" | grep libOmniKitSwiftMetadata

if [[ $link_only == 1 ]]; then
    echo 'SWIFTUI_HOST_LINK_PASS device=not-run'
    exit 0
fi

[[ $(ssh "${ssh_opts[@]}" "$tablet" 'uname -m') == iPad6,4 ]]
remote=$(ssh "${ssh_opts[@]}" "$tablet" 'mktemp -d /var/jb/tmp/omnikit-swiftui.XXXXXX')
[[ $remote =~ ^/var/jb/tmp/omnikit-swiftui\.[a-zA-Z0-9]{6}$ ]]
scp -q "${ssh_opts[@]}" "$work/SwiftUIClient" "$work/ModernProtocols" "$work/LayoutClient" "$work/test_runtime_functions" \
    "$work/"libOmniKit{SwiftUI,Symbols,SwiftMetadata,Resources}.dylib "$work/libswiftObservation.dylib" "$tablet:$remote/"
output=$(ssh "${ssh_opts[@]}" "$tablet" "sh -s '$remote'" <<'DEVICE'
set -eu
cd "$1"
uname -m
run="timeout 60 ./SwiftUIClient && echo SWIFTUI_CLIENT_EXITED && timeout 60 ./SwiftUIClient --keyframe-interruption && echo SWIFTUI_KEYFRAME_INTERRUPTION_CLIENT_EXITED && timeout 45 ./SwiftUIClient --text-display-padding && echo SWIFTUI_TEXT_DISPLAY_PADDING_CLIENT_EXITED && timeout 60 ./SwiftUIClient --navigation-item && echo SWIFTUI_NAVIGATION_ITEM_CLIENT_EXITED && timeout 45 ./SwiftUIClient --text-baseline && echo SWIFTUI_TEXT_BASELINE_CLIENT_EXITED && timeout 60 ./SwiftUIClient --scroll-position-edge && echo SWIFTUI_SCROLL_EDGE_CLIENT_EXITED && timeout 15 ./ModernProtocols && timeout 15 ./LayoutClient && timeout 15 ./test_runtime_functions && echo SWIFTUI_METADATA_COMPLETE"
if [ "$(id -u)" = 0 ]; then
    chmod 755 "$1"
    exec /var/jb/usr/bin/su mobile -c "cd '$1' && $run"
fi
exec sh -c "$run"
DEVICE
) || { printf '%s\n' "$output" >&2; exit 1; }
printf '%s\n' "$output"
grep -Fxq 'TOOLBAR_PLACEMENT_PASS leading=navLeading trailing=navTrailing' <<< "$output"
grep -Fxq 'WINDOWGROUP_PASS type=WindowGroup<Text>' <<< "$output"
grep -Fxq 'PATH_OPS_PASS union=0,0,30,10 diff=0,0,10,10' <<< "$output"
grep -Fxq 'SWIFTUI_MODIFIERS_PASS navigationDestination=ok toolbarBackgroundVisibility=ok' <<< "$output"
grep -Fxq 'SWIFTUI_NAVIGATION_ITEM_HOSTED_PASS initial=7 replacement=8 nativePop=nil:once callerNil=no_duplicate reopened=7 visible=colors' <<< "$output"
grep -Fxq 'SWIFTUI_NAVIGATION_ITEM_PACKAGED_COMPLETE' <<< "$output"
grep -Fxq 'SWIFTUI_NAVIGATION_ITEM_CLIENT_EXITED' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_PASS foregroundStyle=ok scrollClip=ok targetLayout=ok scrollPos=ok visibility=ok relFrame=ok' <<< "$output"
grep -Fxq 'SWIFTUI_BATCH_A_PASS curve=ok spring=ok numericText=ok feedback=ok toolbar=ok margins=ok bg=ok animCompletion=ok' <<< "$output"
grep -Fxq 'SWIFTUI_BATCH_B_PASS spaces=ok gestures=ok scrollBehavior=ok scrollGeo=ok visualEffect=ok' <<< "$output"
grep -Fxq 'SWIFTUI_BATCH_C_PASS scrollPos=ok scrollTransition=ok shader=ok hover=ok placeholder=ok' <<< "$output"
grep -Fxq 'SWIFTUI_BATCH_D_PASS transitions=combined,offset,identity,blurReplace' <<< "$output"
grep -Fxq 'SWIFTUI_BATCH_E_PASS keyframes=ok safeAreaPadding=ok valueTx=ok' <<< "$output"
grep -Fxq 'SWIFTUI_BATCH_F_PASS colorResolve=ok txKey=ok bindable=42 gestureRep=ok layoutDir=ok' <<< "$output"
grep -Fxq 'SWIFTUI_SPRING_PASS analytic=ok vectorSteps=40 damping=under,critical,over animation=equal' <<< "$output"
grep -Fxq 'SWIFTUI_CURVE_PASS inverse=19 derivative=19 endpoints=ok' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_VALUES_PASS typedID=ok copy=independent point=ok edges=ok visibleRect=clipped' <<< "$output"
# The edge gate must first establish real stable native geometry. The standalone
# core and inset modes are diagnostic only; require every strict full-run stage.
grep -Fxq 'SWIFTUI_SCROLL_EDGE_CORE_GEOMETRY_PASS bottom=content,viewport geometry_unchanged=diverged inset=not_verified' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_EDGE_DIRECTION_CORE_PASS LTR=leading,trailing RTL=leading,trailing geometry=content,viewport inset=not_verified' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_EDGE_VERTICAL_INSETS_PASS bottom=observed top=observed response=verified' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_EDGE_HORIZONTAL_INSETS_PASS LTR=trailing RTL=leading response=verified' <<< "$output"
for label in 'vertical bottom' 'vertical top' 'horizontal LTR trailing' 'horizontal RTL leading'; do
    grep -Fq "SWIFTUI_SCROLL_EDGE_INSET_GEOMETRY_READY label=$label raw=" <<< "$output"
    grep -Fq "SWIFTUI_SCROLL_EDGE_INSET_RESPONSE_PASS label=$label endpoint=" <<< "$output"
done
grep -Fxq 'SWIFTUI_SCROLL_EDGE_PERSISTENCE_PASS bottom=content,viewport,inset top=inset geometry_unchanged=diverged' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_EDGE_OWNERSHIP_PASS point=one_shot user=protected fresh_edge=resumed writes=0' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_EDGE_DIRECTION_PASS LTR=leading,trailing RTL=leading,trailing geometry=adjusted' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_EDGE_PUBLIC_PASS persistent=geometry concrete=one_shot owner=protected direction=adjusted' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_EDGE_PACKAGED_COMPLETE' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_EDGE_CLIENT_EXITED' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_HOST_PASS viewport=120x100 content=120x420 threshold=35/36 y=120 bottom=320 id=140 clamp=0' <<< "$output"
grep -Fxq 'SWIFTUI_INITIAL_SCROLL_ID_PASS initial=120 update=200 nil=unchanged reattach=80 lazy=240 latest=160 nil_initial=0' <<< "$output"
grep -Fxq 'SWIFTUI_ANCHOR_PASS siblings=independent bottom=200,280 center=100,140 shortInset=20' <<< "$output"
grep -Fxq 'SWIFTUI_DETACH_PASS clip=restored insets=restored callbacks=stopped reattach=ok' <<< "$output"
grep -Fxq 'SWIFTUI_TRANSITION_PASS custom=19x15,11x7,15x11 identity=pixels push=ok scale=ok scoped=21x17' <<< "$output"
grep -Fxq 'SWIFTUI_ENVIRONMENT_PASS typed=37x19 optional=37x5 shadow=nil copied=independent' <<< "$output"
grep -Fxq 'SWIFTUI_FEEDBACK_PASS triggers=1,2,1 conditions=2 width=50,80' <<< "$output"
grep -Fxq 'SWIFTUI_COLORS_PASS extended=41 displayP3=ok alpha=0.25 dynamic=light,dark fill=11x7' <<< "$output"
grep -Fxq 'SWIFTUI_CONTENT_PASS builders=1,2,3 pixels=equal search=distinct description=visible' <<< "$output"
grep -Fxq 'SWIFTUI_ACCESSIBILITY_PASS preserved=5 disabled=16 labelPixels=equal' <<< "$output"
grep -Fxq 'SWIFTUI_DIRECTION_PASS fixed=stable explicit=mirrored automatic=rtl' <<< "$output"
grep -Fxq 'SWIFTUI_VISUAL_PASS chain=5 widths=48,72 opacity=0.5,0.25 pixels=equal appearances=1' <<< "$output"
grep -Eq '^SWIFTUI_VISUAL_SAMPLING_PASS anchors=2 projection=changed named=updated local=stable opacity=changed opaqueVisible=(true|false) appearances=1$' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_EFFECT_PASS gray=0,128,64 interpolated=28 inset=51 animated=128,255' <<< "$output"
grep -Fxq 'SWIFTUI_SCROLL_CURVE_PASS easeIn=175,87 easeOut=80,40' <<< "$output"
grep -Fxq 'SWIFTUI_SHAPEVIEW_PASS fill=equal stroke=equal border=equal placeholder=system capsule=equal' <<< "$output"
grep -Fxq 'SWIFTUI_SHAPES_PASS operations=6 samples=90 lineSplit=10' <<< "$output"
grep -Fxq 'SWIFTUI_LAZY_STATE_PASS initial=11 binding=23 retained=23 direct=31 recreated=53 optional=nil' <<< "$output"
grep -Fxq 'SWIFTUI_GESTURES_PASS actions=1,2,4 coordinator=1 scoped=true delegate=restored local=16,15 named=56,15' <<< "$output"
grep -Fxq 'SWIFTUI_GESTURE_DISPOSAL_PUBLIC_PASS modifier=removed stale=inert reparent=detached recreated=distinct delegate=restored' <<< "$output"
grep -Fxq 'SWIFTUI_MAGNIFY_PASS delta=0.03 masks=3 pixels=equal' <<< "$output"
grep -Fxq 'SWIFTUI_SUBVIEWS_PASS children=3 ids=distinct slice=1..<3 values=typed,nil copied=independent pixels=equal reorder=stable' <<< "$output"
grep -Fxq 'SWIFTUI_TIMELINE_PASS move=2 linear=3,5 cubic=11 parallel=13,5,3 branches=2 spring=19' <<< "$output"
grep -Fxq 'SWIFTUI_KEYFRAMES_PASS triggers=1,2 retained=0.25 final=0.75 interrupted=true appearances=1 once=11 repeat=stopped' <<< "$output"
grep -Fxq 'SWIFTUI_KEYFRAME_RETARGET_CUBIC_PASS prior=120,-80 momentum=both target=exact tracks=independent' <<< "$output"
grep -Fxq 'SWIFTUI_KEYFRAME_RETARGET_SPRING_PASS prior=120,-80 momentum=both target=exact tracks=independent' <<< "$output"
grep -Fxq 'SWIFTUI_KEYFRAME_RETARGET_OVERRIDE_PASS explicit=preserved target=exact' <<< "$output"
grep -Fxq 'SWIFTUI_KEYFRAME_RETARGET_SETTLED_PASS terminal=rest target=exact' <<< "$output"
grep -Fxq 'SWIFTUI_KEYFRAME_INTERRUPTION_PUBLIC_PASS cubic=momentum spring=momentum explicit=override terminal=rest tracks=independent' <<< "$output"
grep -Fxq 'SWIFTUI_KEYFRAME_INTERRUPTION_PACKAGED_COMPLETE' <<< "$output"
grep -Fxq 'SWIFTUI_KEYFRAME_INTERRUPTION_CLIENT_EXITED' <<< "$output"
grep -Fxq 'SWIFTUI_TRANSACTION_PASS keys=91,42 nil=explicit copy=12 binding=17 scope=43 lifetime=released changed=2,1' <<< "$output"
grep -Fxq 'SWIFTUI_PHASE_PASS trigger=0,1,2,0 twice=true appearances=1 loop=4,9,4,9,4 detached=true' <<< "$output"
grep -Fxq 'SWIFTUI_COMPLETION_PASS disabled=nil curve=delayed speed=2 repeated=2 spring=logical,removed once=true' <<< "$output"
grep -Fxq 'SWIFTUI_TARGET_NATIVE_GEOMETRY_PASS viewport=actual cells=measured half=25,26 full=1 replacement=stable disabled=geometry-preserved sibling=isolated' <<< "$output"
for stage in initial half below-half dedup-and-full scrolled replaced disabled reenabled; do
    grep -Fq "SWIFTUI_TARGET_GEOMETRY_READY stage=$stage rows=" <<< "$output"
    grep -Fq "SWIFTUI_TARGET_CALLBACK_PASS stage=$stage rows=" <<< "$output"
done
grep -Fxq 'SWIFTUI_TARGETS_PASS threshold=25,26 rows=9,8 lazy=c,d disabled=empty type=filtered dedup=true' <<< "$output"
grep -Fxq 'SWIFTUI_SNAP_PASS page=200 one=50 few=150 unrestricted=200 resize=100 delegate=preserved paging=restored' <<< "$output"
grep -Fxq 'SWIFTUI_CONTAINER_PASS width=56,80,86 custom=40x50 height=100 host=240x180 offset=80 margins=restored' <<< "$output"
grep -Fxq 'SWIFTUI_SIZING_PASS custom=43x25 fitted=31x17 form=540x620 page=768x210 sticky=145x70 restored=true' <<< "$output"
grep -Fxq 'SWIFTUI_SIZING_CALLER_OWNERSHIP_PASS caller=92x52 later=140x68 restored=true' <<< "$output"
grep -Fxq 'SWIFTUI_POPOVER_PASS bool=closed item=nil pixels=equal' <<< "$output"
grep -Fxq 'SWIFTUI_MESH_PASS corners=4 center=128 bezier=curved alpha=0.5 malformed=background axes=horizontal themes=2 interpolation=2 smooth=1 folded=bounded' <<< "$output"
grep -Fxq 'SWIFTUI_MESH_PROJECTION_PASS invisibleRGB=invariant horizontal=reference vertical=reference alpha=weighted zero=clear' <<< "$output"
grep -Fxq 'SWIFTUI_SHADER_PASS arguments=10 libraries=3 copy=independent usages=4 rejected=3 chain=preserved' <<< "$output"
grep -Fxq 'SWIFTUI_KEYS_PASS phases=3 handlers=5 modifiers=2 filtered=true updated=true detached=true' <<< "$output"
grep -Fxq 'SWIFTUI_SEARCH_PASS prompt=Find text=both presentation=both toolbar=restored' <<< "$output"
grep -Fxq 'SWIFTUI_CONTROL_STYLES_PASS editors=4 inset=16 palette=pixels hover=custom,automatic,highlight,lift disabled=skipped' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_DRAW_PASS default=nonblank line=run,slices hidden=true opacity=ordered colors=red,blue proxy=finite invalid=native' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_ATTRIBUTES_PASS nested=outer,inner,outer independent=true offsets=0,1,2,3,4 updates=2,7,9 appearances=1' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_LAYOUT_PASS collections=all wrappedIndices=absolute truncation=tail baselines=increasing direction=mixed' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_BASELINE_NATIVE_PASS single=first,last multiline=first,last update=font,spacing truncated=first,last guides=preserved pixels=aligned' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_LAYOUTKEY_NATIVE_PASS anchor=reference layout=draw anchored=baselines update=fresh' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_BASELINE_PACKAGED_COMPLETE' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_BASELINE_CLIENT_EXITED' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_ANCHORS_PASS preference=2 siblings=distinct update=1,2 fallback=pixels' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_DISPLAY_PADDING_ORACLE_PASS shift=1pt-rejected opacity=0.25-rejected cases=2 geometry=exact' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_DISPLAY_PADDING_PUBLIC_PASS canvas=physical RTL=origin-stable LTR=origin-stable glyphs=stable reversed=checked rtl_text=stable' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_DISPLAY_PADDING_PACKAGED_COMPLETE' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_DISPLAY_PADDING_CLIENT_EXITED' <<< "$output"
grep -Fxq 'SWIFTUI_TEXT_RUNSLICE_PUBLIC_PASS invalid=empty partial=clamped replacement=clamped iteration=consistent pixels=equal' <<< "$output"
grep -Exq 'SWIFTUI_TEXT_INLINE_IMAGE_PASS native=image (route=native preserved=true draw=skipped|route=glyph preserved=true draw=active) ordinary=drawn' <<< "$output"
grep -Fxq 'SWIFTUI_INVALIDATABLE_PASS enabled=conditional nested=once restored=true native_redaction=preserved' <<< "$output"
grep -Fxq 'SWIFTUI_REPRESENTABLE_PASS view=1,2 controller=1,2 animated=0.5 completions=balanced' <<< "$output"
grep -Fxq 'SWIFTUI_PROTOCOLS_PASS weakRequirements=4 layout=23x17 shape=pixels' <<< "$output"
grep -Fxq 'SWIFTUI_RESOURCES_PASS bundle=distinct image=ok color=ok toggle=button intersection=ok evenOdd=hole' <<< "$output"
grep -Fxq 'SWIFTUI_TOOLBAR_PASS ordinary=empty customizable=empty' <<< "$output"
grep -Fxq 'SWIFTUI_WITNESSES_PASS toolbar=2 geometry=1 double=1 lifetime=ok' <<< "$output"
grep -Fxq 'SWIFTUI_LAYOUT_PASS view=0 controller=0 hstack=31x13 pixels=equal' <<< "$output"
grep -Fxq 'RUNTIME_FUNCTIONS_PASS plain=eq actor_kind=0x2 will_throw=ok' <<< "$output"
[[ $(tail -n1 <<< "$output") == SWIFTUI_METADATA_COMPLETE ]]
