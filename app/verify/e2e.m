/* Types at the real daemon and reads what comes out (`./tool e2e`).
 *
 *   shortcode-e2e DAEMON CONFIG_DIR typing|inserting|fast|settings|hotkey|websites|refusal
 *
 * Each group has its own process, daemon and settings folder, so they
 * can run at the same time.
 *
 * This process is the app being typed into: an off-screen text view that
 * never becomes active. It starts the daemon confined to its own pid
 * (SHORTCODE_TARGET_PID), so nothing the user types is seen and nothing
 * typed here reaches another app. The daemon quits when this process
 * ends, however it ends.
 *
 * Exits 0 when every case passed, 1 when one failed, 77 when the Mac
 * does not allow the test now.
 */
#import <Carbon/Carbon.h>
#import <Cocoa/Cocoa.h>

enum { kSkipped = 77 };

static NSTextView *gText = nil;
static NSView *gFocus = nil; /* what Accessibility says has the focus */
static NSString *gDaemon = nil;
static NSString *gConfig = nil;
static int gFailures = 0;
static int gPasses = 0;
static int gChords = 0; /* Control-Shift-Space that reached this app */

@interface QuietTextView : NSTextView
@end

@implementation QuietTextView
- (void)complete:(id)sender {
    (void)sender; /* Escape would open the system completion list */
}
@end

/* Looks like a web page to Accessibility, and counts who asks for its address. */
@interface WebPage : NSView
@property(copy) NSString *address;
@property(copy) NSAccessibilityRole role;
@property int asked;
@end

@implementation WebPage
- (BOOL)isAccessibilityElement {
    return YES;
}
- (NSAccessibilityRole)accessibilityRole {
    return self.role;
}
- (NSURL *)accessibilityURL {
    self.asked++;
    return [NSURL URLWithString:self.address];
}
@end

/* The app is never active, so AppKit would drop its key events. */
@interface TargetApp : NSApplication
@end

@implementation TargetApp
- (id)accessibilityFocusedUIElement {
    return gFocus;
}
- (void)sendEvent:(NSEvent *)event {
    if (event.type == NSEventTypeKeyDown && event.keyCode == kVK_Space &&
        (event.modifierFlags & NSEventModifierFlagControl) != 0) {
        gChords++;
    } else if (event.type == NSEventTypeKeyDown) {
        [gText interpretKeyEvents:@[event]];
    } else if (event.type != NSEventTypeKeyUp) {
        [super sendEvent:event];
    }
}
@end

static void Pump(NSTimeInterval seconds) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    NSEvent *event;
    while ((event = [NSApp nextEventMatchingMask:NSEventMaskAny
                                       untilDate:until
                                          inMode:NSDefaultRunLoopMode
                                         dequeue:YES]) != nil) {
        [NSApp sendEvent:event];
    }
}

static BOOL PumpUntil(NSTimeInterval seconds, BOOL (^done)(void)) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:seconds];
    while (!done()) {
        if (until.timeIntervalSinceNow <= 0) {
            return NO;
        }
        Pump(0.01);
    }
    return YES;
}

/* ------------------------------------------------------------------ */
/* Typing                                                              */
/* ------------------------------------------------------------------ */

static void Key(CGKeyCode code, UniChar character) {
    for (int down = 1; down >= 0; down--) {
        CGEventRef event = CGEventCreateKeyboardEvent(NULL, code, down);
        CGEventSetFlags(event, 0);
        CGEventKeyboardSetUnicodeString(event, 1, &character);
        CGEventPostToPid(getpid(), event);
        CFRelease(event);
    }
}

static void Chord(void) {
    for (int down = 1; down >= 0; down--) {
        CGEventRef event = CGEventCreateKeyboardEvent(NULL, kVK_Space, down);
        CGEventSetFlags(event, kCGEventFlagMaskControl | kCGEventFlagMaskShift);
        CGEventPostToPid(getpid(), event);
        CFRelease(event);
    }
    Pump(0.3);
}

/* Whether Type posts all keys at once, as a very fast typist, a text expander
 * or a busy Mac would. */
static BOOL gAtOnce = NO;

/* Plain characters, plus ↵ ⇥ ⎋ ⌫ ↑ ↓ for the keys of the same name and
 * … for a short rest. */
static void Type(NSString *keys) {
    for (NSUInteger i = 0; i < keys.length; i++) {
        unichar c = [keys characterAtIndex:i];
        BOOL named = YES;
        if (c == u'…') {
            Pump(0.3);
            continue;
        }
        CGKeyCode code = 0;
        UniChar character = c;
        switch (c) {
            case u'↵': code = kVK_Return; character = '\r'; break;
            case u'⇥': code = kVK_Tab; character = '\t'; break;
            case u'⎋': code = kVK_Escape; character = 0x1B; break;
            case u'⌫': code = kVK_Delete; character = 0x7F; break;
            case u'↑': code = kVK_UpArrow; character = NSUpArrowFunctionKey; break;
            case u'↓': code = kVK_DownArrow; character = NSDownArrowFunctionKey; break;
            default: named = NO; break;
        }
        if (named && !gAtOnce) {
            Pump(0.12); /* the popup must be up before a key that acts on it */
        }
        Key(code, character);
        if (!gAtOnce) {
            Pump(0.02);
        }
    }
}

static NSString *Visible(NSString *text) {
    return [[text stringByReplacingOccurrencesOfString:@"\n" withString:@"↵"]
        stringByReplacingOccurrencesOfString:@"\t" withString:@"⇥"];
}

static void Report(BOOL passed, NSString *what, NSString *detail) {
    printf("%s  %s%s%s\n", passed ? "pass" : "FAIL", what.UTF8String, detail.length > 0 ? ": " : "",
           detail.UTF8String);
    fflush(stdout);
    if (passed) {
        gPasses++;
    } else {
        gFailures++;
    }
}

/* Types `keys` into the empty text view and returns what is there once it
 * is `expected`, or once waiting longer is pointless. */
static NSString *Result(NSString *keys, NSString *expected) {
    /* A space first: a shortcode starts at the start of a word. */
    gText.string = @"";
    Type([@" " stringByAppendingString:keys]);
    NSString *full = [@" " stringByAppendingString:expected];
    PumpUntil(1.5, ^{ return [gText.string isEqualToString:full]; });
    Pump(0.15); /* and it must stay that way */
    return [gText.string hasPrefix:@" "] ? [gText.string substringFromIndex:1]
                                         : [gText.string copy];
}

/* The day after today, as `{date+1}` writes it. */
static NSString *Tomorrow(void) {
    NSDateFormatter *format = [[NSDateFormatter alloc] init];
    format.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    format.dateFormat = @"yyyy-MM-dd";
    NSDate *now = [NSDate date];
    return [format stringFromDate:[NSCalendar.currentCalendar dateByAddingUnit:NSCalendarUnitDay
                                                                        value:1
                                                                       toDate:now
                                                                      options:0]];
}

static void Expect(NSString *what, NSString *keys, NSString *expected) {
    NSString *got = Result(keys, expected);
    BOOL passed = [got isEqualToString:expected];
    Report(passed, what,
           passed ? [NSString stringWithFormat:@"%@ gave %@", keys, Visible(got)]
                  : [NSString stringWithFormat:@"%@ gave \"%@\", not \"%@\"", keys, Visible(got),
                                               Visible(expected)]);
}

/* A defect nobody has fixed yet: not a failure, until it is gone and this
 * should be an Expect. */
__attribute__((unused))
static void KnownDefect(NSString *what, NSString *keys, NSString *expected) {
    NSString *got = Result(keys, expected);
    if ([got isEqualToString:expected]) {
        Report(NO, what, @"this known defect is fixed; change KnownDefect to Expect in e2e.m");
        return;
    }
    printf("KNOWN DEFECT  %s: %s gave \"%s\", not \"%s\"\n", what.UTF8String, keys.UTF8String,
           Visible(got).UTF8String, Visible(expected).UTF8String);
    fflush(stdout);
}

/* ------------------------------------------------------------------ */
/* The daemon                                                          */
/* ------------------------------------------------------------------ */

static NSString *ConfigPath(NSString *name) {
    return [gConfig stringByAppendingPathComponent:name];
}

/* macOS answers "is this process trusted" through these two services. */
static NSString *const kNoAccessibility =
    @"(version 1)(allow default)(deny mach-lookup (global-name \"com.apple.tccd\") "
     "(global-name \"com.apple.tccd.system\"))";

static NSTask *Daemon(NSString *target, BOOL withoutAccessibility) {
    NSTask *task = [[NSTask alloc] init];
    if (withoutAccessibility) {
        /* If the guard under test is ever broken, the daemon must still
         * be unable to watch the user's keyboard. */
        task.executableURL = [NSURL fileURLWithPath:@"/usr/bin/sandbox-exec"];
        task.arguments = @[@"-p", kNoAccessibility, gDaemon];
    } else {
        task.executableURL = [NSURL fileURLWithPath:gDaemon];
    }
    NSMutableDictionary *environment = [NSProcessInfo.processInfo.environment mutableCopy];
    environment[@"SHORTCODE_TARGET_PID"] = target;
    environment[@"SHORTCODE_CONFIG_DIR"] = gConfig;
    environment[@"SHORTCODE_BROWSE"] = @"/usr/bin/false"; /* never a window */
    task.environment = environment;
    task.standardInput = NSFileHandle.fileHandleWithNullDevice;
    task.standardOutput = NSFileHandle.fileHandleWithNullDevice;
    return task;
}

static void Stop(NSTask *task) {
    if (!task.running) {
        return;
    }
    [task terminate];
    if (!PumpUntil(2, ^{ return (BOOL)!task.running; })) {
        kill(task.processIdentifier, SIGKILL);
        [task waitUntilExit];
    }
}

static BOOL HasTap(pid_t pid) {
    CGEventTapInformation taps[256];
    uint32_t count = 0;
    CGGetEventTapList(256, taps, &count);
    for (uint32_t i = 0; i < count; i++) {
        if (taps[i].tappingProcess == pid) {
            return YES;
        }
    }
    return NO;
}

static void RunRefusal(void) {
    NSArray<NSString *> *targets = @[@"", @"abc", @"0", @"-1", @"1", @"99999999"];
    NSMutableArray<NSTask *> *tasks = [NSMutableArray array];
    for (NSString *target in targets) {
        NSTask *task = Daemon(target, YES);
        [task launchAndReturnError:NULL];
        [tasks addObject:task];
    }
    NSMutableSet<NSNumber *> *tapped = [NSMutableSet set];
    PumpUntil(5, ^{
        BOOL running = NO;
        for (NSTask *task in tasks) {
            if (HasTap(task.processIdentifier)) {
                [tapped addObject:@(task.processIdentifier)];
            }
            running = running || task.running;
        }
        return (BOOL)!running;
    });
    for (NSUInteger i = 0; i < targets.count; i++) {
        NSTask *task = tasks[i];
        NSString *what = [NSString stringWithFormat:@"target \"%@\" is refused", targets[i]];
        if (task.running) {
            Stop(task);
            Report(NO, what, @"the daemon kept running");
        } else if ([tapped containsObject:@(task.processIdentifier)]) {
            Report(NO, what, @"it opened an event tap");
        } else {
            Report(task.terminationStatus == 2, what,
                   [NSString stringWithFormat:@"exit %d, no event tap", task.terminationStatus]);
        }
    }
}

static NSDate *Modified(NSString *name) {
    return [NSFileManager.defaultManager attributesOfItemAtPath:ConfigPath(name) error:NULL]
        .fileModificationDate;
}

static void WriteConfig(NSString *text) {
    [text writeToFile:ConfigPath(@"config.txt") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
}

/* The daemon rewrites its status and then rereads the settings, so a
 * status newer than the settings means they are about to be read. */
static BOOL ChangeSettings(NSString *text) {
    WriteConfig(text);
    NSDate *written = Modified(@"config.txt");
    BOOL seen = PumpUntil(6, ^{
        return (BOOL)([Modified(@"status.txt") compare:written] == NSOrderedDescending);
    });
    Pump(0.1);
    return seen;
}

static BOOL Skip(void) {
    const char *reason = NULL;
    if (!AXIsProcessTrusted()) {
        reason = "this terminal or agent has no Accessibility permission";
    } else if (IsSecureEventInputEnabled()) {
        reason = "an app holds secure keyboard input (a password field, or Terminal's Secure "
                 "Keyboard Entry); try again when it is closed";
    }
    if (reason != NULL) {
        printf("SKIPPED  %s\n", reason);
    }
    return reason != NULL;
}

static void RunTyping(void) {
    Expect(@"closing trigger", @":smile:", @"😄");
    Expect(@"Enter", @":smi↵", @"😄");
    Expect(@"Tab", @":smi⇥", @"😄");
    Expect(@"Down twice, Enter", @":smi↓↓↵", @"😃");
    Expect(@"Down twice, Up, Enter", @":smi↓↓↑↵", @"😏");
    Expect(@"Escape closes the popup, Enter is the app's again", @":smi⎋↵", @":smi\n");
    Expect(@"backspace edits the query", @":smx⌫i↵", @"😄");
    Expect(@"backspace over the trigger cancels", @":s⌫⌫a↵", @"a\n");
    Expect(@"Enter without a match is the app's", @":zzqxj↵", @":zzqxj\n");
    Expect(@"plain text", @"plain", @"plain");
    Expect(@"a colon inside a word", @"10:30:", @"10:30:");
}

static void RunInserting(void) {
    Expect(@"the closing trigger", @":smile:", @"😄");
    Expect(@"text around it", @"hi :tada:… you", @"hi 🎉 you");
    Expect(@"text straight after closing trigger", @"hi :tada: you", @"hi 🎉 you");
    Expect(@"back-to-back triggers without a pause", @":smile: :tada:", @"😄 🎉");
    Expect(@"a flag of 14 code units", @":scotland:", @"🏴󠁧󠁢󠁳󠁣󠁴󠁿");
    Expect(@"custom snippet", @":kaomoji:", @"¯\\_(ツ)_/¯");
    Expect(@"custom snippet of two lines", @":sig:", @"Best,\nSam");
    Expect(@"a custom snippet wins over the built-in emoji of the same name", @":shrug:", @"mine");

    /* Midnight can pass while this types. */
    NSString *before = Tomorrow();
    NSString *day = Result(@":today:", [@"Due " stringByAppendingString:before]);
    BOOL isDay = [day isEqualToString:[@"Due " stringByAppendingString:before]] ||
                 [day isEqualToString:[@"Due " stringByAppendingString:Tomorrow()]];
    Report(isDay, @"a snippet with tomorrow's date", [@":today: gave " stringByAppendingString:day]);

    NSString *stats = [NSString stringWithContentsOfFile:ConfigPath(@"stats.txt")
                                                encoding:NSUTF8StringEncoding
                                                   error:NULL];
    Report([stats containsString:@"smile 2\n"] && [stats containsString:@"tada 3\n"] &&
               [stats containsString:@"kaomoji 1\n"],
           @"uses are counted",
           [[stats stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet]
               stringByReplacingOccurrencesOfString:@"\n" withString:@", "]);
}

static void BigPack(void) {
    NSString *folder = ConfigPath(@"packs/big");
    [NSFileManager.defaultManager createDirectoryAtPath:folder
                            withIntermediateDirectories:YES
                                             attributes:nil
                                                  error:NULL];
    for (int i = 0; i < 5000; i++) {
        NSString *name = [NSString stringWithFormat:@"pack_picture_%d.png", i];
        [NSData.data writeToFile:[folder stringByAppendingPathComponent:name] atomically:NO];
    }
    WriteConfig(@"trigger = :\nexclusions = none\npack = big\n");
}

/* Every key is posted before the daemon can look at the first, so those after
 * a shortcode must be kept from the app until it is replaced. */
static void RunFast(void) {
    gAtOnce = YES;
    Expect(@"one shortcode", @":smile:", @"😄");
    Expect(@"two shortcodes", @":smile: :tada:", @"😄 🎉");
    Expect(@"three, and text after them", @":smile: :tada: :rocket: end", @"😄 🎉 🚀 end");
    Expect(@"text around a shortcode", @"hi :tada: you there", @"hi 🎉 you there");
    Expect(@"text after Enter", @":smi↵ok", @"😄ok");
    Expect(@"Down, Enter and text", @":smi↓↓↵ok", @"😃ok");
    Expect(@"Escape, then Enter for the app", @":smi⎋↵ok", @":smi\nok");
    Expect(@"lines of text with colons", @"a: b↵c: d↵10:30↵", @"a: b\nc: d\n10:30\n");
}

static void RunSettings(void) {
    Expect(@"the first settings", @":smile:", @"😄");
    if (!ChangeSettings(@"trigger = :\nexclude_app = shortcode.target\n")) {
        Report(NO, @"settings are reread", @"no sign of it within 6 s");
        return;
    }
    Expect(@"nothing happens in an excluded app", @":smile:", @":smile:");
    if (!ChangeSettings(@"trigger = ;\nskin_tone = medium\nexclusions = none\n"
                         "snippet :later: = added while running\n")) {
        Report(NO, @"settings are reread again", @"no sign of it within 6 s");
        return;
    }
    Expect(@"a new trigger, without a restart", @";smile;", @"😄");
    Expect(@"the old trigger is plain text", @":smile:", @":smile:");
    Expect(@"a new skin tone", @";thumbsup;", @"👍🏽");
    Expect(@"a new snippet", @";later;", @"added while running");
}

/* What the daemon asked the window for since the last call, or "". */
static NSString *TabRequest(void) {
    NSString *path = ConfigPath(@"tab-request.txt");
    NSString *tab = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    [NSFileManager.defaultManager removeItemAtPath:path error:NULL];
    return [tab ?: @"" stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet];
}

static void ExpectChord(NSString *what, BOOL opens) {
    int before = gChords;
    Chord();
    NSString *tab = TabRequest();
    int reached = gChords - before;
    Report([tab isEqualToString:opens ? @"emoji" : @""] && reached == (opens ? 0 : 1), what,
           [NSString stringWithFormat:@"tab asked for \"%@\", %d reached the app", tab, reached]);
}

static void RunHotkey(void) {
    ExpectChord(@"without a hotkey the keys are the app's", NO);
    if (!ChangeSettings(@"trigger = :\nexclusions = none\nhotkey = control-shift-space\n")) {
        Report(NO, @"settings are reread", @"no sign of it within 6 s");
        return;
    }
    gText.string = @"";
    Type(@" :smi");
    Pump(0.12);
    ExpectChord(@"the hotkey opens the window, and the app does not get it", YES);
    Type(@"↵");
    PumpUntil(1.5, ^{ return [gText.string isEqualToString:@" :smi\n"]; });
    Report([gText.string isEqualToString:@" :smi\n"], @"it closed the popup, so Enter is the app's",
           Visible(gText.string));
    Expect(@"typing goes on as before", @":smile:", @"😄");
    if (!ChangeSettings(@"trigger = :\nexclude_app = shortcode.target\nhotkey = control-shift-space\n")) {
        Report(NO, @"settings are reread again", @"no sign of it within 6 s");
        return;
    }
    ExpectChord(@"the hotkey works in an excluded app too", YES);
}

static void RunWebsites(void) {
    /* Put the text view in a page. */
    NSWindow *window = gText.window;
    WebPage *page = [[WebPage alloc] initWithFrame:gText.frame];
    window.contentView = page;
    [page addSubview:gText];
    page.role = @"AXWebArea";
    page.address = @"https://docs.example.com/a?b=c";

    Expect(@"without sites to pause on", @":smile:", @"😄");
    Report(page.asked == 0, @"and then nobody asks which page it is",
           [NSString stringWithFormat:@"asked %d times", page.asked]);
    if (!ChangeSettings(@"trigger = :\nexclusions = none\nexclude_site = example.com\n")) {
        Report(NO, @"settings are reread", @"no sign of it within 6 s");
        return;
    }
    Expect(@"nothing happens on a paused website", @":smile:", @":smile:");
    Expect(@"and Enter is the page's", @":smi↵", @":smi\n");
    Report(page.asked > 0, @"the address came from the page",
           [NSString stringWithFormat:@"asked %d times", page.asked]);
    page.address = @"https://example.org/?from=example.com";
    Expect(@"another website in the same browser", @":smile:", @"😄");
    page.address = @"https://example.com/";
    Expect(@"back on the paused one", @":tada:", @":tada:");
    gAtOnce = YES;
    Expect(@"the same with all keys at once", @"hi :tada: you", @"hi :tada: you");
    gAtOnce = NO;

    /* Some pages draw their own text: then only the window knows its page. */
    page.role = NSAccessibilityGroupRole;
    window.accessibilityDocument = page.address;
    gFocus = page;
    Expect(@"a page that shows no text field", @":tada:", @":tada:");
    gFocus = gText;
    Expect(@"the address bar above a paused website", @":smile:", @"😄");
}

/* Starts a daemon that watches only this process, runs `cases`, stops it. */
static void WithDaemon(void (*cases)(void)) {
    NSTask *daemon = Daemon([NSString stringWithFormat:@"%d", getpid()], NO);
    [daemon launchAndReturnError:NULL];
    PumpUntil(5, ^{
        NSString *status = [NSString stringWithContentsOfFile:ConfigPath(@"status.txt")
                                                     encoding:NSUTF8StringEncoding
                                                        error:NULL];
        return (BOOL)([status containsString:@"accessibility=granted"] || !daemon.running);
    });
    Pump(0.1);
    BOOL watching = daemon.running && HasTap(daemon.processIdentifier);
    Report(watching, @"the daemon watches this process", @"");
    if (watching) {
        cases();
        Report(daemon.running, @"the daemon is still running", @"");
    }
    Stop(daemon);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        NSString *group = argc == 4 ? @(argv[3]) : @"";
        if (![@[@"typing", @"inserting", @"fast", @"settings", @"hotkey", @"websites",
               @"refusal"] containsObject:group]) {
            fprintf(stderr, "run this through ./tool e2e\n");
            return 2;
        }
        gDaemon = @(argv[1]);
        gConfig = @(argv[2]);
        if (Skip()) {
            return kSkipped;
        }

        [TargetApp sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [NSApp finishLaunching];
        NSWindow *window = [[NSWindow alloc] initWithContentRect:NSMakeRect(-10000, -10000, 400, 200)
                                                       styleMask:NSWindowStyleMaskBorderless
                                                         backing:NSBackingStoreBuffered
                                                           defer:NO];
        gText = [[QuietTextView alloc] initWithFrame:NSMakeRect(0, 0, 400, 200)];
        gText.automaticSpellingCorrectionEnabled = NO;
        gText.automaticTextReplacementEnabled = NO;
        gText.automaticQuoteSubstitutionEnabled = NO;
        gText.automaticDashSubstitutionEnabled = NO;
        gText.continuousSpellCheckingEnabled = NO;
        window.contentView = gText;
        gFocus = gText;

        [@"yes\n" writeToFile:ConfigPath(@"onboarded") atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        WriteConfig(@"trigger = :\nexclusions = none\nsnippet :kaomoji: = ¯\\\\_(ツ)_/¯\n"
                     "snippet :sig: = Best,\\nSam\nsnippet :shrug: = mine\n"
                     "snippet :today: = Due {date+1}\n");

        if ([group isEqualToString:@"fast"]) {
            BigPack(); /* as many pictures as a pack can have */
        }

        if ([group isEqualToString:@"refusal"]) {
            RunRefusal();
        } else {
            WithDaemon([group isEqualToString:@"typing"]      ? RunTyping
                       : [group isEqualToString:@"inserting"] ? RunInserting
                       : [group isEqualToString:@"fast"]      ? RunFast
                       : [group isEqualToString:@"hotkey"]    ? RunHotkey
                       : [group isEqualToString:@"websites"]  ? RunWebsites
                                                              : RunSettings);
        }
        if (gFailures > 0 && Skip()) {
            return kSkipped; /* secure input began during the run */
        }
        printf("%d passed, %d failed\n", gPasses, gFailures);
        return gFailures > 0 ? 1 : 0;
    }
}
