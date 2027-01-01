override ARCHS := arm64
TARGET = iphone:clang:16.5:16.0
include $(THEOS)/makefiles/common.mk

# Use a distinct import name so the SDK's DeveloperToolsSupport overlay stays
# available. Consumers see the ABI of the iOS 17 resource value types.
LIBRARY_NAME = libOmniKitResources
libOmniKitResources_FILES = ImageResource.swift ColorResource.swift
libOmniKitResources_INSTALL_PATH = /Library/OmniKit
libOmniKitResources_SWIFTFLAGS = -module-name OmniKitResources \
    -Xfrontend -module-abi-name -Xfrontend DeveloperToolsSupport \
    -enable-library-evolution -swift-version 5
libOmniKitResources_LDFLAGS = -Wl,-install_name,@rpath/libOmniKitResources.dylib \
    -Wl,-exported_symbols_list,$(CURDIR)/exports.txt

include $(THEOS_MAKE_PATH)/library.mk
