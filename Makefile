export TARGET := iphone:clang:latest:15.0
export ARCHS = arm64
# export THEOS_PACKAGE_SCHEME = rootless

INSTALL_TARGET_PROCESSES = Threads
# Package version for the .deb comes from TPVersion.h, so Sileo/Zebra show the real version
# (the control file's Version line is left alone and no longer used for it).
PACKAGE_VERSION := $(shell sed -n 's/.*TP_VERSION @"\(.*\)".*/\1/p' TPVersion.h)

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ThreadsPulse
ThreadsPulse_FILES = Tweak.x TPLocalization.m TPPrefs.m TPURLCleaner.m TPDownloader.m TPHUD.m TPCapsule.m TPAuthorInfo.m TPAuthorStatsViewController.m TPUI.m TPSettingsViewController.m TPWelcomeViewController.m TPSideloadFix.m TPUpdateChecker.m TPDownloadManager.m TPLog.m TPFont.m TPGlass.x
ThreadsPulse_CFLAGS = -Ivendor/libvpx/include -Ivendor/dav1d/include -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable
ThreadsPulse_FRAMEWORKS = UIKit Photos UserNotifications AVFoundation VideoToolbox CoreMedia UniformTypeIdentifiers SafariServices Security ImageIO QuickLook CoreText
ThreadsPulse_LDFLAGS = -Lvendor/libvpx/lib -Lvendor/dav1d/lib -lvpx -ldav1d
ThreadsPulse_LOGOS_DEFAULT_GENERATOR = internal

include $(THEOS_MAKE_PATH)/tweak.mk
