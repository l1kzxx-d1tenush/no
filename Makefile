TARGET := iphone:clang:latest:11.0
ARCHS := arm64

include $(THEOS)/makefiles/common.mk

LIBRARY_NAME = MCModMenu
MCModMenu_FILES = Tweak.mm ModMenu.mm GameCore.cpp
MCModMenu_FRAMEWORKS = UIKit Foundation QuartzCore
MCModMenu_CFLAGS = -fobjc-arc -std=gnu++17 -Wno-deprecated-declarations

include $(THEOS_MAKE_PATH)/library.mk
