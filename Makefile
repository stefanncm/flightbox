TARGET := iphone:clang:16.5:15.0
# A12 and newer need the new arm64e ABI, which only Xcode on macOS makes. Packages to install come
# from the GitHub workflow; a Linux build is only a compile check.
ARCHS = arm64 arm64e
INSTALL_TARGET_PROCESSES = SpringBoard
THEOS_PACKAGE_SCHEME ?= rootless

include $(THEOS)/makefiles/common.mk

FX_VERSION := $(shell sed -n 's/^Version: //p' control)

TWEAK_NAME = Flightbox
Flightbox_FILES = Tweak.m FXRecord.m FXDescribe.m FXFingers.m FXHome.m
Flightbox_CFLAGS = -fobjc-arc -O2 -DFX_VERSION='"$(FX_VERSION)"'
Flightbox_FRAMEWORKS = UIKit QuartzCore CoreGraphics

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += prefs module
include $(THEOS_MAKE_PATH)/aggregate.mk
