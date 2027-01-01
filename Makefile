THEOS_PACKAGE_SCHEME = rootless
ARCHS = arm64

# This separately linked value API is explicitly gated on the Core RangeSet
# provider. It is not part of the default SwiftUI library or early launch.
ifeq ($(OMNIKIT_EXPERIMENTAL_TEXT_SELECTION),1)
ifneq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
$(error Text selection values require OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1)
endif
ifneq ($(OMNIKIT_EXPERIMENTAL_CORE_EXTRAS),1)
$(error Text selection values require OMNIKIT_EXPERIMENTAL_CORE_EXTRAS=1)
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
$(error Text selection values are limited to explicitly linked test clients)
endif
endif

ifeq ($(OMNIKIT_EXPERIMENTAL_EMBEDDED),1)
ifneq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
$(error Embedded libraries require OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1)
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
$(error Embedded libraries require explicit client linkage)
endif
# Keep the two install-name variants apart, including SwiftUI's dependency
# on Symbols. Theos can otherwise reuse an already linked library.
export THEOS_OBJ_DIR_NAME = obj-embedded$(_THEOS_OBJ_DIR_EXTENSION)
export OMNIKIT_SWIFT_INSTALL_DIR := @rpath
export OMNIKIT_SYMBOLS_INSTALL_NAME := @rpath/libOmniKitSymbols.dylib
endif

ifneq ($(filter 1,$(OMNIKIT_DIRECT_TEST)),)
TARGET := iphone:clang:16.5:16.0
else
TARGET := iphone:clang:16.5:15.0
endif


include $(THEOS)/makefiles/common.mk

TWEAK_NAME = OmniKit

OmniKit_FILES = $(shell find Tweaks/Compatibility/OmniKit -name '*.swift') $(shell find Tweaks/Compatibility/OmniKitC -name '*.m' -o -name '*.c' -o -name '*.mm' -o -name '*.cpp')
OmniKit_SWIFTFLAGS = -ITweaks/Compatibility/OmniKitC/include
OmniKit_CFLAGS = -fobjc-arc -ITweaks/Compatibility/OmniKitC/include

ifeq ($(OMNIKIT_DIRECT_TEST),1)
OmniKit_FILES += Tweaks/Compatibility/Symbols/Symbols.swift Tweaks/Compatibility/SwiftUI/SymbolContentTransition.swift tools/research/symbols-abi-probe/direct/Contract.swift
OmniKit_SWIFTFLAGS += -D OMNIKIT_DIRECT_TEST
OmniKit_FRAMEWORKS = SwiftUI
endif

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += Tweaks/Settings Tweaks/InstallFixes/AppStore Tweaks/InstallFixes/Installer
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
SUBPROJECTS += Tweaks/Compatibility/EarlyLaunch
endif
ifneq ($(filter 1,$(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH) $(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES)),)
SUBPROJECTS += Tweaks/Compatibility/SwiftDarwin Tweaks/Compatibility/Observation Tweaks/Compatibility/Symbols
after-stage::
	mkdir -p "$(THEOS_STAGING_DIR)/Library/OmniKit/Licenses"
	cp Tweaks/Compatibility/Observation/LICENSE.txt "$(THEOS_STAGING_DIR)/Library/OmniKit/Licenses/Swift-LICENSE.txt"
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
SUBPROJECTS += Tweaks/Compatibility/Synchronization Tweaks/Compatibility/DeveloperToolsSupport Tweaks/Compatibility/SwiftUI
ifneq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
SUBPROJECTS += Tweaks/Compatibility/SwiftCore/Metadata
endif
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_STATIC_ARRAYS),1)
ifneq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
$(error Static arrays require OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1)
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
$(error Static arrays are limited to explicitly linked test clients)
endif
after-stage::
	THEOS="$(THEOS)" bash Tweaks/Compatibility/SwiftCore/build-static-arrays.sh "$(THEOS_STAGING_DIR)/Library/OmniKit"
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_CONCURRENCY),1)
ifneq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
$(error Concurrency requires OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1)
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
$(error Concurrency is limited to explicitly linked test clients)
endif
after-stage::
	THEOS="$(THEOS)" bash Tweaks/Compatibility/Concurrency/build.sh "$(THEOS_STAGING_DIR)/Library/OmniKit"
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_FOUNDATION),1)
ifneq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
$(error Foundation requires OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1)
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
$(error Foundation is limited to explicitly linked test clients)
endif
after-stage::
	mkdir -p "$(THEOS_STAGING_DIR)/Library/OmniKit/Licenses"
	cp Tweaks/Compatibility/Foundation/LICENSE.md "$(THEOS_STAGING_DIR)/Library/OmniKit/Licenses/SwiftFoundation-LICENSE.md"
	THEOS="$(THEOS)" bash Tweaks/Compatibility/Foundation/build.sh "$(THEOS_STAGING_DIR)/Library/OmniKit"
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_UIKIT),1)
ifneq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
$(error UIKit requires OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1)
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
$(error UIKit is limited to explicitly linked test clients)
endif
after-stage::
	THEOS="$(THEOS)" bash Tweaks/Compatibility/UIKit/build.sh "$(THEOS_STAGING_DIR)/Library/OmniKit" "$(THEOS_OBJ_DIR)/arm64"
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_CORE_EXTRAS),1)
ifneq ($(OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES),1)
$(error Core extras require OMNIKIT_EXPERIMENTAL_COMPAT_LIBRARIES=1)
endif
ifeq ($(OMNIKIT_EXPERIMENTAL_EARLY_LAUNCH),1)
$(error Core extras are limited to explicitly linked test clients)
endif
after-stage::
	THEOS="$(THEOS)" bash Tweaks/Compatibility/SwiftCore/build-core-extras.sh "$(THEOS_STAGING_DIR)/Library/OmniKit"
ifeq ($(OMNIKIT_EXPERIMENTAL_TEXT_SELECTION),1)
	THEOS="$(THEOS)" bash Tweaks/Compatibility/SwiftUI/TextSelection/build.sh "$(THEOS_STAGING_DIR)/Library/OmniKit"
endif
endif
include $(THEOS_MAKE_PATH)/aggregate.mk
