/* Plasmoji macOS shell: dumb OS glue implementing plasmoji_shell.h.
 *
 * No emoji/search/product logic lives here. This file watches global
 * keystrokes with a CGEventTap, draws the autocomplete popup in a
 * non-activating NSPanel, inserts text/images with synthetic events,
 * and owns the menu-bar item. Blood decides everything else.
 *
 * Threading: all plasmoji_shell_* calls are assumed to come from the
 * main thread. The event tap source is attached to the main run loop,
 * and plasmoji_shell_next_event pumps that run loop in slices while it
 * waits, so the menu, popup clicks, and tap callbacks all fire.
 */
#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>

#include <dispatch/dispatch.h>
#include <errno.h>
#include <math.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "plasmoji_shell.h"

/* Marks synthetic events we post ourselves so the tap ignores them
 * (otherwise inserted emoji/backspaces would feed the trigger). */
static const int64_t kPlasmojiSyntheticMark = 0x504C41534D4F4A49LL; /* "PLASMOJI" */

static const CGFloat kPopupWidth = 480.0;
static const CGFloat kPopupRowHeight = 34.0;
static const CGFloat kPopupPadding = 6.0;
static const NSInteger kPopupMaxRows = 12;
static const short kPlasmojiWakeupSubtype = 0x504D;

/* ------------------------------------------------------------------ */
/* Event queue                                                         */
/* ------------------------------------------------------------------ */

static NSMutableArray<NSString *> *gQueue = nil;
static NSLock *gQueueLock = nil;

static void PlasmojiEnqueue(NSString *event) {
    if (event == nil) {
        return;
    }
    [gQueueLock lock];
    [gQueue addObject:event];
    [gQueueLock unlock];
    if (NSApp != nil) {
        NSEvent *wake = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                           location:NSZeroPoint
                                      modifierFlags:0
                                          timestamp:0
                                       windowNumber:0
                                            context:nil
                                            subtype:kPlasmojiWakeupSubtype
                                              data1:0
                                              data2:0];
        [NSApp postEvent:wake atStart:NO];
    }
}

static NSString *PlasmojiDequeue(void) {
    NSString *event = nil;
    [gQueueLock lock];
    if (gQueue.count > 0) {
        event = gQueue[0];
        [gQueue removeObjectAtIndex:0];
    }
    [gQueueLock unlock];
    return event;
}

/* Copy an NSString into a caller buffer, NUL-terminated, truncated to
 * fit. Returns the number of bytes written (excluding the NUL). */
static int PlasmojiCopyToBuffer(NSString *string, char *buf, int cap) {
    if (buf == NULL || cap <= 0) {
        return 0;
    }
    const char *utf8 = string.UTF8String;
    if (utf8 == NULL) {
        buf[0] = '\0';
        return 0;
    }
    size_t len = strlen(utf8);
    if (len > (size_t)(cap - 1)) {
        len = (size_t)(cap - 1);
    }
    memcpy(buf, utf8, len);
    buf[len] = '\0';
    return (int)len;
}

static NSString *PlasmojiStringFromBytes(const char *bytes, int len) {
    if (bytes == NULL || len <= 0) {
        return @"";
    }
    NSString *string = [[NSString alloc] initWithBytes:bytes
                                                length:(NSUInteger)len
                                              encoding:NSUTF8StringEncoding];
    return string ?: @"";
}

/* ------------------------------------------------------------------ */
/* Shared state                                                        */
/* ------------------------------------------------------------------ */

static BOOL gAppSetUp = NO;
static BOOL gTapInstalled = NO;
static BOOL gPaused = NO;
static BOOL gPopupVisible = NO;
static CFMachPortRef gTap = NULL;
static CFRunLoopSourceRef gTapSource = NULL;
static NSStatusItem *gStatusItem = nil;
static NSMenuItem *gPauseItem = nil;
static NSImage *gDropImage = nil;
static BOOL gWaitingForPermission = NO;
static NSString *gLastFrontmost = nil;
static int gInsertDepth = 0;
static pid_t gInsertFrontmostPid = 0;
static CFMutableArrayRef gHeldEvents = NULL;

static BOOL PlasmojiIsConfined(void);
static pid_t PlasmojiTargetPid(void);

static pid_t PlasmojiCurrentFrontmostPid(void) {
    if (PlasmojiIsConfined()) {
        return PlasmojiTargetPid();
    }
    return [NSWorkspace sharedWorkspace].frontmostApplication.processIdentifier;
}

static void PlasmojiPumpWait(NSTimeInterval seconds) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while ([until timeIntervalSinceNow] > 0) {
        NSTimeInterval rem = [until timeIntervalSinceNow];
        if (rem <= 0) {
            break;
        }
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, rem, true);
    }
}

static void PlasmojiPostEvent(CGEventRef event);

static void PlasmojiDiscardHeldEvents(void) {
    if (gHeldEvents != NULL) {
        CFArrayRemoveAllValues(gHeldEvents);
    }
}

static void PlasmojiFlushHeldEvents(void) {
    if (gHeldEvents == NULL) {
        return;
    }
    CFIndex count = CFArrayGetCount(gHeldEvents);
    if (count == 0) {
        return;
    }
    if (gPaused || IsSecureEventInputEnabled() ||
        PlasmojiCurrentFrontmostPid() != gInsertFrontmostPid) {
        CFArrayRemoveAllValues(gHeldEvents);
        return;
    }
    CFArrayRef snapshot = CFArrayCreateCopy(NULL, gHeldEvents);
    CFArrayRemoveAllValues(gHeldEvents);
    if (snapshot == NULL) {
        return;
    }
    for (CFIndex i = 0; i < count; i++) {
        CGEventRef ev = (CGEventRef)CFArrayGetValueAtIndex(snapshot, i);
        PlasmojiPostEvent(ev);
    }
    CFRelease(snapshot);
}

static void PlasmojiBeginInsert(void) {
    if (gInsertDepth == 0) {
        gInsertFrontmostPid = PlasmojiCurrentFrontmostPid();
    }
    gInsertDepth++;
}

static void PlasmojiEndInsert(void) {
    if (gInsertDepth > 0) {
        gInsertDepth--;
    }
    if (gInsertDepth == 0) {
        PlasmojiFlushHeldEvents();
    }
}

/* The one process PLASMOJI_TARGET_PID confines the daemon to: 0 when the
 * variable is unset (watch every app), -1 when it is set but does not
 * name another live process of this user. Read once, so the answer
 * cannot change under a running tap. */
static pid_t PlasmojiTargetPid(void) {
    static pid_t target = 0;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        const char *text = getenv("PLASMOJI_TARGET_PID");
        if (text == NULL) {
            return;
        }
        char *end = NULL;
        errno = 0;
        long value = strtol(text, &end, 10);
        BOOL valid = errno == 0 && end != text && *end == '\0' && value > 1 &&
                     value <= INT_MAX && value != getpid() && kill((pid_t)value, 0) == 0;
        target = valid ? (pid_t)value : -1;
    });
    return target;
}

static BOOL PlasmojiIsConfined(void) {
    return PlasmojiTargetPid() != 0;
}

@class PlasmojiPopupView;
static NSPanel *gPanel = nil;
static PlasmojiPopupView *gPopupView = nil;

/* ------------------------------------------------------------------ */
/* Popup view                                                          */
/* ------------------------------------------------------------------ */

@interface PlasmojiPopupView : NSView
@property (nonatomic, strong) NSArray<NSArray<NSString *> *> *rows;
@property (nonatomic, assign) NSInteger selected;
@end

@implementation PlasmojiPopupView

- (BOOL)isFlipped {
    return YES; /* row 0 at the top */
}

- (BOOL)acceptsFirstMouse:(NSEvent *)event {
    (void)event;
    return YES; /* click a row without first activating anything */
}

- (void)mouseDown:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger row = (NSInteger)((point.y - kPopupPadding) / kPopupRowHeight);
    if (point.y >= kPopupPadding && row >= 0 && row < (NSInteger)self.rows.count) {
        PlasmojiEnqueue([NSString stringWithFormat:@"click\t%ld", (long)row]);
    }
}

- (NSAccessibilityRole)accessibilityRole {
    return NSAccessibilityListRole;
}

- (NSString *)accessibilityLabel {
    return @"Emoji suggestions";
}

- (NSArray *)accessibilityChildren {
    NSMutableArray *children = [NSMutableArray arrayWithCapacity:self.rows.count];
    NSRect bounds = self.bounds;
    NSInteger count = (NSInteger)self.rows.count;
    for (NSInteger i = 0; i < count; i++) {
        NSArray<NSString *> *row = self.rows[(NSUInteger)i];
        NSString *emoji = row.count > 0 ? row[0] : @"";
        NSString *alias = row.count > 1 ? row[1] : @"";
        NSString *desc = row.count > 2 ? row[2] : @"";
        NSRect rowRect = NSMakeRect(kPopupPadding,
                                    kPopupPadding + (CGFloat)i * kPopupRowHeight,
                                    bounds.size.width - 2.0 * kPopupPadding,
                                    kPopupRowHeight);
        NSAccessibilityElement *elem = [NSAccessibilityElement
            accessibilityElementWithRole:NSAccessibilityButtonRole
                                   frame:rowRect
                                   label:[NSString stringWithFormat:@"%@ %@, %@", emoji, alias, desc]
                                  parent:self];
        elem.accessibilitySelected = (i == self.selected);
        [children addObject:elem];
    }
    return children;
}

- (void)drawRect:(NSRect)dirtyRect {
    (void)dirtyRect;
    NSRect bounds = self.bounds;

    /* Panel chrome */
    NSBezierPath *chrome = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(bounds, 0.5, 0.5)
                                                           xRadius:10.0
                                                           yRadius:10.0];
    [NSColor.windowBackgroundColor setFill];
    [chrome fill];
    [NSColor.separatorColor setStroke];
    chrome.lineWidth = 1.0;
    [chrome stroke];

    NSMutableParagraphStyle *truncate = [[NSMutableParagraphStyle alloc] init];
    truncate.lineBreakMode = NSLineBreakByTruncatingTail;
    NSMutableParagraphStyle *center = [[NSMutableParagraphStyle alloc] init];
    center.alignment = NSTextAlignmentCenter;
    center.lineBreakMode = NSLineBreakByClipping;

    NSFont *emojiFont = [NSFont systemFontOfSize:20.0];
    NSFont *aliasFont = [NSFont monospacedSystemFontOfSize:13.0 weight:NSFontWeightRegular];
    NSFont *descFont = [NSFont systemFontOfSize:12.0];

    NSInteger count = (NSInteger)self.rows.count;
    for (NSInteger i = 0; i < count; i++) {
        NSArray<NSString *> *row = self.rows[(NSUInteger)i];
        BOOL isSelected = (i == self.selected);
        NSRect rowRect = NSMakeRect(kPopupPadding,
                                    kPopupPadding + (CGFloat)i * kPopupRowHeight,
                                    bounds.size.width - 2.0 * kPopupPadding,
                                    kPopupRowHeight);
        if (isSelected) {
            NSBezierPath *highlight = [NSBezierPath bezierPathWithRoundedRect:rowRect
                                                                      xRadius:6.0
                                                                      yRadius:6.0];
            [NSColor.selectedContentBackgroundColor setFill];
            [highlight fill];
        }

        NSColor *primary = isSelected ? NSColor.whiteColor : NSColor.labelColor;
        NSColor *secondary = isSelected ? [NSColor.whiteColor colorWithAlphaComponent:0.75]
                                        : NSColor.secondaryLabelColor;
        CGFloat textY = rowRect.origin.y + (kPopupRowHeight - 18.0) / 2.0;

        NSString *emoji = row.count > 0 ? row[0] : @"";
        NSString *alias = row.count > 1 ? row[1] : @"";
        NSString *desc = row.count > 2 ? row[2] : @"";

        CGFloat aliasX = rowRect.origin.x + 44.0;
        CGFloat rightEdge = rowRect.origin.x + rowRect.size.width - 8.0;
        CGFloat availW = rightEdge - aliasX;
        CGFloat aliasNeeded = ceil([alias sizeWithAttributes:@{NSFontAttributeName: aliasFont}].width) + 2.0;
        CGFloat descNeeded = ceil([desc sizeWithAttributes:@{NSFontAttributeName: descFont}].width) + 2.0;
        CGFloat minAliasW = 150.0;
        CGFloat maxAliasW = availW - MIN(descNeeded + 10.0, 120.0);
        if (maxAliasW < minAliasW) {
            maxAliasW = minAliasW;
        }
        CGFloat aliasW = MAX(minAliasW, MIN(aliasNeeded, maxAliasW));
        CGFloat descX = aliasX + aliasW + 8.0;
        CGFloat descW = MAX(0.0, rightEdge - descX);

        [emoji drawInRect:NSMakeRect(rowRect.origin.x + 2.0, rowRect.origin.y + 4.0, 36.0, 26.0)
           withAttributes:@{NSFontAttributeName: emojiFont,
                            NSParagraphStyleAttributeName: center}];
        [alias drawInRect:NSMakeRect(aliasX, textY, aliasW, 18.0)
           withAttributes:@{NSFontAttributeName: aliasFont,
                            NSForegroundColorAttributeName: primary,
                            NSParagraphStyleAttributeName: truncate}];
        [desc drawInRect:NSMakeRect(descX, textY + 1.0, descW, 18.0)
          withAttributes:@{NSFontAttributeName: descFont,
                           NSForegroundColorAttributeName: secondary,
                           NSParagraphStyleAttributeName: truncate}];
    }
}

@end


/* ------------------------------------------------------------------ */
/* Menu bar icon                                                       */
/* ------------------------------------------------------------------ */

/* The droplet as a template image (black + alpha, like every other
 * menu bar icon): macOS tints it for light/dark menu bars and inverts
 * it while the menu is open, so it never jars next to its neighbors.
 * Falls back to the emoji title when running outside the .app bundle,
 * where Resources are not available. */
static void PlasmojiLoadDropImage(void) {
    if (gDropImage != nil) {
        return;
    }
    NSImage *image = [NSImage imageNamed:@"menubar-drop"];
    if (image == nil) {
        NSString *path = [[NSBundle mainBundle] pathForResource:@"menubar-drop"
                                                         ofType:@"png"];
        if (path != nil) {
            image = [[NSImage alloc] initWithContentsOfFile:path];
        }
    }
    if (image != nil) {
        image.size = NSMakeSize(18.0, 18.0);
        image.template = YES;
        gDropImage = image;
    }
}

/* One place decides what the status item looks like: droplet alone
 * when watching, droplet + "!" while waiting for Accessibility,
 * droplet + pause glyph while paused. */
static void PlasmojiRefreshStatusItem(void) {
    if (gStatusItem == nil) {
        return;
    }
    PlasmojiLoadDropImage();
    NSButton *button = gStatusItem.button;
    if (gDropImage != nil) {
        button.image = gDropImage;
        button.title = gWaitingForPermission ? @"!" : (gPaused ? @"⏸" : @"");
        button.imagePosition = button.title.length > 0 ? NSImageLeft : NSImageOnly;
    } else {
        button.image = nil;
        button.title = gWaitingForPermission ? @"🩸!" : (gPaused ? @"⏸" : @"🩸");
    }
    button.toolTip = gWaitingForPermission
        ? @"Plasmoji — waiting for Accessibility permission"
        : (gPaused ? @"Plasmoji — paused" : @"Plasmoji");
}

/* ------------------------------------------------------------------ */
/* Menu target                                                         */
/* ------------------------------------------------------------------ */

@interface PlasmojiMenuTarget : NSObject
@end

@implementation PlasmojiMenuTarget

- (void)browse:(id)sender {
    (void)sender;
    PlasmojiEnqueue(@"menu\tbrowse");
}

- (void)settings:(id)sender {
    (void)sender;
    PlasmojiEnqueue(@"menu\tsettings");
}

- (void)pauseResume:(id)sender {
    (void)sender;
    /* Blood owns the paused state and reflects it back through
     * plasmoji_shell_set_paused, which updates this item's title. */
    PlasmojiEnqueue(gPaused ? @"menu\tresume" : @"menu\tpause");
}

- (void)accessibility:(id)sender {
    (void)sender;
    NSURL *url = [NSURL URLWithString:
        @"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
    [[NSWorkspace sharedWorkspace] openURL:url];
}

- (void)quit:(id)sender {
    (void)sender;
    PlasmojiEnqueue(@"menu\tquit");
}

@end

static PlasmojiMenuTarget *gMenuTarget = nil;

/* ------------------------------------------------------------------ */
/* Synthetic input                                                     */
/* ------------------------------------------------------------------ */

static void PlasmojiPostEvent(CGEventRef event) {
    pid_t target = PlasmojiTargetPid();
    if (target == 0) {
        CGEventPost(kCGHIDEventTap, event);
    } else if (target > 0) {
        CGEventPostToPid(target, event);
    }
}

static void PlasmojiPostKey(CGKeyCode keycode, BOOL keyDown, CGEventFlags flags) {
    CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStatePrivate);
    CGEventRef event = CGEventCreateKeyboardEvent(source, keycode, keyDown);
    if (event != NULL) {
        CGEventSetFlags(event, flags);
        CGEventSetIntegerValueField(event, kCGEventSourceUserData, kPlasmojiSyntheticMark);
        PlasmojiPostEvent(event);
        CFRelease(event);
    }
    if (source != NULL) {
        CFRelease(source);
    }
}

static void PlasmojiDeleteChars(int deleteChars) {
    for (int i = 0; i < deleteChars; i++) {
        PlasmojiPostKey(51, YES, 0); /* delete/backspace */
        PlasmojiPostKey(51, NO, 0);
        PlasmojiPumpWait(0.0015);
    }
    if (deleteChars > 0) {
        PlasmojiPumpWait(0.020); /* let slower apps (Electron, browsers, terminals) settle before inserting */
    }
}

/* ------------------------------------------------------------------ */
/* Event tap                                                           */
/* ------------------------------------------------------------------ */

static CGEventRef PlasmojiTapCallback(CGEventTapProxy proxy, CGEventType type,
                                      CGEventRef event, void *refcon) {
    (void)proxy;
    (void)refcon;

    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        if (gTap != NULL) {
            CGEventTapEnable(gTap, true);
        }
        return event;
    }
    if (type != kCGEventKeyDown) {
        return event;
    }
    if (gPaused) {
        return event; /* paused: pass everything, report nothing */
    }
    if (IsSecureEventInputEnabled()) {
        return event; /* password fields etc.: never look, never report */
    }
    if (CGEventGetIntegerValueField(event, kCGEventSourceUserData) == kPlasmojiSyntheticMark) {
        return event; /* our own synthetic typing */
    }
    if (gInsertDepth > 0) {
        if (PlasmojiCurrentFrontmostPid() != gInsertFrontmostPid) {
            PlasmojiDiscardHeldEvents();
            return event;
        }
        if (gHeldEvents == NULL) {
            gHeldEvents = CFArrayCreateMutable(NULL, 0, &kCFTypeArrayCallBacks);
        }
        CGEventRef copy = CGEventCreateCopy(event);
        if (copy != NULL) {
            CFArrayAppendValue(gHeldEvents, copy);
            CFRelease(copy);
        }
        return NULL;
    }

    CGKeyCode keycode = (CGKeyCode)CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    CGEventFlags flags = CGEventGetFlags(event);
    int mods = 0;
    if (flags & kCGEventFlagMaskShift) {
        mods |= 1;
    }
    if (flags & kCGEventFlagMaskControl) {
        mods |= 2;
    }
    if (flags & kCGEventFlagMaskAlternate) {
        mods |= 4;
    }
    if (flags & kCGEventFlagMaskCommand) {
        mods |= 8;
    }

    NSString *name = nil;
    BOOL swallowable = NO;
    switch (keycode) {
        case 36: /* return */
        case 76: /* keypad enter */
            name = @"enter";
            swallowable = YES;
            break;
        case 48:
            name = @"tab";
            swallowable = YES;
            break;
        case 53:
            name = @"escape";
            swallowable = YES;
            break;
        case 126:
            name = @"up";
            swallowable = YES;
            break;
        case 125:
            name = @"down";
            swallowable = YES;
            break;
        case 51:
            name = @"backspace";
            break;
        default:
            break;
    }

    if (name == nil) {
        UniChar chars[8];
        UniCharCount length = 0;
        CGEventKeyboardGetUnicodeString(event, 8, &length, chars);
        if (length == 0) {
            name = @"other";
        } else {
            NSString *typed = [NSString stringWithCharacters:chars length:length];
            unichar first = [typed characterAtIndex:0];
            if (first < 0x20 || first == 0x7F || (first >= 0xF700 && first <= 0xF8FF)) {
                /* Control codes, function keys, arrows we did not name. */
                name = @"other";
            } else if ([typed rangeOfString:@"\t"].location != NSNotFound ||
                       [typed rangeOfString:@"\n"].location != NSNotFound) {
                name = @"other";
            } else {
                name = typed;
            }
        }
    }

    PlasmojiEnqueue([NSString stringWithFormat:@"key\t%@\t%d", name, mods]);

    /* Swallow navigation/commit keys ONLY while the popup is visible,
     * and only unmodified (shift+tab still counts): Cmd+Enter and
     * friends belong to the user's app. Everything else, including
     * the typed :query itself, passes through. */
    if (swallowable && gPopupVisible && (mods & (2 | 4 | 8)) == 0) {
        return NULL;
    }
    return event;
}

/* ------------------------------------------------------------------ */
/* App setup                                                           */
/* ------------------------------------------------------------------ */

static void PlasmojiFrontmostChanged(NSNotification *notification) {
    if (gInsertDepth > 0) {
        PlasmojiDiscardHeldEvents();
    }
    NSRunningApplication *app = notification.userInfo[NSWorkspaceApplicationKey];
    NSString *bundleID = app.bundleIdentifier;
    if (bundleID.length > 0 && ![bundleID isEqualToString:gLastFrontmost]) {
        gLastFrontmost = [bundleID copy];
        PlasmojiEnqueue([NSString stringWithFormat:@"app\t%@", bundleID]);
    }
}

static void PlasmojiSetUpApp(void) {
    if (gAppSetUp) {
        return;
    }
    gAppSetUp = YES;

    gQueue = [[NSMutableArray alloc] init];
    gQueueLock = [[NSLock alloc] init];

    NSApplication *app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyAccessory];

    gMenuTarget = [[PlasmojiMenuTarget alloc] init];

    if (PlasmojiIsConfined()) {
        [app finishLaunching];
        return; /* no menu bar item, and the user's app switches are not ours to see */
    }

    gStatusItem = [[NSStatusBar systemStatusBar] statusItemWithLength:NSVariableStatusItemLength];
    PlasmojiRefreshStatusItem();

    NSMenu *menu = [[NSMenu alloc] initWithTitle:@"Plasmoji"];
    NSMenuItem *browse = [[NSMenuItem alloc] initWithTitle:@"Open Plasmoji…"
                                                    action:@selector(browse:)
                                             keyEquivalent:@""];
    browse.target = gMenuTarget;
    [menu addItem:browse];

    NSMenuItem *settings = [[NSMenuItem alloc] initWithTitle:@"Settings…"
                                                      action:@selector(settings:)
                                               keyEquivalent:@""];
    settings.target = gMenuTarget;
    [menu addItem:settings];

    [menu addItem:[NSMenuItem separatorItem]];

    gPauseItem = [[NSMenuItem alloc] initWithTitle:@"Pause"
                                            action:@selector(pauseResume:)
                                     keyEquivalent:@""];
    gPauseItem.target = gMenuTarget;
    [menu addItem:gPauseItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *accessibility = [[NSMenuItem alloc]
        initWithTitle:@"Accessibility Settings…"
               action:@selector(accessibility:)
        keyEquivalent:@""];
    accessibility.target = gMenuTarget;
    [menu addItem:accessibility];

    NSMenuItem *quit = [[NSMenuItem alloc] initWithTitle:@"Quit Plasmoji"
                                                  action:@selector(quit:)
                                           keyEquivalent:@"q"];
    quit.target = gMenuTarget;
    [menu addItem:quit];

    gStatusItem.menu = menu;

    [[[NSWorkspace sharedWorkspace] notificationCenter]
        addObserverForName:NSWorkspaceDidActivateApplicationNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *notification) {
                    PlasmojiFrontmostChanged(notification);
                }];

    NSRunningApplication *frontmost = [NSWorkspace sharedWorkspace].frontmostApplication;
    gLastFrontmost = [frontmost.bundleIdentifier copy];

    [app finishLaunching];
}

/* ------------------------------------------------------------------ */
/* C ABI                                                               */
/* ------------------------------------------------------------------ */

int plasmoji_shell_init(void) {
    @autoreleasepool {
        pid_t target = PlasmojiTargetPid();
        if (target < 0) {
            return -3; /* never fall back to watching every app */
        }
        PlasmojiSetUpApp();
        if (gTapInstalled) {
            return 0;
        }

        /* Prompt only on the first attempt: Blood retries init every
         * couple of seconds while waiting for the grant, and prompting
         * on every retry would spam the dialog. The badged title tells
         * the user the app is alive but not yet watching. */
        static BOOL prompted = NO;
        prompted = prompted || PlasmojiIsConfined();
        NSDictionary *options = @{(__bridge id)kAXTrustedCheckOptionPrompt: prompted ? @NO : @YES};
        prompted = YES;
        if (!AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options)) {
            gWaitingForPermission = YES;
            PlasmojiRefreshStatusItem();
            return -1;
        }

        CGEventMask mask = CGEventMaskBit(kCGEventKeyDown);
        gTap = target > 0
            ? CGEventTapCreateForPid(target, kCGHeadInsertEventTap,
                                     kCGEventTapOptionDefault, mask,
                                     PlasmojiTapCallback, NULL)
            : CGEventTapCreate(kCGSessionEventTap, kCGHeadInsertEventTap,
                               kCGEventTapOptionDefault, mask,
                               PlasmojiTapCallback, NULL);
        if (gTap == NULL) {
            gWaitingForPermission = YES;
            PlasmojiRefreshStatusItem();
            return -1;
        }
        gTapSource = CFMachPortCreateRunLoopSource(NULL, gTap, 0);
        if (gTapSource == NULL) {
            CFRelease(gTap);
            gTap = NULL;
            gWaitingForPermission = YES;
            PlasmojiRefreshStatusItem();
            return -1;
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), gTapSource, kCFRunLoopCommonModes);
        CGEventTapEnable(gTap, true);
        gTapInstalled = YES;
        gWaitingForPermission = NO;
        PlasmojiRefreshStatusItem();
        return 0;
    }
}

int plasmoji_shell_next_event(int timeout_ms, char *buf, int cap) {
    if (buf == NULL || cap <= 0) {
        return 0;
    }
    @autoreleasepool {
        PlasmojiSetUpApp();
        if (PlasmojiIsConfined() && kill(PlasmojiTargetPid(), 0) != 0) {
            return PlasmojiCopyToBuffer(@"quit", buf, cap); /* the target is gone */
        }
        NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:(NSTimeInterval)timeout_ms / 1000.0];

        /* Drain any ready AppKit / run-loop events once with no wait,
         * then block until an event arrives or the deadline expires. */
        BOOL firstPass = YES;
        for (;;) {
            NSString *event = PlasmojiDequeue();
            if (event != nil) {
                return PlasmojiCopyToBuffer(event, buf, cap);
            }
            NSDate *waitUntil = firstPass ? [NSDate distantPast] : deadline;
            firstPass = NO;
            if ([waitUntil timeIntervalSinceNow] <= 0 && waitUntil == deadline) {
                return 0;
            }
            NSEvent *nsEvent = [NSApp nextEventMatchingMask:NSEventMaskAny
                                                  untilDate:waitUntil
                                                     inMode:NSDefaultRunLoopMode
                                                    dequeue:YES];
            if (nsEvent != nil) {
                if (!(nsEvent.type == NSEventTypeApplicationDefined &&
                      nsEvent.subtype == kPlasmojiWakeupSubtype)) {
                    [NSApp sendEvent:nsEvent];
                }
                continue;
            }
            event = PlasmojiDequeue();
            if (event != nil) {
                return PlasmojiCopyToBuffer(event, buf, cap);
            }
            if ([deadline timeIntervalSinceNow] <= 0) {
                return 0;
            }
        }
    }
}

/* Caret rectangle in Cocoa coordinates (bottom-left origin), or an
 * empty rect when Accessibility cannot tell us. */
static NSRect PlasmojiCaretRect(void) {
    NSRect result = NSZeroRect;
    if (PlasmojiIsConfined()) {
        return result; /* the focused element belongs to the user's app */
    }
    AXUIElementRef system = AXUIElementCreateSystemWide();
    if (system == NULL) {
        return result;
    }
    CFTypeRef focused = NULL;
    if (AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute, &focused) ==
            kAXErrorSuccess &&
        focused != NULL) {
        CFTypeRef range = NULL;
        if (AXUIElementCopyAttributeValue((AXUIElementRef)focused,
                                          kAXSelectedTextRangeAttribute, &range) ==
                kAXErrorSuccess &&
            range != NULL) {
            CFTypeRef bounds = NULL;
            if (AXUIElementCopyParameterizedAttributeValue(
                    (AXUIElementRef)focused, kAXBoundsForRangeParameterizedAttribute,
                    range, &bounds) == kAXErrorSuccess &&
                bounds != NULL) {
                CGRect axRect = CGRectZero;
                if (AXValueGetType((AXValueRef)bounds) == kAXValueCGRectType &&
                    AXValueGetValue((AXValueRef)bounds, kAXValueCGRectType, &axRect) &&
                    axRect.size.height > 0 && isfinite(axRect.origin.x) &&
                    isfinite(axRect.origin.y)) {
                    /* AX coordinates are top-left origin relative to the
                     * primary screen; flip into Cocoa coordinates. */
                    CGFloat primaryHeight = NSScreen.screens.firstObject.frame.size.height;
                    result = NSMakeRect(axRect.origin.x,
                                        primaryHeight - (axRect.origin.y + axRect.size.height),
                                        axRect.size.width, axRect.size.height);
                }
                CFRelease(bounds);
            }
            CFRelease(range);
        }
        CFRelease(focused);
    }
    CFRelease(system);
    return result;
}

static void PlasmojiEnsurePanel(void) {
    if (gPanel != nil) {
        return;
    }
    gPopupView = [[PlasmojiPopupView alloc] initWithFrame:NSMakeRect(0, 0, kPopupWidth, 100)];
    gPanel = [[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, kPopupWidth, 100)
                                        styleMask:NSWindowStyleMaskBorderless |
                                                  NSWindowStyleMaskNonactivatingPanel
                                          backing:NSBackingStoreBuffered
                                            defer:NO];
    gPanel.level = NSPopUpMenuWindowLevel;
    gPanel.hidesOnDeactivate = NO;
    gPanel.hasShadow = YES;
    gPanel.opaque = NO;
    gPanel.backgroundColor = NSColor.clearColor;
    gPanel.releasedWhenClosed = NO;
    gPanel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                                NSWindowCollectionBehaviorFullScreenAuxiliary;
    gPanel.contentView = gPopupView;
}

void plasmoji_shell_show_popup(const char *lines, int len, int selected) {
    @autoreleasepool {
        PlasmojiSetUpApp();
        NSString *text = PlasmojiStringFromBytes(lines, len);
        NSMutableArray<NSArray<NSString *> *> *rows = [NSMutableArray array];
        for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
            if (line.length == 0) {
                continue;
            }
            [rows addObject:[line componentsSeparatedByString:@"\t"]];
            if ((NSInteger)rows.count >= kPopupMaxRows) {
                break;
            }
        }
        if (rows.count == 0) {
            plasmoji_shell_hide_popup();
            return;
        }

        PlasmojiEnsurePanel();
        gPopupView.rows = rows;
        gPopupView.selected = selected;
        CGFloat height = (CGFloat)rows.count * kPopupRowHeight + 2.0 * kPopupPadding;
        [gPanel setContentSize:NSMakeSize(kPopupWidth, height)];
        [gPopupView setNeedsDisplay:YES];

        /* Anchor below the caret, flipping above it near the screen
         * bottom; fall back to the mouse when AX has no caret. */
        NSRect caret = PlasmojiCaretRect();
        NSPoint anchorTop;
        NSPoint anchorBottom;
        if (!NSIsEmptyRect(caret)) {
            anchorTop = NSMakePoint(caret.origin.x, caret.origin.y + caret.size.height);
            anchorBottom = NSMakePoint(caret.origin.x, caret.origin.y);
        } else {
            NSPoint mouse = [NSEvent mouseLocation];
            anchorTop = mouse;
            anchorBottom = mouse;
        }

        NSScreen *screen = nil;
        for (NSScreen *candidate in NSScreen.screens) {
            if (NSPointInRect(anchorBottom, candidate.frame)) {
                screen = candidate;
                break;
            }
        }
        if (screen == nil) {
            screen = NSScreen.mainScreen;
        }
        NSRect visible = screen.visibleFrame;

        CGFloat x = anchorBottom.x;
        if (x + kPopupWidth > NSMaxX(visible)) {
            x = NSMaxX(visible) - kPopupWidth;
        }
        if (x < NSMinX(visible)) {
            x = NSMinX(visible);
        }
        CGFloat y = anchorBottom.y - height - 4.0;
        if (y < NSMinY(visible)) {
            y = anchorTop.y + 4.0; /* flip above the caret */
        }
        if (y + height > NSMaxY(visible)) {
            y = NSMaxY(visible) - height;
        }
        if (PlasmojiIsConfined()) {
            x = -10000.0; /* off every screen */
            y = -10000.0;
        }
        [gPanel setFrameOrigin:NSMakePoint(x, y)];
        [gPanel orderFrontRegardless];
        gPopupVisible = YES;
    }
}

void plasmoji_shell_hide_popup(void) {
    @autoreleasepool {
        if (gPanel != nil) {
            [gPanel orderOut:nil];
        }
        gPopupVisible = NO;
    }
}

void plasmoji_shell_insert(const char *utf8, int len, int delete_chars) {
    @autoreleasepool {
        PlasmojiBeginInsert();
        PlasmojiDeleteChars(delete_chars);
        NSString *text = PlasmojiStringFromBytes(utf8, len);
        if (text.length == 0) {
            PlasmojiEndInsert();
            return;
        }

        /* Type in chunks of at most 16 UTF-16 units, never splitting a
         * composed character sequence (emoji ZWJ sequences, flags). */
        NSUInteger index = 0;
        while (index < text.length) {
            NSUInteger chunkEnd = index;
            while (chunkEnd < text.length) {
                NSRange sequence = [text rangeOfComposedCharacterSequenceAtIndex:chunkEnd];
                if (chunkEnd > index && NSMaxRange(sequence) - index > 16) {
                    break;
                }
                chunkEnd = NSMaxRange(sequence);
            }
            NSString *chunk = [text substringWithRange:NSMakeRange(index, chunkEnd - index)];
            UniChar chars[256];
            NSUInteger chunkLength = MIN(chunk.length, (NSUInteger)256);
            [chunk getCharacters:chars range:NSMakeRange(0, chunkLength)];

            CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStatePrivate);
            CGEventRef down = CGEventCreateKeyboardEvent(source, 0, YES);
            if (down != NULL) {
                CGEventSetFlags(down, 0);
                CGEventKeyboardSetUnicodeString(down, chunkLength, chars);
                CGEventSetIntegerValueField(down, kCGEventSourceUserData,
                                            kPlasmojiSyntheticMark);
                PlasmojiPostEvent(down);
                CFRelease(down);
            }
            CGEventRef up = CGEventCreateKeyboardEvent(source, 0, NO);
            if (up != NULL) {
                CGEventSetFlags(up, 0);
                CGEventSetIntegerValueField(up, kCGEventSourceUserData,
                                            kPlasmojiSyntheticMark);
                PlasmojiPostEvent(up);
                CFRelease(up);
            }
            if (source != NULL) {
                CFRelease(source);
            }
            PlasmojiPumpWait(0.002);
            index = chunkEnd;
        }
        PlasmojiEndInsert();
    }
}

/* Snapshot/restore so pasting an image does not clobber the user's
 * clipboard (Rocket-style politeness). */
static NSArray<NSDictionary<NSString *, NSData *> *> *PlasmojiPasteboardSnapshot(NSPasteboard *pb) {
    NSMutableArray<NSDictionary<NSString *, NSData *> *> *snapshot = [NSMutableArray array];
    for (NSPasteboardItem *item in pb.pasteboardItems) {
        NSMutableDictionary<NSString *, NSData *> *types = [NSMutableDictionary dictionary];
        for (NSString *type in item.types) {
            NSData *data = [item dataForType:type];
            if (data != nil) {
                types[type] = data;
            }
        }
        if (types.count > 0) {
            [snapshot addObject:types];
        }
    }
    return snapshot;
}

static void PlasmojiPasteboardRestore(NSPasteboard *pb,
                                      NSArray<NSDictionary<NSString *, NSData *> *> *snapshot) {
    [pb clearContents];
    NSMutableArray<NSPasteboardItem *> *items = [NSMutableArray array];
    for (NSDictionary<NSString *, NSData *> *types in snapshot) {
        NSPasteboardItem *item = [[NSPasteboardItem alloc] init];
        for (NSString *type in types) {
            [item setData:types[type] forType:type];
        }
        [items addObject:item];
    }
    if (items.count > 0) {
        [pb writeObjects:items];
    }
}

int plasmoji_shell_insert_file(const char *path, int len, int delete_chars) {
    @autoreleasepool {
        if (PlasmojiIsConfined()) {
            return -1; /* pasting would go through the user's clipboard */
        }
        NSString *pathString = PlasmojiStringFromBytes(path, len);
        NSData *data = [NSData dataWithContentsOfFile:pathString];
        if (data == nil) {
            return -1;
        }

        PlasmojiBeginInsert();
        PlasmojiDeleteChars(delete_chars);

        NSPasteboard *pb = [NSPasteboard generalPasteboard];
        NSArray<NSDictionary<NSString *, NSData *> *> *snapshot = PlasmojiPasteboardSnapshot(pb);

        NSString *extension = pathString.pathExtension.lowercaseString;
        NSString *imageType = nil;
        if ([extension isEqualToString:@"gif"]) {
            imageType = @"public.gif";
        } else if ([extension isEqualToString:@"png"]) {
            imageType = NSPasteboardTypePNG;
        } else if ([extension isEqualToString:@"jpg"] || [extension isEqualToString:@"jpeg"]) {
            imageType = @"public.jpeg";
        } else if ([extension isEqualToString:@"tiff"] || [extension isEqualToString:@"tif"]) {
            imageType = NSPasteboardTypeTIFF;
        }

        NSPasteboardItem *item = [[NSPasteboardItem alloc] init];
        NSURL *fileURL = [NSURL fileURLWithPath:pathString];
        [item setString:fileURL.absoluteString forType:NSPasteboardTypeFileURL];
        if (imageType != nil) {
            [item setData:data forType:imageType];
        }
        [pb clearContents];
        [pb writeObjects:@[item]];
        NSInteger ourChangeCount = pb.changeCount;

        PlasmojiPumpWait(0.030);
        PlasmojiPostKey(9, YES, kCGEventFlagMaskCommand); /* Cmd+V */
        PlasmojiPostKey(9, NO, kCGEventFlagMaskCommand);
        PlasmojiEndInsert();

        /* Restore the old clipboard once the target app has had time
         * to read the paste, unless the user copied something since. */
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.7 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
                           if (pb.changeCount == ourChangeCount) {
                               PlasmojiPasteboardRestore(pb, snapshot);
                           }
                       });
        return 0;
    }
}

void plasmoji_shell_set_paused(int paused) {
    @autoreleasepool {
        PlasmojiSetUpApp();
        gPaused = paused != 0;
        if (gPaused) {
            PlasmojiDiscardHeldEvents();
        }
        PlasmojiRefreshStatusItem();
        gPauseItem.title = gPaused ? @"Resume" : @"Pause";
    }
}

int plasmoji_shell_frontmost_app(char *buf, int cap) {
    @autoreleasepool {
        NSString *bundleID = PlasmojiIsConfined()
            ? @"plasmoji.target"
            : [NSWorkspace sharedWorkspace].frontmostApplication.bundleIdentifier;
        return PlasmojiCopyToBuffer(bundleID ?: @"", buf, cap);
    }
}

int plasmoji_shell_config_dir(char *buf, int cap) {
    @autoreleasepool {
        const char *override = getenv("PLASMOJI_CONFIG_DIR");
        NSString *dir = override != NULL && override[0] != '\0'
            ? [NSString stringWithUTF8String:override]
            : [NSHomeDirectory()
                  stringByAppendingPathComponent:@"Library/Application Support/Plasmoji"];
        [[NSFileManager defaultManager] createDirectoryAtPath:dir
                                  withIntermediateDirectories:YES
                                                   attributes:nil
                                                        error:NULL];
        return PlasmojiCopyToBuffer(dir, buf, cap);
    }
}

static NSTask *gBrowseTask = nil;

int plasmoji_shell_open_browse(void) {
    @autoreleasepool {
        if (gBrowseTask != nil && gBrowseTask.isRunning) {
            NSRunningApplication *app =
                [NSRunningApplication runningApplicationWithProcessIdentifier:gBrowseTask.processIdentifier];
            if (app != nil) {
                [app activateWithOptions:0];
                return 0;
            }
        }
        NSString *path = nil;
        const char *override = getenv("PLASMOJI_BROWSE");
        if (override != NULL && override[0] != '\0') {
            path = [NSString stringWithUTF8String:override];
        } else {
            NSString *executable = [NSBundle mainBundle].executablePath;
            path = [[executable stringByDeletingLastPathComponent]
                stringByAppendingPathComponent:@"plasmoji-browse"];
        }
        if (![[NSFileManager defaultManager] isExecutableFileAtPath:path]) {
            return -1;
        }
        NSTask *task = [[NSTask alloc] init];
        task.executableURL = [NSURL fileURLWithPath:path];
        task.arguments = @[];
        NSError *error = nil;
        if (![task launchAndReturnError:&error]) {
            return -1;
        }
        gBrowseTask = task;
        return 0;
    }
}
