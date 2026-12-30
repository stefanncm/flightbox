// Flightbox: a recorder that runs in every app and writes down what moves, for whoever works on a tweak.
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <notify.h>

#define kFXDomain  @"com.stefanncm.flightbox.prefs"
#define kFXChanged "com.stefanncm.flightbox.changed"   // the switch, in Settings or in Control Center
#define kFXFresh   "com.stefanncm.flightbox.fresh"     // SpringBoard has started

// Other tweaks can add to the report. All of it goes through the notification centre of the process, by name, so that
// neither needs the other (see README.md).
#define kFXBegan @"com.stefanncm.flightbox.began"
#define kFXEnded @"com.stefanncm.flightbox.ended"
#define kFXLook  @"com.stefanncm.flightbox.look"    // each time the screen was looked at
#define kFXLine  @"com.stefanncm.flightbox.line"    // from them: object is a line, written with the time
#define kFXNotes @"com.stefanncm.flightbox.notes"   // object is an NSMutableString to add to: how things stand

extern BOOL FXRecording;
void FXRec(NSString *line);
void FXStartRecorder(void);   // in every process with something to see
void FXRecordBegin(void);     // SpringBoard: also asks all the others
void FXRecordFront(void);
void FXRecordStop(void);      // then, a moment later, the text of all
NSString *FXRecordEnd(void);    // its own part
NSOrderedSet<NSString *> *FXRecordApps(void);
NSDate *FXRecordSince(void);
NSString *FXRecordOthers(NSOrderedSet<NSString *> *apps, NSDate *since, BOOL *clipped);   // not on the main thread. clipped: the page of a screenshot only got as far as the clipboard
BOOL FXScreenshotPage(void);  // it took part, and needs a moment longer

void FXStartFingers(void);
void FXStartHome(void);

// FXDescribe.m
NSArray<UIWindow *> *FXWindows(void);
NSString *FXDescribe(UIView *v);
NSString *FXItems(UIView *v);              // the buttons of its bars, and whom they call
NSString *FXClassNames(NSString *prefix);  // what the classes of an app can be told to do
CGFloat FXModified(CALayer *l, int *count);
