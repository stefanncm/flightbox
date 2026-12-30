// Where the fingers are while it records, but never on keyboards or the passcode.
#import "FXShared.h"

static BOOL Private(UITouch *t) {
    NSString *w = NSStringFromClass(t.window.class);
    for (NSString *n in @[ @"Keyboard", @"TextEffects", @"SystemGesture" ]) if ([w containsString:n]) return YES;
    int i = 0;
    for (UIResponder *r = t.view; r && i < 40; r = r.nextResponder, i++) {
        NSString *c = NSStringFromClass(r.class);
        if ([c containsString:@"Passcode"] || [c containsString:@"Keyboard"] || [c containsString:@"NumberPad"] || [c containsString:@"UIKB"]) return YES;
        if ([r isKindOfClass:UITextField.class] && ((UITextField *)r).secureTextEntry) return YES;
    }
    return NO;
}

// While the details are recorded: where the fingers are, but not on keyboards or the passcode.
static void Write(UIEvent *e) {
    static CFTimeInterval last; CFTimeInterval now = CACurrentMediaTime(); BOOL moved = NO;
    for (UITouch *t in e.allTouches) {
        NSString *what = t.phase == UITouchPhaseBegan ? @"down" : t.phase == UITouchPhaseMoved ? @"at" : t.phase == UITouchPhaseEnded ? @"up" : t.phase == UITouchPhaseCancelled ? @"taken by iOS" : nil;
        if (!what || !t.window || Private(t) || [NSStringFromClass(t.window.class) isEqualToString:@"FXPillWindow"]) continue;
        if (t.phase == UITouchPhaseMoved) { if (now - last < .03) continue; moved = YES; }
        CGPoint p = [t locationInView:t.window];
        FXRec([NSString stringWithFormat:@"finger %@ %.0f %.0f%@", what, p.x, p.y, t.phase == UITouchPhaseBegan ? [@" " stringByAppendingString:NSStringFromClass(t.window.class)] : @""]);
    }
    if (moved) last = now;
}

void FXStartFingers(void) {   // only once something is recorded: until then no app is changed at all
    static BOOL done; if (done) return;
    done = YES;
    SEL s = @selector(sendEvent:); Method m = class_getInstanceMethod(UIWindow.class, s);
    if (!m) return;
    void (*before)(id, SEL, UIEvent *) = (void *)method_getImplementation(m);
    IMP now = imp_implementationWithBlock(^(UIWindow *w, UIEvent *e) {
        if (FXRecording) @try { if (e.type == UIEventTypeTouches) Write(e); } @catch (NSException *x) {}
        before(w, s, e);
    });
    if (!class_addMethod(UIWindow.class, s, now, method_getTypeEncoding(m))) method_setImplementation(m, now);
}
