#import "FXShared.h"

// Nothing here may ask UIKit anything: this runs while the app is still being loaded.
__attribute__((constructor)) static void Start(void) {
    @autoreleasepool {
        NSBundle *b = NSBundle.mainBundle; NSString *k = b.bundleIdentifier;
        if (!k) return;
        if ([k isEqualToString:@"com.apple.springboard"]) { FXStartHome(); return; }
        if ([k hasPrefix:@"com.opa334.Dopamine"]) return;   // from there tweaks are turned off, whatever they do
        if (![b.bundlePath hasSuffix:@".app"] && ![b.bundlePath hasSuffix:@".appex"]) return;   // no daemons
        // What is typed must never get into a report: not the keyboards of others, nor where iOS asks for the passcode.
        if ([[b.infoDictionary[@"NSExtension"] valueForKey:@"NSExtensionPointIdentifier"] isEqual:@"com.apple.keyboard-service"]) return;
        if ([@[ @"com.apple.CoreAuthUI", @"com.apple.PassbookUIService", @"com.apple.AuthKitUIService" ] containsObject:k]) return;
        FXStartRecorder();
    }
}
