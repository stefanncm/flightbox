TARGET := iphone:clang:16.5:15.0
ARCHS = arm64 arm64e

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = FlightboxModule
FlightboxModule_FILES = FXModule.m
FlightboxModule_FRAMEWORKS = UIKit
FlightboxModule_PRIVATE_FRAMEWORKS = ControlCenterUIKit
FlightboxModule_INSTALL_PATH = /Library/ControlCenter/Bundles
FlightboxModule_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/bundle.mk
