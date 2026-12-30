// What is on the screen, in words: class names, sizes, positions, colours and glass. Never a text, only the names on the
// buttons of bars.
#import "FXShared.h"

NSArray<UIWindow *> *FXWindows(void) {
    SEL s = NSSelectorFromString(@"allWindowsIncludingInternalWindows:onlyVisibleWindows:");
    return [UIWindow respondsToSelector:s] ? ((NSArray *(*)(id, SEL, BOOL, BOOL))objc_msgSend)(UIWindow.class, s, YES, YES) : @[];
}

static void Describe(UIView *v, int depth, NSMutableString *out) {
    if (depth > 24 || out.length > 60000) return;
    CGRect f = v.frame;
    [out appendFormat:@"%*s%@ {%.1f %.1f %.1f %.1f} a%.2f%@%@ r%.1f%@\n", depth * 2, "", NSStringFromClass(v.class), f.origin.x, f.origin.y, f.size.width, f.size.height,
        v.alpha, v.hidden ? @" hidden" : @"", v.clipsToBounds ? @" clips" : @"", v.layer.cornerRadius,
        CGAffineTransformIsIdentity(v.transform) ? @"" : [NSString stringWithFormat:@" moved %.1f,%.1f", v.transform.tx, v.transform.ty]];
    NSMutableString *more = [NSMutableString new];
    CGFloat c[4];
    if ([v.backgroundColor getRed:c green:c + 1 blue:c + 2 alpha:c + 3] && c[3] > 0) [more appendFormat:@" bg %.2f,%.2f,%.2f,%.2f", c[0], c[1], c[2], c[3]];
    if ([v isKindOfClass:UIImageView.class]) {
        UIImage *i = ((UIImageView *)v).image; NSString *name = @"";
        if (i.isSymbolImage) @try { name = [i.imageAsset valueForKey:@"assetName"]; } @catch (NSException *e) {}
        [more appendFormat:@" image %@", name];
    }
    if ([v isKindOfClass:UIVisualEffectView.class]) [more appendFormat:@" effect %@ back %d content %d", NSStringFromClass([((UIVisualEffectView *)v).effect class]), (int)[([v respondsToSelector:NSSelectorFromString(@"backgroundEffects")] ? [v valueForKey:@"backgroundEffects"] : nil) count], [([v respondsToSelector:NSSelectorFromString(@"contentEffects")] ? [v valueForKey:@"contentEffects"] : nil) count] > 0];
    if ([v isKindOfClass:NSClassFromString(@"MTMaterialView")]) @try { [more appendFormat:@" material %@ %@ weight %@%@", [v valueForKey:@"recipeName"], [v valueForKey:@"recipe"], [v valueForKey:@"weighting"], [[v valueForKey:@"captureOnly"] boolValue] ? @" capture" : @""]; } @catch (NSException *e) {}
    if ([v isKindOfClass:NSClassFromString(@"MTMaterialView")]) @try { [more appendFormat:@" still %@ zoom %@ scale %@", [v.layer valueForKey:@"reduceMotionEnabled"], [v valueForKey:@"zoomEnabled"], [v.layer valueForKey:@"backdropScale"]]; } @catch (NSException *e) {}
    if (v.layer.mask) [more appendFormat:@" mask %@", NSStringFromClass(v.layer.mask.class)];
    if (v.layer.compositingFilter) [more appendFormat:@" filter %@", v.layer.compositingFilter];
    if ([v isKindOfClass:UITabBar.class]) [more appendFormat:@" owner %@", [(id)((UITabBar *)v).delegate class]];
    if ([v.nextResponder isKindOfClass:UIViewController.class]) [more appendFormat:@" of %@", v.nextResponder.class];
    if (more.length) [out insertString:more atIndex:out.length - 1];
    for (UIView *s in v.subviews) Describe(s, depth + 1, out);
}

NSString *FXDescribe(UIView *v) { NSMutableString *o = [NSMutableString new]; Describe(v, 0, o); return o; }

NSString *FXItems(UIView *top) {
    NSMutableString *s = [NSMutableString new]; NSMutableArray<UIView *> *look = [NSMutableArray arrayWithObject:top];
    for (NSUInteger i = 0; i < look.count && i < 4000; i++) {
        UIView *v = look[i]; [look addObjectsFromArray:v.subviews];
        NSArray<UIBarButtonItem *> *items = [v isKindOfClass:UIToolbar.class] ? ((UIToolbar *)v).items : nil;
        if ([v isKindOfClass:UINavigationBar.class]) { UINavigationItem *n = ((UINavigationBar *)v).topItem; items = [n.leftBarButtonItems ?: @[] arrayByAddingObjectsFromArray:n.rightBarButtonItems ?: @[]]; }
        for (UIBarButtonItem *b in items) [s appendFormat:@"item %@ in %@: title %@ image %@ action %@ target %@ menu %d custom %@ enabled %d\n", b.class, v.class, b.title, b.image, b.action ? NSStringFromSelector(b.action) : @"-", [b.target class], b.menu != nil, b.customView.class, b.enabled];
    }
    return s;
}

// How far iOS shows a layer from its place without an animation.
CGFloat FXModified(CALayer *l, int *count) {
    static SEL all, on, key, value, adds; if (!all) { all = NSSelectorFromString(@"presentationModifiers"); on = NSSelectorFromString(@"isEnabled"); key = NSSelectorFromString(@"keyPath"); value = NSSelectorFromString(@"value"); adds = NSSelectorFromString(@"additive"); }
    if (![l respondsToSelector:all]) return 0;
    const CGFloat p0 = l.position.y, h0 = l.bounds.size.height, a = l.anchorPoint.y; const CATransform3D t0 = l.transform;
    CGFloat p = p0, h = h0, scale = t0.m22, move = t0.m42; int many = 0;
    @try {
        for (id m in ((id (*)(id, SEL))objc_msgSend)(l, all)) {
            if (![m respondsToSelector:key] || ![m respondsToSelector:value] || ([m respondsToSelector:on] && !((BOOL (*)(id, SEL))objc_msgSend)(m, on))) continue;
            NSString *k = ((id (*)(id, SEL))objc_msgSend)(m, key); id v = ((id (*)(id, SEL))objc_msgSend)(m, value);
            BOOL add = [m respondsToSelector:adds] && ((BOOL (*)(id, SEL))objc_msgSend)(m, adds), number = [v isKindOfClass:NSNumber.class];
            const char *t = [v isKindOfClass:NSValue.class] ? [v objCType] : "";
            #define SHOWN(what, is) what = add ? what + (is) : (is)
            if ([k isEqualToString:@"position"] && !strcmp(t, @encode(CGPoint))) SHOWN(p, [v CGPointValue].y);
            else if ([k isEqualToString:@"position.y"] && number) SHOWN(p, [v doubleValue]);
            else if ([k isEqualToString:@"bounds"] && !strcmp(t, @encode(CGRect))) SHOWN(h, [v CGRectValue].size.height);
            else if ([k isEqualToString:@"bounds.size"] && !strcmp(t, @encode(CGSize))) SHOWN(h, [v CGSizeValue].height);
            else if ([k isEqualToString:@"bounds.size.height"] && number) SHOWN(h, [v doubleValue]);
            else if ([k isEqualToString:@"transform.translation.y"] && number) SHOWN(move, [v doubleValue]);
            else if ([k isEqualToString:@"transform"] && !strcmp(t, @encode(CATransform3D))) {
                CATransform3D x = [v CATransform3DValue];
                if (add) { move += x.m42; scale *= x.m22; } else { move = x.m42; scale = x.m22; }
            } else {
                static NSMutableSet *told; if (!told) told = [NSMutableSet new];
                NSString *n = [NSString stringWithFormat:@"%@ %s", k, t];
                if (FXRecording && told.count < 20 && ![told containsObject:n]) { [told addObject:n]; FXRec([@"iOS also moves: " stringByAppendingString:n]); }
                continue;
            }
            many++;
        }
    } @catch (NSException *e) { return 0; }
    if (count) *count += many;
    return p - p0 + move - t0.m42 - a * (h * scale - h0 * t0.m22);
}

// What the parts of the page can be told to do, by name: nobody has written that down for iOS 17.
NSString *FXClassNames(NSString *prefix) {
    unsigned int n = 0; Class *all = objc_copyClassList(&n); NSMutableString *s = [NSMutableString new];
    NSMutableArray<NSString *> *names = [NSMutableArray new];
    for (unsigned int i = 0; i < n; i++) { NSString *k = @(class_getName(all[i])); if ([k hasPrefix:prefix]) [names addObject:k]; }
    free(all);
    for (NSString *k in [names sortedArrayUsingSelector:@selector(compare:)]) {
        Class c = NSClassFromString(k); if (!c) continue;
        BOOL page = NO; for (Class x = c; x; x = class_getSuperclass(x)) if (x == UIResponder.class || x == UIGestureRecognizer.class || x == UIBarItem.class) page = YES;
        [s appendFormat:@"\n%@ : %@", k, NSStringFromClass(class_getSuperclass(c))];
        if (!page || s.length > 160000) continue;
        unsigned int m = 0; Ivar *vars = class_copyIvarList(c, &m);
        for (unsigned int i = 0; i < m; i++) [s appendFormat:@" %s", ivar_getName(vars[i]) ?: "?"];
        free(vars); [s appendString:@"\n "];
        for (int side = 0; side < 2; side++) {
            Method *ways = class_copyMethodList(side ? object_getClass(c) : c, &m);
            for (unsigned int i = 0; i < m; i++) { char back[24]; method_getReturnType(ways[i], back, sizeof back); back[23] = 0; [s appendFormat:@" %s%@(%s)", side ? "+" : "", NSStringFromSelector(method_getName(ways[i])), back]; }
            free(ways);
        }
    }
    return s;
}

