include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = libswift_errno libswift_signal libswift_stdio

$(foreach name,$(LIBRARY_NAME),$(eval $(name)_FILES = Reexport.c))
$(foreach name,$(LIBRARY_NAME),$(eval $(name)_INSTALL_PATH = /Library/OmniKit))
OMNIKIT_SWIFT_INSTALL_DIR ?= /usr/lib/swift
$(foreach name,$(LIBRARY_NAME),$(eval $(name)_LDFLAGS = -Wl,-reexport_library,$(SYSROOT)/usr/lib/swift/libswiftDarwin.tbd -Wl,-install_name,$(OMNIKIT_SWIFT_INSTALL_DIR)/$(name).dylib))

include $(THEOS_MAKE_PATH)/library.mk
