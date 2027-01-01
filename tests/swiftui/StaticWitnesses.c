#include <stdbool.h>

// Use runtime lookup to validate the tables clients can import directly.
// A conformance descriptor and a witness table are different objects.
extern const void *swift_conformsToProtocol(const void *metadata, const void *protocol);
extern const char toolbarMetadata asm("_$s7SwiftUI33LimitedAvailabilityToolbarContentVN");
extern const char toolbarProtocol asm("_$s7SwiftUI14ToolbarContentMp");
extern const char customizableProtocol asm("_$s7SwiftUI26CustomizableToolbarContentMp");
extern const void *const toolbarTable[] asm("_$s7SwiftUI33LimitedAvailabilityToolbarContentVAA0eF0AAWP");
extern const void *const customizableTable[] asm("_$s7SwiftUI33LimitedAvailabilityToolbarContentVAA012CustomizableeF0AAWP");
extern const char groupingMetadata asm("_$s7SwiftUI20_GeometryGroupEffectVN");
extern const char modifierProtocol asm("_$s7SwiftUI12ViewModifierMp");
extern const void *const groupingTable[] asm("_$s7SwiftUI20_GeometryGroupEffectVAA12ViewModifierAAWP");
extern const char doubleMetadata asm("_$sSdN");
extern const char animatableProtocol asm("_$s7SwiftUI10AnimatableMp");
extern const void *const doubleTable[] asm("_$sSd7SwiftUI10AnimatableAAWP");

// Only publish tables that are ready for direct imports. A pattern with a
// matching descriptor may still require runtime instantiation.
static bool check(const void *metadata, const void *protocol, const void *const *table) {
    const void *const *actual = swift_conformsToProtocol(metadata, protocol);
    return actual == table && table[0] && table[1];
}

const void *toolbarType(void) {
    return &toolbarMetadata;
}

bool checkStaticWitnesses(void) {
    return customizableTable[1] == toolbarTable &&
           check(&toolbarMetadata, &toolbarProtocol, toolbarTable) &&
           check(&toolbarMetadata, &customizableProtocol, customizableTable) &&
           check(&groupingMetadata, &modifierProtocol, groupingTable) &&
           check(&doubleMetadata, &animatableProtocol, doubleTable);
}
