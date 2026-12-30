// The recorder: for up to thirty seconds everything that moves, comes, goes or fades is written down, with the fingers and
// what other tweaks say themselves. It runs in SpringBoard (Home and Lock Screen, banners, Control Center, folders, the
// frames of widgets), in the app that is open (bars, buttons, menus, sheets) and in iOS's helpers (share sheet, search,
// the page of a screenshot); SpringBoard puts all of it together.
// Places, sizes, colours, glass and class names. Of texts only what is written on buttons, tabs, menus and badges, never
// what is in a field, a message or a notification, and nothing of keyboards or the passcode.
#import "FXShared.h"

#define kRecordState "com.stefanncm.flightbox.record"   // 1 while it runs
#define kShot "com.stefanncm.flightbox.shot"   // how far it came in the page of a screenshot, in bits
#define kFile @"flightbox-record.txt"
#define kMost 400000

BOOL FXRecording;
static NSMutableString *sText; static CFTimeInterval sBegan; static int sLines, sMoved;   // moved: not what was there from the start
static BOOL sHome, sShot, sHelper;   // SpringBoard; the page of a screenshot; one of iOS's helpers

// States of notifications are what every process may read and write, whatever else it is kept from.
static uint64_t FXGet(const char *n) { int t; uint64_t s = 0; if (notify_register_check(n, &t) != NOTIFY_STATUS_OK) return 0; notify_get_state(t, &s); notify_cancel(t); return s; }
static void FXSet(const char *n, uint64_t s) { static int t; static BOOL have; if (!have) have = notify_register_check(n, &t) == NOTIFY_STATUS_OK; if (have) notify_set_state(t, s); }   // only for kShot: it lasts as long as someone is registered

void FXRec(NSString *line) {
    if (!FXRecording || !NSThread.isMainThread || sText.length > kMost) return;
    [sText appendFormat:@"%.0f %@\n", (CACurrentMediaTime() - sBegan) * 1000, line]; sLines++;
}

// ------------------------------------------------------------ what moves ---

@interface FXSeen : NSObject { @public int number, scan; CGRect frame; CGPoint origin; float alpha, round, push, shift; BOOL hidden, closed, live, named; NSString *kind, *text; uint32_t back, line, ink; float edge, shade, weight; const void *picture; NSString *way; }
@property (nonatomic, weak) FXSeen *parent;
@end
@implementation FXSeen
@end

static NSMapTable<UIView *, FXSeen *> *sKnown; static NSMutableSet<FXSeen *> *sLive;
static int sNumber, sScan, sLeft;

static BOOL Secret(NSString *k) {
    for (NSString *n in @[ @"Keyboard", @"UIKB", @"Passcode", @"NumberPad", @"Prediction", @"Candidate", @"Autocorrect", @"FXPillWindow" ]) if ([k containsString:n]) return YES;
    return NO;
}
static NSString *N(CGFloat x) { return [NSString stringWithFormat:fabs(x - round(x)) < .05 ? @"%.0f" : @"%.1f", x]; }
static NSString *Name(FXSeen *s) {   // the first time with its class and what it is in
    if (s->named) return [NSString stringWithFormat:@"%d", s->number];
    s->named = YES;
    NSMutableString *n = [NSMutableString stringWithFormat:@"%d=%@", s->number, s->kind]; int i = 0;
    for (FXSeen *p = s.parent; p && i < 3; p = p.parent, i++) { [n appendFormat:@"<%@", p->named ? [NSString stringWithFormat:@"%d", p->number] : p->kind]; if (p->named) break; }
    return n;
}

// How it looks.
static uint32_t Pack(CGColorRef c) {   // as rrggbbaa, 0: none
    if (!c) return 0;
    size_t n = CGColorGetNumberOfComponents(c); const CGFloat *k = CGColorGetComponents(c); if (!k || n < 2) return 1;
    CGFloat q[4] = { k[0], n >= 4 ? k[1] : k[0], n >= 4 ? k[2] : k[0], k[n - 1] }; uint32_t v = 0;
    for (int i = 0; i < 4; i++) v = v << 8 | (uint32_t)lround(MIN(MAX(q[i], 0), 1) * 255);
    return q[3] < .004 ? 0 : v;
}
static BOOL Far(uint32_t a, uint32_t b) { for (int i = 0; i < 32; i += 8) if (abs((int)(a >> i & 255) - (int)(b >> i & 255)) > 5) return YES; return NO; }
static NSString *Hex(uint32_t c) { return c ? [NSString stringWithFormat:@"#%08x", c] : @"none"; }
static BOOL IsButton(UIView *v, NSString *k) {
    if ([v isKindOfClass:UITextField.class] || [v isKindOfClass:UITextView.class]) return NO;
    if ([v isKindOfClass:UIControl.class]) return YES;
    for (NSString *n in @[ @"Button", @"TabBar", @"Segment", @"ContextMenu", @"EditMenu", @"AlertControllerAction", @"Badge", @"RGWord" ]) if ([k containsString:n]) return YES;
    return NO;
}
static NSString *Symbol(UIImage *i) { if (i.isSymbolImage) @try { return [i.imageAsset valueForKey:@"assetName"]; } @catch (NSException *e) {} return nil; }
static NSString *Written(UIView *v) {
    NSString *t = [v isKindOfClass:UILabel.class] ? ((UILabel *)v).text : nil;
    if (!t.length) return nil;
    t = [t stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    return t.length > 40 ? [[t substringToIndex:40] stringByAppendingString:@"..."] : t;
}
static void Looks(UIView *v, CALayer *l, CALayer *p, FXSeen *s, BOOL is, BOOL button, NSMutableString *c) {
    uint32_t back = Pack(p.backgroundColor), line = p.borderWidth > 0 ? Pack(p.borderColor) : 0, ink = 0;
    if ([v isKindOfClass:UILabel.class]) ink = Pack(((UILabel *)v).textColor.CGColor);
    else if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image.renderingMode != UIImageRenderingModeAlwaysOriginal) ink = Pack(v.tintColor.CGColor);
    float edge = p.borderWidth, shade = p.shadowOpacity, weight = 0;
    static Class glass; if (!glass) glass = NSClassFromString(@"MTMaterialView");
    if (glass && [v isKindOfClass:glass]) @try { weight = [[v valueForKey:@"weighting"] floatValue]; } @catch (NSException *e) {}
    id in = l.contents; const void *picture = in && CFGetTypeID((__bridge CFTypeRef)in) == CGImageGetTypeID() ? (__bridge const void *)in : NULL;
    NSMutableString *way = nil;   // what is laid over it
    if (l.compositingFilter || l.filters.count || l.mask) {
        way = [NSMutableString new];
        if (l.compositingFilter) [way appendFormat:@" %@", l.compositingFilter];
        for (id o in l.filters) { [way appendFormat:@" %@", [o respondsToSelector:@selector(name)] ? [o name] : @"?"]; @try { NSNumber *r = [o valueForKey:@"inputRadius"]; if ([r isKindOfClass:NSNumber.class]) [way appendFormat:@" %.1f", r.floatValue]; } @catch (NSException *e) {} }
        if (l.filters.count) @try { id m = [l.filters[0] valueForKey:@"inputColorMatrix"]; if ([m isKindOfClass:NSValue.class]) [way appendFormat:@" matrix %lx", (unsigned long)[m hash] & 0xFFFF]; } @catch (NSException *e) {}
        if (l.mask) [way appendString:@" masked"];
    }
    if ([v isKindOfClass:UIVisualEffectView.class] && ((UIVisualEffectView *)v).effect) { if (!way) way = [NSMutableString new]; [way appendFormat:@" %@", NSStringFromClass(((UIVisualEffectView *)v).effect.class)]; }
    NSString *text = button ? Written(v) : nil;
    if (!is) {
        if (Far(back, s->back)) [c appendFormat:@" back %@", Hex(back)]; else back = s->back;
        if (Far(ink, s->ink)) [c appendFormat:@" colour %@", Hex(ink)]; else ink = s->ink;
        if (Far(line, s->line)) [c appendFormat:@" border %@", Hex(line)]; else line = s->line;
        if (fabsf(edge - s->edge) > .2) [c appendFormat:@" border width %.1f", edge]; else edge = s->edge;
        if (fabsf(shade - s->shade) > .03) [c appendFormat:@" shadow %.2f", shade]; else shade = s->shade;
        if (fabsf(weight - s->weight) > .03) [c appendFormat:@" glass %.2f", weight]; else weight = s->weight;
        if (way != s->way && ![way isEqualToString:s->way]) [c appendFormat:@" effects%@", way ?: @" none"];
        if (picture != s->picture) [c appendFormat:@" picture %@", !picture ? @"gone" : ([v isKindOfClass:UIImageView.class] ? Symbol(((UIImageView *)v).image) : nil) ?: @"new"];
        if (text != s->text && ![text isEqualToString:s->text]) [c appendFormat:@" \"%@\"", text ?: @""];
    } else {
        if (back) [c appendFormat:@" back %@", Hex(back)];
        if (ink) [c appendFormat:@" colour %@", Hex(ink)];
        if (weight) [c appendFormat:@" glass %.2f", weight];
        if (way) [c appendFormat:@" effects%@", way];
        if ([v isKindOfClass:UIImageView.class] && Symbol(((UIImageView *)v).image)) [c appendFormat:@" symbol %@", Symbol(((UIImageView *)v).image)];
        if (text) [c appendFormat:@" \"%@\"", text];
    }
    s->back = back; s->ink = ink; s->line = line; s->edge = edge; s->shade = shade; s->weight = weight; s->way = way; s->picture = picture; s->text = text;
}

static void Look(UIView *v, FXSeen *parent, BOOL first, BOOL fresh, BOOL button, int deep, NSMutableArray *out) {
    if (deep > 45 || sLeft-- <= 0) return;
    CALayer *l = v.layer, *p = l.animationKeys.count ? l.presentationLayer ?: l : l;
    int mods = 0; if (p != l) FXModified(l, &mods);   // those are written down on their own, and already in the presentation layer
    CGRect f = (mods ? l : p).frame; CGPoint o = p.bounds.origin; float a = p.opacity, r = p.cornerRadius, push = p.sublayerTransform.m42; BOOL h = p.hidden;
    FXSeen *s = [sKnown objectForKey:v]; BOOL is = NO;
    if (!s) {
        NSString *k = NSStringFromClass(v.class);
        if (Secret(k)) return;
        s = [FXSeen new]; s->number = ++sNumber; s->kind = k; s->live = YES; is = YES;
        [sKnown setObject:s forKey:v]; [sLive addObject:s];
    } else if (!s->live) { s->live = is = YES; [sLive addObject:s]; }
    s.parent = parent;
    button = IsButton(v, s->kind) || (button && ![v isKindOfClass:UITextField.class] && ![v isKindOfClass:UITextView.class]);
    NSMutableString *looks = [NSMutableString new]; Looks(v, l, p, s, is, button, looks);
    if (is) {
        // All that is new, but of what comes in one piece only the first and what is written on it. At the start the buttons.
        if ((!first && !fresh) || (s->text && !h)) [out addObject:[NSString stringWithFormat:@"%@%@ at %@ %@ %@x%@%@%@", first ? @"" : @"+", Name(s), N(f.origin.x), N(f.origin.y), N(f.size.width), N(f.size.height), h || a < .01 ? @" unseen" : @"", looks]];
        fresh = YES;
    } else {
        NSMutableString *c = [NSMutableString new];
        if (fabs(f.origin.x - s->frame.origin.x) >= .5) [c appendFormat:@" x%@", N(f.origin.x)]; else f.origin.x = s->frame.origin.x;
        if (fabs(f.origin.y - s->frame.origin.y) >= .5) [c appendFormat:@" y%@", N(f.origin.y)]; else f.origin.y = s->frame.origin.y;
        if (fabs(f.size.width - s->frame.size.width) >= .5) [c appendFormat:@" w%@", N(f.size.width)]; else f.size.width = s->frame.size.width;
        if (fabs(f.size.height - s->frame.size.height) >= .5) [c appendFormat:@" h%@", N(f.size.height)]; else f.size.height = s->frame.size.height;
        if (hypot(o.x - s->origin.x, o.y - s->origin.y) >= .5) [c appendFormat:@" scrolled %@,%@", N(o.x), N(o.y)]; else o = s->origin;
        if (fabsf(push - s->push) >= .5) [c appendFormat:@" pushed %@", N(push)]; else push = s->push;
        int many = 0; float shift = FXModified(l, &many);
        if (fabsf(shift - s->shift) >= .5) { [c appendFormat:@" shown lower by %@", N(shift)]; s->shift = shift; }
        if (fabsf(a - s->alpha) >= .03 || (a < .01) != (s->alpha < .01)) [c appendFormat:@" a%.2f", a]; else a = s->alpha;
        if (fabsf(r - s->round) >= .5) [c appendFormat:@" r%@", N(r)]; else r = s->round;
        if (h != s->hidden) [c appendString:h ? @" hidden" : @" shown"];
        [c appendString:looks];
        if (c.length) [out addObject:[Name(s) stringByAppendingString:c]];
    }
    s->frame = f; s->origin = o; s->alpha = a; s->round = r; s->push = push; s->hidden = h; s->scan = sScan;
    s->closed = h || a < .01;
    if (s->closed) return;
    for (UIView *k in v.subviews) Look(k, s, first, fresh, button, deep + 1, out);
}

@interface FXRecordTick : NSObject
@end
static CADisplayLink *sLink;
@implementation FXRecordTick
+ (void)tick:(CADisplayLink *)link {
    static int wait; if (sScan && wait-- > 0) return;
    CFTimeInterval t = CACurrentMediaTime(); BOOL first = !sScan++; sLeft = 4000;
    @autoreleasepool { @try {
        NSMutableArray *out = [NSMutableArray new];
        for (UIWindow *w in FXWindows()) Look(w, nil, first, NO, NO, 0, out);
        // What was there and isn't, unless what it was in is gone or out of sight itself.
        if (sLeft > 0) for (FXSeen *s in sLive.allObjects) if (s->scan != sScan) {
            FXSeen *p = s.parent;
            if (p && p->scan == sScan && p->closed) continue;
            s->live = NO; [sLive removeObject:s];
            if (!p || p->scan == sScan) [out addObject:[@"-" stringByAppendingString:Name(s)]];
        }
        if (out.count) { FXRec([out componentsJoinedByString:@"; "]); if (!first) sMoved++; }
        [NSNotificationCenter.defaultCenter postNotificationName:kFXLook object:nil];
    } @catch (NSException *e) {} }
    // It must not make things stutter that don't: at most a quarter of the time goes into looking.
    wait = (int)((CACurrentMediaTime() - t) * 1000 / 4);
}
@end

static void Begin(void) {
    if (FXRecording) return;
    sText = [NSMutableString new]; sLines = sMoved = 0; sBegan = CACurrentMediaTime(); sKnown = [NSMapTable weakToStrongObjectsMapTable]; sLive = [NSMutableSet new]; sNumber = sScan = 0;
    FXRecording = YES;
    FXStartFingers();
    @try { [NSNotificationCenter.defaultCenter postNotificationName:kFXBegan object:nil]; } @catch (NSException *e) {}
    sLink = [CADisplayLink displayLinkWithTarget:FXRecordTick.class selector:@selector(tick:)];
    [sLink addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}
static NSString *End(void) {
    if (!FXRecording) return nil;
    [sLink invalidate]; sLink = nil; FXRecording = NO;
    @try { [NSNotificationCenter.defaultCenter postNotificationName:kFXEnded object:nil]; } @catch (NSException *e) {}
    NSString *s = [NSString stringWithFormat:@"-- recorded by %@ from %.3f, %d lines, %d looks%@\n%@", NSBundle.mainBundle.bundleIdentifier, sBegan, sLines, sScan, sText.length > kMost ? @", full" : @"", sText];
    sText = nil; sKnown = nil; sLive = nil;
    return s;
}

// ---------------------------------------------------------------- the app ---

// The page of a screenshot is a process of its own that gave nothing at first: how far it came is told in single bits, which
// need no file, and its part is also laid on the clipboard: if no file of it is found, the report leaves that there.
static void Mark(int bit) { if (sShot) @try { uint64_t s = FXGet(kShot); if (!(s >> bit & 1)) FXSet(kShot, s | 1ULL << bit); } @catch (NSException *e) {} }

static BOOL Shown(void) {   // helpers wait in the background with their pages ready
    UIApplication *a = UIApplication.sharedApplication;
    if (a.applicationState == UIApplicationStateActive) return YES;
    for (UIScene *s in a.connectedScenes) if (s.activationState == UISceneActivationStateForegroundActive || s.activationState == UISceneActivationStateForegroundInactive) return YES;
    return NO;
}
static NSString *Notes(void) {   // how things are built here, put before what moved
    NSMutableString *s = [NSMutableString stringWithFormat:@"Flightbox %s, iOS %@, %@, screen %@ @%.0fx, dark %d\n", FX_VERSION, UIDevice.currentDevice.systemVersion, NSBundle.mainBundle.bundleIdentifier,
        NSStringFromCGSize(UIScreen.mainScreen.bounds.size), UIScreen.mainScreen.scale, UIScreen.mainScreen.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark];
    @try { [NSNotificationCenter.defaultCenter postNotificationName:kFXNotes object:s]; } @catch (NSException *e) { [s appendFormat:@"\nnotes: %@ %@\n", e.name, e.reason]; }
    for (UIWindow *w in FXWindows()) @try {
        NSString *k = NSStringFromClass(w.class); if (Secret(k) || w.hidden) continue;
        [s appendFormat:@"\n-- window %@ level %.0f root %@\n%@%@", k, w.windowLevel, w.rootViewController.class, FXDescribe(w), FXItems(w)];
    } @catch (NSException *e) {}
    if (sShot) @try { [s appendFormat:@"\nclasses\n%@\n", FXClassNames(@"SSS")]; } @catch (NSException *e) {}
    return s;
}
static BOOL sAsked;
static void Hand(void) {
    BOOL moved = sMoved > 0, asked = sAsked; NSString *s = End(); sAsked = NO;
    if (!s && !(sShot && asked && Shown())) return;
    if (s && sHelper && !moved && !Shown()) return;   // one that waits, unseen
    Mark(7);
    if (!s) s = [NSString stringWithFormat:@"-- recorded by %@: only the page, nothing of what moved\n", NSBundle.mainBundle.bundleIdentifier];
    @try { s = [NSString stringWithFormat:@"%@\n%@", Notes(), s]; } @catch (NSException *e) { s = [NSString stringWithFormat:@"%@ %@\n%@", e.name, e.reason, s]; }
    if (sShot) @try { UIPasteboard.generalPasteboard.string = [NSString stringWithFormat:@"%@\n%@\nits folder %@\n", kFile, s, NSTemporaryDirectory()]; Mark(8); } @catch (NSException *e) {}
    if ([s writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:kFile] atomically:YES encoding:NSUTF8StringEncoding error:nil]) Mark(9);
    else if (sShot) for (NSString *d in @[ NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject ?: @"/", NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject ?: @"/", @"/var/mobile/tmp" ])
        if ([s writeToFile:[d stringByAppendingPathComponent:kFile] atomically:YES encoding:NSUTF8StringEncoding error:nil]) { Mark(9); break; }
    // Sileo and others of the jailbreak have no folder of their own, and theirs may be anywhere.
    if ([NSBundle.mainBundle.bundlePath hasSuffix:@".app"] && ![NSTemporaryDirectory() containsString:@"/Containers/Data/"])
        [s writeToFile:[@"/var/tmp" stringByAppendingPathComponent:kFile] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
static int sToken; static uint64_t State(void) { uint64_t s = 0; notify_get_state(sToken, &s); return s; }
static void Ask(void) {
    if (State() != 1) { Hand(); return; }
    if (FXRecording || !UIApplication.sharedApplication) return;
    BOOL active = UIApplication.sharedApplication.applicationState == UIApplicationStateActive, seen = FXWindows().count > 0;
    sAsked = YES; Mark(3); if (active) Mark(4); if (seen) Mark(5);
    // Helpers are shown inside another app: their windows may come later than they do, and they may never count as active.
    if (sHelper && (!seen || (!active && !sShot && !Shown()))) {
        static BOOL later; if (later) return;
        later = YES; dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{ later = NO; if (State() == 1) @try { Ask(); } @catch (NSException *e) {} });
        return;
    }
    if (!seen || (!sHelper && !active)) return;
    Begin(); Mark(6);
    static int turn; int mine = ++turn;   // one that was stopped sooner doesn't end the next
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 33 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ if (mine == turn) Hand(); });   // never longer, whatever happened to SpringBoard
}

static void Listen(void) {   // to other tweaks
    [NSNotificationCenter.defaultCenter addObserverForName:kFXLine object:nil queue:nil usingBlock:^(NSNotification *n) { if ([n.object isKindOfClass:NSString.class]) FXRec(n.object); }];
}
void FXStartRecorder(void) {
    NSBundle *b = NSBundle.mainBundle; NSString *k = b.bundleIdentifier.lowercaseString;
    sShot = [k isEqualToString:@"com.apple.screenshotservicesservice"];
    // An app with an icon is in front or it isn't; all else that shows something is shown by others.
    sHelper = sShot || ![b.bundlePath hasSuffix:@".app"] || [b.bundlePath containsString:@"/System/Library/"] || ([k hasPrefix:@"com.apple."] && [k containsString:@"service"])
        || ([b.infoDictionary[@"SBAppTags"] isKindOfClass:NSArray.class] && [b.infoDictionary[@"SBAppTags"] containsObject:@"hidden"]);
    if (sShot) FXSet(kShot, 1);
    Listen();
    if (notify_register_dispatch(kRecordState, &sToken, dispatch_get_main_queue(), ^(int t) { @try { Ask(); } @catch (NSException *e) {} }) != NOTIFY_STATUS_OK) return;
    if (sHelper) dispatch_async(dispatch_get_main_queue(), ^{ if (State() == 1) @try { Ask(); } @catch (NSException *e) {} });   // started while it runs
    // iOS keeps this one in memory over a respring, with the old Flightbox in it: while nobody sees it, it ends, and is started anew when needed.
    static int fresh; if (sShot) notify_register_dispatch(kFXFresh, &fresh, dispatch_get_main_queue(), ^(int t) { if (!Shown()) exit(0); });
    // Opened while it runs, or left.
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { if (State() == 1 && !FXRecording) @try { Ask(); } @catch (NSException *e) {} }];
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { @try { Hand(); } @catch (NSException *e) {} }];
}

// ------------------------------------------------------------ SpringBoard ---

static NSMutableOrderedSet<NSString *> *sApps; static NSDate *sSince;
static void Tell(uint64_t on) {
    static int token; static BOOL have; if (!have) have = notify_register_check(kRecordState, &token) == NOTIFY_STATUS_OK;
    if (have) { notify_set_state(token, on); notify_post(kRecordState); }
}
void FXRecordFront(void) {   // which app is open now
    @try {
        SEL s = NSSelectorFromString(@"_accessibilityFrontMostApplication"); id app = UIApplication.sharedApplication;
        id a = [app respondsToSelector:s] ? ((id (*)(id, SEL))objc_msgSend)(app, s) : nil; NSString *b = [a valueForKey:@"bundleIdentifier"];
        if ([b isKindOfClass:NSString.class] && ![sApps containsObject:b]) { [sApps addObject:b]; FXRec([@"open: " stringByAppendingString:b]); }
    } @catch (NSException *e) {}
}
void FXRecordBegin(void) {
    if (!sHome) { sHome = YES; Listen(); }
    FXSet(kShot, FXGet(kShot) & 7);
    sApps = [NSMutableOrderedSet new]; sSince = [NSDate dateWithTimeIntervalSinceNow:-1]; Begin(); FXRecordFront(); Tell(1); }
void FXRecordStop(void) { FXRecordFront(); Tell(0); }   // the apps need a moment to write
BOOL FXScreenshotPage(void) { return FXGet(kShot) >> 6 & 1; }
NSString *FXRecordEnd(void) { return End(); }
// What the others left, each in its own folder. Not on the main thread: SpringBoard must never stand still for it.
// Nothing here may read the clipboard: iOS can ask for permission first, SpringBoard itself would have to show the
// question, and it waited for its own answer until iOS ended it (1.0.0, screenshot page).
NSString *FXRecordOthers(NSOrderedSet<NSString *> *apps, NSDate *since, BOOL *clipped) {
    NSFileManager *m = NSFileManager.defaultManager; NSMutableArray<NSString *> *at = [@[ @"/var/mobile/tmp", @"/var/tmp", @"/tmp", @"/var/mobile/Library/Caches", @"/var/mobile/Documents", NSTemporaryDirectory() ] mutableCopy];   // those of iOS without one
    for (NSString *k in @[ @"Application", @"PluginKitPlugin", @"InternalDaemon" ]) {
        NSString *d = [@"/var/mobile/Containers/Data/" stringByAppendingString:k];
        for (NSString *n in [m contentsOfDirectoryAtPath:d error:nil]) for (NSString *w in @[ @"tmp", @"Library/Caches", @"Documents" ]) [at addObject:[NSString stringWithFormat:@"%@/%@/%@", d, n, w]];
    }
    NSMutableString *all = [NSMutableString new], *found = [NSMutableString new];
    for (NSString *d in at) @try {
        NSString *f = [d stringByAppendingPathComponent:kFile]; NSDate *made = [m attributesOfItemAtPath:f error:nil].fileModificationDate;
        if (!made) continue;
        NSString *s = [made compare:since] == NSOrderedAscending ? nil : [NSString stringWithContentsOfFile:f encoding:NSUTF8StringEncoding error:nil];
        [m removeItemAtPath:f error:nil];
        if (s && ![found containsString:s]) [found appendFormat:@"\n==== in an app\n%@", s];
    } @catch (NSException *e) {}
    uint64_t shot = FXGet(kShot);
    if (shot) {
        *clipped = shot >> 8 & 1 && ![found containsString:@"recorded by com.apple.ScreenshotServicesService"];
        [all appendFormat:@"\nscreenshot page:"]; int i = 0;
        for (NSString *n in @[ @"loaded", @"-", @"-", @"asked", @"active", @"windows", @"began", @"ended", @"clipboard", @"file" ]) [all appendFormat:@" %@ %d", n, (int)(shot >> i++ & 1)];
        [all appendString:@"\n"];
    } else [all appendString:@"\nscreenshot page: no sign of Flightbox there\n"];
    for (NSString *b in apps) if (![found containsString:[@"recorded by " stringByAppendingString:b]]) [all appendFormat:@"\n==== %@: nothing from it (it can't get in there, or it was closed)\n", b];
    [all appendString:found];
    return all;
}
NSOrderedSet<NSString *> *FXRecordApps(void) { return [sApps copy]; }
NSDate *FXRecordSince(void) { return sSince; }
