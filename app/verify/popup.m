/* Draws the daemon's real popup view into PNGs, in light and dark, with
 * a text description next to each (`./tool shots`). No window, no
 * permissions.
 *
 *   plasmoji-popup list
 *   plasmoji-popup SCENARIO...     into $PLASMOJI_SHOTS
 */
#include "../native/macos.m"
#import <objc/runtime.h>

/* The view draws text and nothing else says where, so the harness
 * listens to the drawing calls themselves. */
static NSMutableString *gDrawn = nil;
static NSMutableString *gFound = nil;

@interface NSString (PlasmojiRecord)
@end

@implementation NSString (PlasmojiRecord)
- (void)plasmoji_recordInRect:(NSRect)rect withAttributes:(NSDictionary *)attributes {
    [self plasmoji_recordInRect:rect withAttributes:attributes]; /* swapped: the original */
    NSFont *font = attributes[NSFontAttributeName];
    NSSize needed = [self sizeWithAttributes:@{NSFontAttributeName: font}];
    [gDrawn appendFormat:@"  text \"%@\" %g,%g %gx%g %gpt%@\n", self, rect.origin.x, rect.origin.y,
                         rect.size.width, rect.size.height, font.pointSize,
                         [attributes[NSForegroundColorAttributeName] isEqual:NSColor.whiteColor]
                             ? @" selected" : @""];
    if (needed.width > rect.size.width) {
        [gFound appendFormat:@"truncated: \"%@\" needs %.0f of %.0f points\n", self,
                             ceil(needed.width), rect.size.width];
    }
}
@end

typedef struct {
    const char *name;
    const char *about;
    int selected;
    const char *lines; /* what the daemon sends plasmoji_shell_show_popup */
} PopupScenario;

static const PopupScenario kScenarios[] = {
    {"popup", "The popup after :smi, second row chosen", 1,
     "😄\t:smile:\tgrinning face with smiling eyes\n"
     "😏\t:smirk:\tsmirking face\n"
     "😃\t:smiley:\tgrinning face with big eyes\n"
     "😸\t:smile_cat:\tgrinning cat with smiling eyes\n"
     "😼\t:smirk_cat:\tcat with wry smile\n"
     "😺\t:smiley_cat:\tgrinning cat\n"
     "😈\t:smiling_imp:\tsmiling face with horns\n"
     "🥲\t:smiling_face_with_tear:\tsmiling face with tear"},
    {"popup-one", "The popup with a single match", 0, "🚀\t:rocket:\trocket"},
    {"popup-long", "Long shortcodes and names, a flag, a skin-tone pair and customs", 0,
     "🧑🏽‍🤝‍🧑🏻\t:people_holding_hands:\tpeople holding hands: medium skin tone, light skin tone\n"
     "🏴󠁧󠁢󠁳󠁣󠁴󠁿\t:scotland:\tflag: Scotland\n"
     "🩸\t:standup-template-for-mondays:\tcustom shortcut\n"
     "🖼️\t:party:\tcustom image\n"
     "🇬🇸\t:south_georgia_south_sandwich_islands:\tflag: South Georgia & South Sandwich Islands"},
};

static BOOL Render(const PopupScenario *scenario, BOOL dark, NSString *name, NSString *dir) {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSString *line in [@(scenario->lines) componentsSeparatedByString:@"\n"]) {
        [rows addObject:[line componentsSeparatedByString:@"\t"]];
    }
    NSRect frame = NSMakeRect(0, 0, kPopupWidth, rows.count * kPopupRowHeight + 2 * kPopupPadding);
    PlasmojiPopupView *view = [[PlasmojiPopupView alloc] initWithFrame:frame];
    view.rows = rows;
    view.selected = scenario->selected;
    view.appearance = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua
                                                         : NSAppearanceNameAqua];
    NSBitmapImageRep *image = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:(NSInteger)frame.size.width * 2
                      pixelsHigh:(NSInteger)frame.size.height * 2
                   bitsPerSample:8
                 samplesPerPixel:4
                        hasAlpha:YES
                        isPlanar:NO
                  colorSpaceName:NSDeviceRGBColorSpace
                     bytesPerRow:0
                    bitsPerPixel:0];
    image.size = frame.size;
    gDrawn = [NSMutableString string];
    gFound = [NSMutableString string];
    [view cacheDisplayInRect:frame toBitmapImageRep:image];
    if (!view.isAccessibilityElement && view.accessibilityChildren.count == 0) {
        [gFound appendString:@"silent: a screen reader finds nothing in the popup\n"];
    }
    NSString *text = [NSString
        stringWithFormat:@"%@: %s, %s\n\nelements (x,y wxh in points)\npopup 0,0 %gx%g\n%@\nlint\n%@",
                         name, scenario->about, dark ? "dark" : "light", frame.size.width,
                         frame.size.height, gDrawn, gFound.length > 0 ? gFound : @"nothing found\n"];
    NSString *path = [dir stringByAppendingPathComponent:name];
    return [[image representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
               writeToFile:[path stringByAppendingPathExtension:@"png"]
                atomically:YES] &&
           [text writeToFile:[path stringByAppendingPathExtension:@"txt"]
                  atomically:YES
                    encoding:NSUTF8StringEncoding
                       error:NULL];
}

static BOOL TestPopupClicks(void) {
    gQueue = [[NSMutableArray alloc] init];
    gQueueLock = [[NSLock alloc] init];
    NSArray *rows = @[
        @[@"😄", @":smile:", @"grinning face"],
        @[@"😏", @":smirk:", @"smirking face"],
        @[@"😃", @":smiley:", @"grinning face with big eyes"],
    ];
    CGFloat height = rows.count * kPopupRowHeight + 2 * kPopupPadding;
    PlasmojiPopupView *view = [[PlasmojiPopupView alloc] initWithFrame:NSMakeRect(0, 0, kPopupWidth, height)];
    view.rows = rows;
    view.selected = 0;

    /* Click center of row 1 (flipped view: y = padding + 1.5 * rowHeight). */
    NSPoint row1 = NSMakePoint(kPopupWidth / 2.0, kPopupPadding + 1.5 * kPopupRowHeight);
    NSEvent *click1 = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
                                         location:row1
                                    modifierFlags:0
                                        timestamp:0
                                     windowNumber:0
                                          context:nil
                                      eventNumber:0
                                       clickCount:1
                                         pressure:1.0];
    [view mouseDown:click1];
    NSString *got = PlasmojiDequeue();
    if (![got isEqualToString:@"click\t1"]) {
        fprintf(stderr, "popup click test failed: expected 'click\\t1', got '%s'\n",
                got ? got.UTF8String : "(nil)");
        return NO;
    }

    /* Click in top padding (outside rows) must not enqueue a click. */
    NSEvent *clickPad = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown
                                           location:NSMakePoint(kPopupWidth / 2.0, 1.0)
                                      modifierFlags:0
                                          timestamp:0
                                       windowNumber:0
                                            context:nil
                                        eventNumber:0
                                         clickCount:1
                                           pressure:1.0];
    [view mouseDown:clickPad];
    NSString *extra = PlasmojiDequeue();
    if (extra != nil) {
        fprintf(stderr, "popup click test failed: padding click enqueued '%s'\n", extra.UTF8String);
        return NO;
    }
    return YES;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        const char *dir = getenv("PLASMOJI_SHOTS");
        BOOL list = argc == 2 && strcmp(argv[1], "list") == 0;
        if (!list && dir == NULL) {
            fprintf(stderr, "run this through ./tool shots\n");
            return 2;
        }
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyProhibited];
        if (!list && !TestPopupClicks()) {
            return 1;
        }
        method_exchangeImplementations(
            class_getInstanceMethod(NSString.class, @selector(drawInRect:withAttributes:)),
            class_getInstanceMethod(NSString.class, @selector(plasmoji_recordInRect:withAttributes:)));
        int wanted = argc - 1, done = 0;
        for (size_t i = 0; i < sizeof kScenarios / sizeof *kScenarios; i++) {
            for (int dark = 0; dark < 2; dark++) {
                NSString *name = [NSString stringWithFormat:@"%s-%s", kScenarios[i].name,
                                                            dark ? "dark" : "light"];
                if (list) {
                    printf("%s\t%s, %s\n", name.UTF8String, kScenarios[i].about, dark ? "dark" : "light");
                }
                for (int a = 1; !list && a < argc; a++) {
                    if ([name isEqualToString:@(argv[a])]) {
                        if (!Render(&kScenarios[i], dark, name, @(dir))) {
                            fprintf(stderr, "%s: could not write the files\n", name.UTF8String);
                            return 1;
                        }
                        done++;
                    }
                }
            }
        }
        return list || done == wanted ? 0 : 1;
    }
}
