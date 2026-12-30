TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = FlightboxPrefs
FlightboxPrefs_FILES = FXPrefs.m
FlightboxPrefs_FRAMEWORKS = UIKit
FlightboxPrefs_PRIVATE_FRAMEWORKS = Preferences
FlightboxPrefs_INSTALL_PATH = /Library/PreferenceBundles
FlightboxPrefs_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk
