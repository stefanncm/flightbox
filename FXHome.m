// The floating circle, and the report. Only in SpringBoard.
#import "FXShared.h"
#import <dlfcn.h>

static int Views(UIView *v) { int n = 1; for (UIView *k in v.subviews) n += Views(k); return n; }

// Class names, sizes and materials only: never a text or a picture from the screen.
static NSString *Text(void) {
    NSMutableString *s = [NSMutableString stringWithFormat:@"Flightbox %s, iOS %@, screen %@ @%.0fx, dark %d\n", FX_VERSION, UIDevice.currentDevice.systemVersion, NSStringFromCGSize(UIScreen.mainScreen.bounds.size), UIScreen.mainScreen.scale, UIScreen.mainScreen.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark];
    @try { [NSNotificationCenter.defaultCenter postNotificationName:kFXNotes object:s]; } @catch (NSException *e) { [s appendFormat:@"\nnotes: %@ %@\n", e.name, e.reason]; }
    NSArray *windows = FXWindows();
    NSArray *over = @[ @"ControlCenter", @"CCUI", @"CoverSheet", @"Banner", @"Notif", @"BN" ], *home = @[ @"HomeScreen", @"Library", @"Folder", @"ContextMenu", @"Switcher", @"Transient", @"Alert", @"Modal" ];
    BOOL (^has)(UIWindow *, NSArray *) = ^BOOL(UIWindow *w, NSArray *names) {
        NSString *all = [NSStringFromClass(w.class) stringByAppendingString:NSStringFromClass(w.rootViewController.class) ?: @""];
        for (NSString *n in names) if ([all containsString:n]) return YES;
        return NO;
    };
    BOOL (^shown)(UIWindow *) = ^BOOL(UIWindow *w) { return !w.hidden && w.alpha >= .01; };
    // The Home Screen itself only when nothing lies over it.
    BOOL covered = NO;
    for (UIWindow *w in windows) if (shown(w) && has(w, over)) covered = YES;
    for (UIWindow *w in windows) {
        [s appendFormat:@"\n-- window %@ level %.0f root %@ views %d alpha %.2f\n", NSStringFromClass(w.class), w.windowLevel, w.rootViewController.class, Views(w), w.alpha];
        if (!shown(w) || !has(w, covered ? over : home)) continue;
        NSString *d = FXDescribe(w);
        [s appendString:d.length > 90000 ? [d substringToIndex:90000] : d];
    }
    return s;
}

// The recorder, switched on in Settings: a small circle that floats over everything. A touch starts iOS's own screen
// recording and writes down what moves; a second touch, or thirty seconds, ends both, and what is on the screen is added,
// all of it to paste. It can be pushed aside, and a long press opens these settings.
#define kRecord 30
static const CGFloat kCircle = 48;   // 8 mm at 460 pixels to the inch
@interface FXPillWindow : UIWindow   // only as large as the circle: nothing beside it loses its touches
@end
@implementation FXPillWindow
- (BOOL)_shouldCreateContextAsSecure { return YES; }   // or the Lock Screen would hide it
- (BOOL)canBecomeKeyWindow { return NO; }
@end

@interface FXRecorder : NSObject
@end
@implementation FXRecorder { FXPillWindow *_window; UIView *_pill, *_dot; UILabel *_text; UINotificationFeedbackGenerator *_done; UIImpactFeedbackGenerator *_go; int _turn; CGPoint _from; BOOL _saving, _video; NSString *_film; CFTimeInterval _began; }

// A number while it runs, else a dot; the words are for VoiceOver.
- (void)say:(NSString *)t number:(int)n dot:(UIColor *)c {
    _text.text = n > 0 ? [NSString stringWithFormat:@"%d", n] : @""; _dot.hidden = n > 0; _dot.backgroundColor = c; _pill.accessibilityLabel = t;
    _pill.layer.borderColor = (FXRecording ? UIColor.systemRedColor : [UIColor colorWithWhite:1 alpha:.3]).CGColor; _pill.layer.borderWidth = FXRecording ? 1.5 : .7;
}
- (void)rest { [self say:@"Record" number:0 dot:UIColor.systemRedColor]; }

// iOS's own screen recording, the one of Control Center, which runs in SpringBoard too. It goes to Photos. One that was
// started there, or a screen that is mirrored, is left alone.
static id Films(void) {
    Class c = NSClassFromString(@"RPScreenRecorder"); SEL s = NSSelectorFromString(@"sharedRecorder");
    if (!c) { dlopen("/System/Library/Frameworks/ReplayKit.framework/ReplayKit", RTLD_LAZY); c = NSClassFromString(@"RPScreenRecorder"); }
    return [c respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(c, s) : nil;
}
- (void)film {
    _video = NO; _film = @"not asked"; _began = CACurrentMediaTime();
    if (UIScreen.mainScreen.isCaptured) { _film = @"left alone, the screen was recorded or mirrored already"; return; }
    @try {
        id r = Films(); SEL s = NSSelectorFromString(@"startSystemRecordingWithMicrophoneEnabled:handler:"), end = NSSelectorFromString(@"stopSystemRecording:");
        if (![r respondsToSelector:s] || ![r respondsToSelector:end]) { _film = @"this iOS has no such command"; return; }
        int mine = _turn; _video = YES; _film = @"asked, no answer";
        void (^done)(NSError *) = ^(NSError *e) { dispatch_async(dispatch_get_main_queue(), ^{
            if (mine != self->_turn) { if (!e) [self cut]; return; }   // stopped before it had begun
            self->_film = e ? [NSString stringWithFormat:@"failed: %@ %ld %@", e.domain, (long)e.code, e.localizedDescription] : [NSString stringWithFormat:@"began at %.0f", (CACurrentMediaTime() - self->_began) * 1000];
            if (e) self->_video = NO;
            FXRec([@"video " stringByAppendingString:self->_film]);
        }); };
        ((void (*)(id, SEL, BOOL, id))objc_msgSend)(r, s, NO, done);
    } @catch (NSException *e) { _video = NO; _film = [NSString stringWithFormat:@"%@ %@", e.name, e.reason]; }
}
- (void)cut {
    @try { ((void (*)(id, SEL, id))objc_msgSend)(Films(), NSSelectorFromString(@"stopSystemRecording:"), ^(NSError *e) {}); } @catch (NSException *e) {}
}
- (void)unfilm { if (!_video) return; _video = NO; [self cut]; }

- (void)show:(BOOL)on {
    if (!on) {
        _turn++; _saving = NO; [self unfilm]; if (FXRecording) { FXRecordStop(); FXRecordEnd(); }
        UIWindow *w = _window; _window = nil;
        [UIView animateWithDuration:.25 animations:^{ w.alpha = 0; } completion:^(BOOL f) { w.hidden = YES; }];
        return;
    }
    if (_window) return;
    UIWindowScene *scene = nil; CGFloat top = 0;
    for (UIWindow *w in FXWindows()) { top = MAX(top, w.safeAreaInsets.top); if (w.windowScene && [NSStringFromClass(w.class) isEqualToString:@"SBHomeScreenWindow"]) scene = w.windowScene; }
    if (!scene) for (UIScene *s in UIApplication.sharedApplication.connectedScenes) if ([s isKindOfClass:UIWindowScene.class] && ((UIWindowScene *)s).screen == UIScreen.mainScreen) { scene = (UIWindowScene *)s; break; }
    if (!scene) return;
    _window = [[FXPillWindow alloc] initWithWindowScene:scene];
    CGSize z = UIScreen.mainScreen.bounds.size;
    _window.frame = CGRectMake((z.width - kCircle) / 2, MAX(top, 20) + 4, kCircle, kCircle); _window.windowLevel = 1100; _window.backgroundColor = UIColor.clearColor;
    _pill = [[UIView alloc] initWithFrame:_window.bounds]; _pill.backgroundColor = [UIColor colorWithWhite:0 alpha:.82]; _pill.layer.cornerRadius = kCircle / 2;
    _dot = [[UIView alloc] initWithFrame:CGRectMake(kCircle / 2 - 7, kCircle / 2 - 7, 14, 14)]; _dot.layer.cornerRadius = 7;
    _text = [[UILabel alloc] initWithFrame:_pill.bounds]; _text.textAlignment = NSTextAlignmentCenter; _text.textColor = UIColor.whiteColor; _text.font = [UIFont monospacedDigitSystemFontOfSize:18 weight:UIFontWeightSemibold];
    [_pill addSubview:_dot]; [_pill addSubview:_text]; [_window addSubview:_pill];
    _pill.isAccessibilityElement = YES; _pill.accessibilityTraits = UIAccessibilityTraitButton;
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(pressed:)];
    [_pill addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped)]];
    [_pill addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(moved:)]]; [_pill addGestureRecognizer:press];
    _go = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy]; _done = [UINotificationFeedbackGenerator new];
    [self rest];
    _window.hidden = NO;
}

- (void)moved:(UIPanGestureRecognizer *)g {   // the finger stays at the same spot of the circle
    CGPoint p = [g locationInView:nil], c = _window.center; CGSize z = UIScreen.mainScreen.bounds.size;
    if (g.state == UIGestureRecognizerStateBegan) { _from = p; return; }
    if (g.state != UIGestureRecognizerStateChanged) return;
    _window.center = CGPointMake(MIN(MAX(c.x + p.x - _from.x, 30), z.width - 30), MIN(MAX(c.y + p.y - _from.y, 45), z.height - 45));
}

- (void)pressed:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
    NSURL *u = [NSURL URLWithString:@"prefs:root=Flightbox"];
    Class c = NSClassFromString(@"LSApplicationWorkspace"); SEL one = NSSelectorFromString(@"defaultWorkspace"), open = NSSelectorFromString(@"openSensitiveURL:withOptions:");
    id w = [c respondsToSelector:one] ? ((id (*)(id, SEL))objc_msgSend)(c, one) : nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{   // asked from the main thread it could wait for itself
        @try { if ([w respondsToSelector:open]) ((BOOL (*)(id, SEL, id, id))objc_msgSend)(w, open, u, nil); } @catch (NSException *e) {}
    });
}

- (void)tapped { if (_saving) return; if (FXRecording) [self finish]; else [self start]; }
- (void)start {
    int mine = ++_turn;
    FXRecordBegin();
    [self film];
    [_go impactOccurred]; [_done prepare];
    for (int i = 0; i <= kRecord; i++) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, i * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (mine != self->_turn || !FXRecording) return;
        FXRecordFront();
        if (i == kRecord) [self finish]; else [self say:[NSString stringWithFormat:@"Stop, %d", kRecord - i] number:kRecord - i dot:UIColor.systemRedColor];
    });
}
- (void)finish {
    int mine = ++_turn;
    [self unfilm]; _saving = YES; NSString *film = _film;
    FXRecordStop();
    [self say:@"Saving" number:0 dot:UIColor.systemYellowColor];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (FXScreenshotPage() ? 25 : 8) * NSEC_PER_SEC / 10), dispatch_get_main_queue(), ^{
        if (mine != self->_turn) return;
        NSString *own = nil, *text = nil;
        @try { own = FXRecordEnd(); text = Text(); } @catch (NSException *e) { own = [NSString stringWithFormat:@"%@\n%@ %@", own, e.name, e.reason]; }
        NSOrderedSet *apps = FXRecordApps(); NSDate *since = FXRecordSince(); __block BOOL over = NO;
        void (^done)(BOOL) = ^(BOOL good) {   // on the main thread, once
            if (over || mine != self->_turn) return;
            over = YES; self->_saving = NO;
            [self->_done notificationOccurred:good ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeError];
            [self say:good ? @"Copied" : @"Failed" number:0 dot:good ? UIColor.systemGreenColor : UIColor.systemOrangeColor];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (mine == self->_turn) [self rest]; });
        };
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ @autoreleasepool {
            BOOL good = NO, clipped = NO;
            @try {
                NSString *others = FXRecordOthers(apps, since, &clipped), *all = [NSString stringWithFormat:@"%@\nvideo %@\n%@%@\n", text, film, own, others];
                // The last one also as a file, for Filza.
                [all writeToFile:@"/var/mobile/Documents/flightbox-last.txt" atomically:YES encoding:NSUTF8StringEncoding error:nil];
                if (!clipped) UIPasteboard.generalPasteboard.string = all;
                good = YES;
            } @catch (NSException *e) {}
            dispatch_async(dispatch_get_main_queue(), ^{ done(good); });
        } });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 12 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ done(NO); });   // whatever it waits for, the circle can be used again
    });
}
@end

static id Read(NSString *key) { return CFBridgingRelease(CFPreferencesCopyValue((__bridge CFStringRef)key, (__bridge CFStringRef)kFXDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)); }
static void Keep(NSString *key, id value) {
    CFPreferencesSetValue((__bridge CFStringRef)key, (__bridge CFPropertyListRef)value, (__bridge CFStringRef)kFXDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    CFPreferencesSynchronize((__bridge CFStringRef)kFXDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
}
static void Recorder(void) {
    static FXRecorder *one; if (!one) { one = [FXRecorder new]; FXRecordStop(); }   // it may have been on when SpringBoard was closed
    CFPreferencesSynchronize((__bridge CFStringRef)kFXDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    id v = Read(@"recorder");
    @try { [one show:[v respondsToSelector:@selector(boolValue)] && [v boolValue]]; } @catch (NSException *e) {}
}

// Should SpringBoard end twice in a row within ten seconds of the circle being there, it stays away until it is switched on anew.
void FXStartHome(void) {
    notify_post(kFXFresh);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{   // the screen has to be there first
        id n = Read(@"starts"); int before = [n isKindOfClass:NSNumber.class] ? [n intValue] : 0;
        if (before >= 2) { Keep(@"recorder", @NO); Keep(@"starts", @0); }
        else {
            Keep(@"starts", @(before + 1));
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ Keep(@"starts", @0); });
        }
        Recorder();
        int token; notify_register_dispatch(kFXChanged, &token, dispatch_get_main_queue(), ^(int t) { Recorder(); });
    });
}
