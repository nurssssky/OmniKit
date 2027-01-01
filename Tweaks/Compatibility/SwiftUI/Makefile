ARCHS = arm64
TARGET = iphone:clang:16.5:16.0
include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = libOmniKitSwiftUI
# Swift 5.8 emits static witness tables for these conformances only when the
# protocol and its implementation belong to the same module. Keep ordinary
# extensions outside the SDK module so resilient SDK types retain their ABI.
witness_sources = LimitedAvailabilityToolbarContent.swift AnimatableConformances.swift GeometryGroupEffect.swift
text_sources = $(wildcard TextRendering/*.swift)
witness_dir = $(THEOS_OBJ_DIR)/SwiftUIWitnesses
libOmniKitSwiftUI_FILES = $(filter-out $(witness_sources),$(wildcard *.swift))
libOmniKitSwiftUI_OBJ_FILES = $(patsubst %.swift,$(witness_dir)/%.o,$(witness_sources) $(text_sources))
libOmniKitSwiftUI_INSTALL_PATH = /Library/OmniKit
libOmniKitSwiftUI_FRAMEWORKS = SwiftUI Combine UIKit Metal CoreText
libOmniKitSwiftUI_SWIFTFLAGS = -I$(THEOS_OBJ_DIR) -module-name OmniKitSwiftUI \
    -Xfrontend -module-abi-name -Xfrontend SwiftUI \
    -enable-library-evolution -swift-version 5 -D OMNIKIT_ONCHANGE_EXPORTS
libOmniKitSwiftUI_LDFLAGS = $(THEOS_OBJ_DIR)/libOmniKitSymbols.dylib $(THEOS_OBJ_DIR)/libOmniKitResources.dylib \
    $(THEOS_OBJ_DIR)/libswiftObservation.dylib \
    -Wl,-install_name,@rpath/libOmniKitSwiftUI.dylib \
    -Wl,-exported_symbols_list,$(CURDIR)/exports.txt

# Extensions of existing nominal types still have an extra extension context.
libOmniKitSwiftUI_LDFLAGS += $(shell sed -n "s/^\([^ ][^ ]*\) \([^ ][^ ]*\)\$$/-Xlinker -alias -Xlinker '\1' -Xlinker '\2'/p" "$(CURDIR)/aliases.txt")

# Theos names swiftmodules after their library target.
before-all::
	ln -sf libOmniKitSymbols.swiftmodule "$(THEOS_OBJ_DIR)/arm64/Symbols.swiftmodule"
	ln -sf libswiftObservation.swiftmodule "$(THEOS_OBJ_DIR)/arm64/Observation.swiftmodule"
	ln -sf libOmniKitResources.swiftmodule "$(THEOS_OBJ_DIR)/arm64/OmniKitResources.swiftmodule"

include $(THEOS_MAKE_PATH)/library.mk

witness_compiler = $(TARGET_SWIFTC) -frontend -target arm64-apple-ios16.0 -sdk "$(SYSROOT)" \
    -resource-dir "$(_THEOS_TARGET_SWIFT_RESOURCE_DIR)" -module-name SwiftUI
swiftui_interface = $(SYSROOT)/System/Library/Frameworks/SwiftUI.framework/Modules/SwiftUI.swiftmodule/arm64-apple-ios.swiftinterface

$(witness_dir)/SwiftUI.swiftmodule: $(swiftui_interface)
	mkdir -p "$(@D)"
	$(witness_compiler) -compile-module-from-interface "$<" -o "$@"

# Swift preserves the timestamp of a byte-identical object. A change to the
# linker lists still needs to trigger a relink, even when Swift code is unchanged.
$(witness_dir)/AnimatableConformances.o: aliases.txt exports.txt

# SDK clients reference the LayoutKey PreferenceKey witness table directly.
# Compile each text source as a primary file so the compiler never emits the
# SDK module's own conformances into the backport.
$(witness_dir)/TextRendering/%.o: TextRendering/%.swift $(text_sources) $(witness_dir)/SwiftUI.swiftmodule Makefile
	mkdir -p "$(@D)"
	$(witness_compiler) -parse-as-library -enable-library-evolution -swift-version 5 -O \
	    -D OMNIKIT_SWIFTUI_PROVIDER -primary-file "$<" $(filter-out $<,$(text_sources)) \
	    "$(witness_dir)/SwiftUI.swiftmodule" -c -o "$@"

$(witness_dir)/%.o: %.swift $(witness_dir)/SwiftUI.swiftmodule Makefile
	$(witness_compiler) -parse-as-library -enable-library-evolution -swift-version 5 -O \
	    -D OMNIKIT_SWIFTUI_PROVIDER -primary-file "$<" "$(witness_dir)/SwiftUI.swiftmodule" -c -o "$@"
	touch "$@"
