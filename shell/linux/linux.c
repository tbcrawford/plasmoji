/* Shortcode Linux shell: X11 type-anywhere, Wayland graceful fallback.
 *
 * Implements shortcode_shell.h. All product logic lives in Blood; this file
 * is OS glue only.
 *
 * How it works on X11:
 *   - Global key watching via the XRecord extension (second display
 *     connection, async intercept). XRecord only *observes*; it cannot
 *     swallow keys.
 *   - Swallowing enter/tab/escape/up/down while the popup is visible is
 *     done with passive XGrabKey grabs on those keysyms (all lock/shift
 *     modifier variants) against the popup window, installed on
 *     show_popup and removed on hide_popup. Grabbed presses are delivered
 *     to us instead of the user's app and enqueued as key events; the
 *     XRecord path suppresses its duplicate observation of those keys.
 *     If a grab fails (another client holds it), we fall back to
 *     observe-only: the key is still reported, but also reaches the app.
 *   - Text insertion uses XTest synthetic key events. Codepoints that are
 *     not on the current keymap are typed by temporarily remapping spare
 *     (NoSymbol) keycodes to the needed unicode keysyms, xdotool-style,
 *     then restoring the keymap. Clipboard paste is only a fallback when
 *     no spare keycode exists.
 *   - The popup is an override-redirect window positioned near the mouse
 *     pointer: the text caret position is not generally available on X11
 *     (no cross-app caret API), so the pointer is the documented fallback.
 *     Rows are drawn with Xft when libXft.so.2 can be dlopen()ed (emoji
 *     font for the glyph, sans for alias/description); otherwise core
 *     fonts draw alias + description only (emoji do not render there).
 *   - Clipboard ownership (image paste, restoring text) is held by a forked
 *     helper process, because an X11 selection owner must stay alive to
 *     serve SelectionRequest events.
 *
 * Wayland: if WAYLAND_DISPLAY is set and DISPLAY is not, init returns -2
 * and Blood prints guidance. The browse window still works (pkg/ui), and
 * users can bind `shortcode-browse` to a compositor hotkey. If DISPLAY is
 * set under Wayland (XWayland), we proceed, but XRecord/grabs only see
 * XWayland clients, not native Wayland apps.
 *
 * Links only -lX11 -ldl (see app/package.blood). libXtst is NOT a link
 * dependency: XRecord/XTest are dlopen()ed from libXtst.so.6 at runtime
 * (the runtime package, e.g. libxtst6, is enough; no -dev package or
 * headers needed, types are declared here). If libXtst.so.6 cannot be
 * loaded, init returns -2. Xft is likewise dlopen()ed.
 */
#define _DEFAULT_SOURCE
#define _POSIX_C_SOURCE 200809L

#include "shortcode_shell.h"

#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>

#include <ctype.h>
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

/* ------------------------------------------------------------------ */
/* XRecord / XTest declarations (normally <X11/extensions/record.h>    */
/* and <X11/extensions/XTest.h> from libxtst-dev). Layouts are the     */
/* stable libXtst ABI.                                                 */
/* ------------------------------------------------------------------ */

typedef unsigned long XRecordClientSpec;
typedef XID XRecordContext;
#define SHORTCODE_XRecordAllClients ((XRecordClientSpec)3)
#define SHORTCODE_XRecordFromServer 0

typedef struct {
    unsigned char first;
    unsigned char last;
} PlXRecordRange8;

typedef struct {
    unsigned short first;
    unsigned short last;
} PlXRecordRange16;

typedef struct {
    PlXRecordRange8 ext_major;
    PlXRecordRange16 ext_minor;
} PlXRecordExtRange;

typedef struct {
    PlXRecordRange8 core_requests;
    PlXRecordRange8 core_replies;
    PlXRecordExtRange ext_requests;
    PlXRecordExtRange ext_replies;
    PlXRecordRange8 delivered_events;
    PlXRecordRange8 device_events;
    PlXRecordRange8 errors;
    Bool client_started;
    Bool client_died;
} PlXRecordRange;

typedef struct {
    XRecordClientSpec id;
    Time server_time;
    unsigned long client_seq;
    int category;
    Bool client_swapped;
    unsigned char *data;
    unsigned long data_len; /* in 4-byte units */
} PlXRecordInterceptData;

typedef void (*PlXRecordInterceptProc)(XPointer, PlXRecordInterceptData *);

/* Resolved via dlopen("libXtst.so.6") in shortcode_shell_init; call sites
 * use the plain names. All are non-NULL after a successful init. */
static Status (*XRecordQueryVersion)(Display *, int *, int *);
static PlXRecordRange *(*XRecordAllocRange)(void);
static XRecordContext (*XRecordCreateContext)(Display *, int,
                                              XRecordClientSpec *, int,
                                              PlXRecordRange **, int);
static Status (*XRecordEnableContextAsync)(Display *, XRecordContext,
                                           PlXRecordInterceptProc, XPointer);
static Status (*XRecordDisableContext)(Display *, XRecordContext);
static void (*XRecordProcessReplies)(Display *);
static void (*XRecordFreeData)(PlXRecordInterceptData *);

static Bool (*XTestQueryExtension)(Display *, int *, int *, int *, int *);
static int (*XTestFakeKeyEvent)(Display *, unsigned int, Bool, unsigned long);

static int load_xtst(void) {
    if (XTestFakeKeyEvent)
        return 0;
    void *handle = dlopen("libXtst.so.6", RTLD_LAZY | RTLD_LOCAL);
    if (!handle)
        handle = dlopen("libXtst.so", RTLD_LAZY | RTLD_LOCAL);
    if (!handle)
        return -1;
#define LOAD_XTST(sym)                                                         \
    do {                                                                       \
        *(void **)(&sym) = dlsym(handle, #sym);                                \
        if (!sym)                                                              \
            return -1;                                                         \
    } while (0)
    LOAD_XTST(XRecordQueryVersion);
    LOAD_XTST(XRecordAllocRange);
    LOAD_XTST(XRecordCreateContext);
    LOAD_XTST(XRecordEnableContextAsync);
    LOAD_XTST(XRecordDisableContext);
    LOAD_XTST(XRecordProcessReplies);
    LOAD_XTST(XRecordFreeData);
    LOAD_XTST(XTestQueryExtension);
    LOAD_XTST(XTestFakeKeyEvent);
#undef LOAD_XTST
    return 0;
}

/* ------------------------------------------------------------------ */
/* Optional Xft via dlopen (types are the stable libXft ABI).          */
/* ------------------------------------------------------------------ */

typedef struct PlXftDraw PlXftDraw;
typedef struct {
    int ascent;
    int descent;
    int height;
    int max_advance_width;
    void *charset; /* FcCharSet* */
    void *pattern; /* FcPattern* */
} PlXftFont;
typedef struct {
    unsigned short red, green, blue, alpha;
} PlXRenderColor;
typedef struct {
    unsigned long pixel;
    PlXRenderColor color;
} PlXftColor;
typedef struct {
    unsigned short width, height;
    short x, y, x_off, y_off;
} PlXGlyphInfo;

static PlXftDraw *(*pl_XftDrawCreate)(Display *, Drawable, Visual *, Colormap);
static void (*pl_XftDrawDestroy)(PlXftDraw *);
static PlXftFont *(*pl_XftFontOpenName)(Display *, int, const char *);
static void (*pl_XftFontClose)(Display *, PlXftFont *);
static void (*pl_XftDrawStringUtf8)(PlXftDraw *, const PlXftColor *, PlXftFont *,
                                   int, int, const unsigned char *, int);
static Bool (*pl_XftColorAllocName)(Display *, Visual *, Colormap,
                                    const char *, PlXftColor *);
static void (*pl_XftColorFree)(Display *, Visual *, Colormap, PlXftColor *);
static void (*pl_XftTextExtentsUtf8)(Display *, PlXftFont *,
                                     const unsigned char *, int, PlXGlyphInfo *);
static int g_xft_ok = 0;

/* ------------------------------------------------------------------ */
/* State                                                               */
/* ------------------------------------------------------------------ */

#define QUEUE_CAP 64
#define EVENT_CAP 512
#define MAX_ROWS 16
#define ROW_H 28

static Display *g_dpy = NULL;     /* control connection */
static Display *g_rec_dpy = NULL; /* XRecord connection */
static XRecordContext g_rec_ctx = 0;
static Window g_root = None;
static Window g_popup = None;
static GC g_gc = None;
static XFontStruct *g_core_font = NULL;
static PlXftFont *g_xft_font = NULL;
static PlXftFont *g_xft_emoji_font = NULL;
static unsigned long g_bg = 0, g_fg = 0, g_sel_bg = 0, g_alias_fg = 0;
static PlXftColor g_xft_fg, g_xft_alias;
static int g_xft_colors_ok = 0;

static int g_initialized = 0;
static int g_paused = 0;
static int g_popup_visible = 0;
static int g_grabs_active = 0; /* nav-key passive grabs installed */
static int g_popup_w = 320, g_popup_h = 100;

static char g_queue[QUEUE_CAP][EVENT_CAP];
static int g_q_head = 0, g_q_count = 0;

static char *g_rows_text = NULL; /* owned copy, fields NUL-separated */
static const char *g_row_emoji[MAX_ROWS];
static const char *g_row_alias[MAX_ROWS];
static const char *g_row_desc[MAX_ROWS];
static int g_row_count = 0;
static int g_selected = 0;

static char g_last_app[256] = "";
static Atom g_atom_active_window = None;
static Atom g_atom_clipboard = None;
static Atom g_atom_targets = None;
static Atom g_atom_utf8 = None;
static Atom g_atom_text_plain = None;

static int g_x_error = 0;

/* Synthetic key presses we injected (insert/paste) will be observed by
 * XRecord; count them so the record callback can ignore its own echo.
 * The count expires so a missed echo cannot eat real keystrokes forever. */
static int g_synth_pending = 0;
static int64_t g_synth_deadline_ms = 0;

static int64_t now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}

static void sleep_ms(int ms) {
    struct timespec ts;
    ts.tv_sec = ms / 1000;
    ts.tv_nsec = (long)(ms % 1000) * 1000000L;
    nanosleep(&ts, NULL);
}

static int x_error_handler(Display *dpy, XErrorEvent *ev) {
    (void)dpy;
    g_x_error = ev->error_code;
    return 0;
}

static void enqueue(const char *event) {
    if (g_q_count >= QUEUE_CAP)
        return; /* drop newest; Blood drains every loop iteration */
    int idx = (g_q_head + g_q_count) % QUEUE_CAP;
    snprintf(g_queue[idx], EVENT_CAP, "%s", event);
    g_q_count++;
}

static int dequeue(char *buf, int cap) {
    if (g_q_count == 0 || cap <= 0)
        return 0;
    const char *ev = g_queue[g_q_head];
    int len = (int)strlen(ev);
    if (len >= cap)
        len = cap - 1;
    memcpy(buf, ev, (size_t)len);
    buf[len] = '\0';
    g_q_head = (g_q_head + 1) % QUEUE_CAP;
    g_q_count--;
    return len;
}

/* ------------------------------------------------------------------ */
/* Key translation                                                     */
/* ------------------------------------------------------------------ */

static int mods_from_state(unsigned int state) {
    int mods = 0;
    if (state & ShiftMask)
        mods |= 1;
    if (state & ControlMask)
        mods |= 2;
    if (state & Mod1Mask)
        mods |= 4; /* alt */
    if (state & Mod4Mask)
        mods |= 8; /* super */
    return mods;
}

static int is_nav_keysym(KeySym ks) {
    return ks == XK_Return || ks == XK_KP_Enter || ks == XK_Tab ||
           ks == XK_ISO_Left_Tab || ks == XK_Escape || ks == XK_Up ||
           ks == XK_Down || ks == XK_KP_Up || ks == XK_KP_Down;
}

static const char *special_name(KeySym ks) {
    switch (ks) {
    case XK_BackSpace: return "backspace";
    case XK_Return:
    case XK_KP_Enter: return "enter";
    case XK_Tab:
    case XK_ISO_Left_Tab: return "tab";
    case XK_Escape: return "escape";
    case XK_Up:
    case XK_KP_Up: return "up";
    case XK_Down:
    case XK_KP_Down: return "down";
    default: return NULL;
    }
}

static int encode_utf8(uint32_t cp, char *out) {
    if (cp < 0x80) {
        out[0] = (char)cp;
        return 1;
    }
    if (cp < 0x800) {
        out[0] = (char)(0xC0 | (cp >> 6));
        out[1] = (char)(0x80 | (cp & 0x3F));
        return 2;
    }
    if (cp < 0x10000) {
        out[0] = (char)(0xE0 | (cp >> 12));
        out[1] = (char)(0x80 | ((cp >> 6) & 0x3F));
        out[2] = (char)(0x80 | (cp & 0x3F));
        return 3;
    }
    out[0] = (char)(0xF0 | (cp >> 18));
    out[1] = (char)(0x80 | ((cp >> 12) & 0x3F));
    out[2] = (char)(0x80 | ((cp >> 6) & 0x3F));
    out[3] = (char)(0x80 | (cp & 0x3F));
    return 4;
}

static int decode_utf8(const char *s, int len, uint32_t *cp) {
    if (len <= 0)
        return 0;
    unsigned char c = (unsigned char)s[0];
    if (c < 0x80) {
        *cp = c;
        return 1;
    }
    int need;
    uint32_t val;
    if ((c & 0xE0) == 0xC0) { need = 2; val = c & 0x1F; }
    else if ((c & 0xF0) == 0xE0) { need = 3; val = c & 0x0F; }
    else if ((c & 0xF8) == 0xF0) { need = 4; val = c & 0x07; }
    else { *cp = 0xFFFD; return 1; }
    if (len < need) { *cp = 0xFFFD; return len; }
    for (int i = 1; i < need; i++) {
        unsigned char cc = (unsigned char)s[i];
        if ((cc & 0xC0) != 0x80) { *cp = 0xFFFD; return 1; }
        val = (val << 6) | (cc & 0x3F);
    }
    *cp = val;
    return need;
}

/* Translate one key press into the event protocol and enqueue it.
 * from_grab: the press arrived via our passive grab (already swallowed),
 * so the XRecord duplicate must be suppressed by the caller logic here:
 * record-path nav keys are skipped while grabs are active. */
static void handle_key_press(unsigned int keycode, unsigned int state,
                             int from_grab) {
    if (g_paused)
        return;
    if (!from_grab && g_synth_pending > 0) {
        if (now_ms() <= g_synth_deadline_ms) {
            g_synth_pending--;
            return; /* echo of our own synthetic typing */
        }
        g_synth_pending = 0;
    }

    XKeyEvent ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = KeyPress;
    ev.display = g_dpy;
    ev.window = g_root;
    ev.root = g_root;
    ev.state = state;
    ev.keycode = keycode;
    ev.same_screen = True;

    char lookup[32];
    KeySym ks = NoSymbol;
    int n = XLookupString(&ev, lookup, (int)sizeof(lookup) - 1, &ks, NULL);
    if (n < 0)
        n = 0;
    lookup[n] = '\0';

    if (IsModifierKey(ks) || ks == XK_ISO_Level3_Shift)
        return; /* the Shift of a closing ":" must not end the query */

    if (!from_grab && g_popup_visible && g_grabs_active && is_nav_keysym(ks))
        return; /* the grab delivery will enqueue this press */

    int mods = mods_from_state(state);
    char event[EVENT_CAP];
    const char *special = special_name(ks);
    if (special) {
        snprintf(event, sizeof(event), "key\t%s\t%d", special, mods);
        enqueue(event);
        return;
    }

    /* Printable character. Prefer the keysym's codepoint so ctrl/alt
     * combos still report the letter (XLookupString yields control
     * chars there); fall back to the lookup bytes. */
    uint32_t cp = 0;
    if ((ks & 0xff000000UL) == 0x01000000UL)
        cp = (uint32_t)(ks & 0x00ffffffUL);
    else if (ks >= 0x20 && ks <= 0xff && ks != 0x7f)
        cp = (uint32_t)ks;

    char ch[8];
    int ch_len = 0;
    if (cp >= 0x20 && cp != 0x7f) {
        ch_len = encode_utf8(cp, ch);
    } else if (n > 0 && (unsigned char)lookup[0] >= 0x20 &&
               (unsigned char)lookup[0] != 0x7f) {
        /* XLookupString bytes are Latin-1 for keysyms 0xa0..0xff. */
        if (n == 1 && (unsigned char)lookup[0] >= 0xa0)
            ch_len = encode_utf8((unsigned char)lookup[0], ch);
        else {
            memcpy(ch, lookup, (size_t)n);
            ch_len = n;
        }
    }
    if (ch_len == 0) {
        snprintf(event, sizeof(event), "key\tother\t%d", mods);
        enqueue(event);
        return;
    }
    ch[ch_len] = '\0';
    snprintf(event, sizeof(event), "key\t%s\t%d", ch, mods);
    enqueue(event);
}

/* XRecord intercept: data is a raw xEvent (32 bytes). For key events:
 * byte 0 = type, byte 1 = keycode, bytes 28..29 = modifier state. */
static void record_callback(XPointer closure, PlXRecordInterceptData *data) {
    (void)closure;
    if (data->category == SHORTCODE_XRecordFromServer && data->data &&
        data->data_len >= 32 / 4) {
        unsigned char *d = data->data;
        int type = d[0] & 0x7f;
        if (type == KeyPress) {
            unsigned int keycode = d[1];
            unsigned int state = (unsigned int)d[28] | ((unsigned int)d[29] << 8);
            handle_key_press(keycode, state, 0);
        }
    }
    XRecordFreeData(data);
}

/* ------------------------------------------------------------------ */
/* Passive grabs for nav keys while the popup is visible. On the root   */
/* window: a grab on the popup would need the popup to have the focus.  */
/* ------------------------------------------------------------------ */

static const KeySym g_nav_keysyms[] = {XK_Return, XK_KP_Enter, XK_Tab,
                                       XK_Escape, XK_Up,       XK_Down};
#define NAV_KEY_COUNT (sizeof(g_nav_keysyms) / sizeof(g_nav_keysyms[0]))

static void grab_nav_keys(void) {
    if (g_grabs_active || !g_dpy)
        return;
    static const unsigned int mod_variants[] = {
        0, ShiftMask, LockMask, Mod2Mask,
        ShiftMask | LockMask, ShiftMask | Mod2Mask,
        LockMask | Mod2Mask, ShiftMask | LockMask | Mod2Mask,
    };
    g_x_error = 0;
    for (size_t i = 0; i < NAV_KEY_COUNT; i++) {
        KeyCode kc = XKeysymToKeycode(g_dpy, g_nav_keysyms[i]);
        if (kc == 0)
            continue;
        for (size_t m = 0; m < sizeof(mod_variants) / sizeof(mod_variants[0]); m++)
            XGrabKey(g_dpy, kc, mod_variants[m], g_root, False,
                     GrabModeAsync, GrabModeAsync);
    }
    XSync(g_dpy, False);
    if (g_x_error != 0) {
        /* Another client holds one of these grabs. Fall back to
         * observe-only for all nav keys rather than swallowing some. */
        for (size_t i = 0; i < NAV_KEY_COUNT; i++) {
            KeyCode kc = XKeysymToKeycode(g_dpy, g_nav_keysyms[i]);
            if (kc != 0)
                XUngrabKey(g_dpy, kc, AnyModifier, g_root);
        }
        XSync(g_dpy, False);
        g_grabs_active = 0;
        return;
    }
    g_grabs_active = 1;
}

static void ungrab_nav_keys(void) {
    if (!g_grabs_active || !g_dpy)
        return;
    for (size_t i = 0; i < NAV_KEY_COUNT; i++) {
        KeyCode kc = XKeysymToKeycode(g_dpy, g_nav_keysyms[i]);
        if (kc != 0)
            XUngrabKey(g_dpy, kc, AnyModifier, g_root);
    }
    XFlush(g_dpy);
    g_grabs_active = 0;
}

/* ------------------------------------------------------------------ */
/* Frontmost app                                                       */
/* ------------------------------------------------------------------ */

static int read_frontmost_app(char *buf, int cap) {
    if (cap <= 0)
        return 0;
    buf[0] = '\0';
    if (!g_dpy)
        return 0;
    Atom type = None;
    int format = 0;
    unsigned long nitems = 0, after = 0;
    unsigned char *prop = NULL;
    if (XGetWindowProperty(g_dpy, g_root, g_atom_active_window, 0, 1, False,
                           XA_WINDOW, &type, &format, &nitems, &after,
                           &prop) != Success ||
        !prop || nitems < 1) {
        if (prop)
            XFree(prop);
        return 0;
    }
    Window win = *(Window *)prop;
    XFree(prop);
    if (win == None)
        return 0;
    XClassHint hint;
    hint.res_name = NULL;
    hint.res_class = NULL;
    if (XGetClassHint(g_dpy, win, &hint)) {
        const char *id = hint.res_class ? hint.res_class : hint.res_name;
        if (id)
            snprintf(buf, (size_t)cap, "%s", id);
        if (hint.res_name)
            XFree(hint.res_name);
        if (hint.res_class)
            XFree(hint.res_class);
    }
    return (int)strlen(buf);
}

static void poll_frontmost_app(void) {
    char app[256];
    read_frontmost_app(app, (int)sizeof(app));
    if (strcmp(app, g_last_app) != 0) {
        snprintf(g_last_app, sizeof(g_last_app), "%s", app);
        if (app[0] != '\0') {
            char event[EVENT_CAP];
            snprintf(event, sizeof(event), "app\t%s", app);
            enqueue(event);
        }
    }
}

/* ------------------------------------------------------------------ */
/* Popup                                                               */
/* ------------------------------------------------------------------ */

static unsigned long alloc_color(const char *name, unsigned long fallback) {
    XColor color, exact;
    Colormap cmap = DefaultColormap(g_dpy, DefaultScreen(g_dpy));
    if (XAllocNamedColor(g_dpy, cmap, name, &color, &exact))
        return color.pixel;
    return fallback;
}

static void try_load_xft(void) {
    void *handle = dlopen("libXft.so.2", RTLD_LAZY | RTLD_LOCAL);
    if (!handle)
        return;
#define LOAD_XFT(sym)                                                          \
    do {                                                                       \
        *(void **)(&pl_##sym) = dlsym(handle, #sym);                           \
        if (!pl_##sym)                                                         \
            return;                                                            \
    } while (0)
    LOAD_XFT(XftDrawCreate);
    LOAD_XFT(XftDrawDestroy);
    LOAD_XFT(XftFontOpenName);
    LOAD_XFT(XftFontClose);
    LOAD_XFT(XftDrawStringUtf8);
    LOAD_XFT(XftColorAllocName);
    LOAD_XFT(XftColorFree);
    LOAD_XFT(XftTextExtentsUtf8);
#undef LOAD_XFT
    int screen = DefaultScreen(g_dpy);
    g_xft_font = pl_XftFontOpenName(g_dpy, screen, "sans-13");
    g_xft_emoji_font =
        pl_XftFontOpenName(g_dpy, screen, "Noto Color Emoji-13");
    if (!g_xft_emoji_font)
        g_xft_emoji_font = g_xft_font;
    if (!g_xft_font)
        return;
    Visual *visual = DefaultVisual(g_dpy, screen);
    Colormap cmap = DefaultColormap(g_dpy, screen);
    if (pl_XftColorAllocName(g_dpy, visual, cmap, "#f2f2f2", &g_xft_fg) &&
        pl_XftColorAllocName(g_dpy, visual, cmap, "#c9b8e8", &g_xft_alias))
        g_xft_colors_ok = 1;
    g_xft_ok = g_xft_colors_ok;
}

static void draw_popup(void) {
    if (!g_dpy || g_popup == None || !g_popup_visible)
        return;
    XClearWindow(g_dpy, g_popup);
    int screen = DefaultScreen(g_dpy);
    PlXftDraw *draw = NULL;
    if (g_xft_ok)
        draw = pl_XftDrawCreate(g_dpy, g_popup, DefaultVisual(g_dpy, screen),
                                DefaultColormap(g_dpy, screen));
    for (int i = 0; i < g_row_count; i++) {
        int y = 4 + i * ROW_H;
        if (i == g_selected) {
            XSetForeground(g_dpy, g_gc, g_sel_bg);
            XFillRectangle(g_dpy, g_popup, g_gc, 2, y, g_popup_w - 4, ROW_H);
        }
        int baseline = y + ROW_H - 9;
        if (draw) {
            const char *emoji = g_row_emoji[i];
            const char *alias = g_row_alias[i];
            const char *desc = g_row_desc[i];
            pl_XftDrawStringUtf8(draw, &g_xft_fg, g_xft_emoji_font, 10,
                                 baseline, (const unsigned char *)emoji,
                                 (int)strlen(emoji));
            pl_XftDrawStringUtf8(draw, &g_xft_alias, g_xft_font, 44, baseline,
                                 (const unsigned char *)alias,
                                 (int)strlen(alias));
            PlXGlyphInfo ext;
            pl_XftTextExtentsUtf8(g_dpy, g_xft_font,
                                  (const unsigned char *)alias,
                                  (int)strlen(alias), &ext);
            int desc_x = 44 + ext.x_off + 12;
            if (desc_x < g_popup_w - 20)
                pl_XftDrawStringUtf8(draw, &g_xft_fg, g_xft_font, desc_x,
                                     baseline, (const unsigned char *)desc,
                                     (int)strlen(desc));
        } else {
            /* Core-font fallback: alias + description, ASCII only.
             * The emoji glyph itself does not render in core fonts. */
            char line[256];
            snprintf(line, sizeof(line), "%s  %s", g_row_alias[i],
                     g_row_desc[i]);
            for (char *p = line; *p; p++)
                if ((unsigned char)*p >= 0x80)
                    *p = '?';
            XSetForeground(g_dpy, g_gc, i == g_selected ? g_fg : g_alias_fg);
            XDrawString(g_dpy, g_popup, g_gc, 10, baseline, line,
                        (int)strlen(line));
        }
    }
    if (draw)
        pl_XftDrawDestroy(draw);
    XFlush(g_dpy);
}

static void parse_rows(const char *lines, int len) {
    free(g_rows_text);
    g_rows_text = NULL;
    g_row_count = 0;
    if (!lines || len <= 0)
        return;
    g_rows_text = malloc((size_t)len + 1);
    if (!g_rows_text)
        return;
    memcpy(g_rows_text, lines, (size_t)len);
    g_rows_text[len] = '\0';
    char *p = g_rows_text;
    while (*p && g_row_count < MAX_ROWS) {
        char *line_end = strchr(p, '\n');
        if (line_end)
            *line_end = '\0';
        char *tab1 = strchr(p, '\t');
        char *tab2 = tab1 ? strchr(tab1 + 1, '\t') : NULL;
        if (tab1)
            *tab1 = '\0';
        if (tab2)
            *tab2 = '\0';
        g_row_emoji[g_row_count] = p;
        g_row_alias[g_row_count] = tab1 ? tab1 + 1 : "";
        g_row_desc[g_row_count] = tab2 ? tab2 + 1 : "";
        g_row_count++;
        if (!line_end)
            break;
        p = line_end + 1;
    }
}

void shortcode_shell_show_popup(const char *lines, int len, int selected) {
    if (!g_dpy || g_popup == None)
        return;
    parse_rows(lines, len);
    if (g_row_count == 0) {
        shortcode_shell_hide_popup();
        return;
    }
    g_selected = selected;
    if (g_selected < 0)
        g_selected = 0;
    if (g_selected >= g_row_count)
        g_selected = g_row_count - 1;

    int max_len = 0;
    for (int i = 0; i < g_row_count; i++) {
        int l = (int)strlen(g_row_alias[i]) + (int)strlen(g_row_desc[i]);
        if (l > max_len)
            max_len = l;
    }
    g_popup_w = 90 + max_len * 7;
    if (g_popup_w < 260)
        g_popup_w = 260;
    if (g_popup_w > 540)
        g_popup_w = 540;
    g_popup_h = 8 + g_row_count * ROW_H;

    /* Caret position is not available cross-app on X11; anchor to the
     * mouse pointer and clamp to the screen. */
    Window root_ret, child_ret;
    int root_x = 0, root_y = 0, win_x = 0, win_y = 0;
    unsigned int mask = 0;
    XQueryPointer(g_dpy, g_root, &root_ret, &child_ret, &root_x, &root_y,
                  &win_x, &win_y, &mask);
    int screen = DefaultScreen(g_dpy);
    int sw = DisplayWidth(g_dpy, screen);
    int sh = DisplayHeight(g_dpy, screen);
    int x = root_x + 16;
    int y = root_y + 20;
    if (x + g_popup_w > sw)
        x = sw - g_popup_w - 4;
    if (y + g_popup_h > sh)
        y = root_y - g_popup_h - 8;
    if (x < 0)
        x = 0;
    if (y < 0)
        y = 0;

    int was_visible = g_popup_visible;
    XMoveResizeWindow(g_dpy, g_popup, x, y, (unsigned int)g_popup_w,
                      (unsigned int)g_popup_h);
    XMapRaised(g_dpy, g_popup);
    g_popup_visible = 1;
    if (!was_visible && !g_paused)
        grab_nav_keys();
    draw_popup();
}

void shortcode_shell_hide_popup(void) {
    if (!g_dpy || g_popup == None)
        return;
    ungrab_nav_keys();
    if (g_popup_visible)
        XUnmapWindow(g_dpy, g_popup);
    g_popup_visible = 0;
    XFlush(g_dpy);
}

/* ------------------------------------------------------------------ */
/* Init / event loop                                                   */
/* ------------------------------------------------------------------ */

int shortcode_shell_init(void) {
    if (g_initialized)
        return 0;
    if (getenv("SHORTCODE_TARGET_PID"))
        return -3; /* X11 cannot confine us, so refuse rather than watch all */
    const char *display = getenv("DISPLAY");
    const char *wayland = getenv("WAYLAND_DISPLAY");
    if ((!display || !*display) && wayland && *wayland)
        return -2; /* native Wayland: no global key watching */
    if (!display || !*display)
        return -2;
    if (load_xtst() != 0)
        return -2; /* no libXtst.so.6: cannot watch or synthesize keys */

    XSetErrorHandler(x_error_handler);
    g_dpy = XOpenDisplay(NULL);
    if (!g_dpy)
        return -2;
    g_rec_dpy = XOpenDisplay(NULL);
    if (!g_rec_dpy) {
        XCloseDisplay(g_dpy);
        g_dpy = NULL;
        return -2;
    }

    int ev_base = 0, err_base = 0, major = 0, minor = 0;
    if (!XRecordQueryVersion(g_rec_dpy, &major, &minor) ||
        !XTestQueryExtension(g_dpy, &ev_base, &err_base, &major, &minor)) {
        XCloseDisplay(g_rec_dpy);
        XCloseDisplay(g_dpy);
        g_dpy = g_rec_dpy = NULL;
        return -2;
    }

    int screen = DefaultScreen(g_dpy);
    g_root = RootWindow(g_dpy, screen);
    g_atom_active_window = XInternAtom(g_dpy, "_NET_ACTIVE_WINDOW", False);
    g_atom_clipboard = XInternAtom(g_dpy, "CLIPBOARD", False);
    g_atom_targets = XInternAtom(g_dpy, "TARGETS", False);
    g_atom_utf8 = XInternAtom(g_dpy, "UTF8_STRING", False);
    g_atom_text_plain =
        XInternAtom(g_dpy, "text/plain;charset=utf-8", False);

    g_bg = alloc_color("#202028", BlackPixel(g_dpy, screen));
    g_fg = alloc_color("#f2f2f2", WhitePixel(g_dpy, screen));
    g_sel_bg = alloc_color("#4a3577", g_bg);
    g_alias_fg = alloc_color("#c9b8e8", g_fg);

    XSetWindowAttributes attrs;
    memset(&attrs, 0, sizeof(attrs));
    attrs.override_redirect = True;
    attrs.background_pixel = g_bg;
    attrs.border_pixel = g_sel_bg;
    attrs.event_mask = ButtonPressMask | ExposureMask | KeyPressMask;
    g_popup = XCreateWindow(g_dpy, g_root, 0, 0, 320, 100, 1, CopyFromParent,
                            InputOutput, CopyFromParent,
                            CWOverrideRedirect | CWBackPixel | CWBorderPixel |
                                CWEventMask,
                            &attrs);
    XStoreName(g_dpy, g_popup, "Shortcode");
    g_gc = XCreateGC(g_dpy, g_popup, 0, NULL);
    g_core_font = XLoadQueryFont(g_dpy, "fixed");
    if (g_core_font)
        XSetFont(g_dpy, g_gc, g_core_font->fid);
    try_load_xft();

    /* Watch for frontmost-app changes. */
    XSelectInput(g_dpy, g_root, PropertyChangeMask);
    read_frontmost_app(g_last_app, (int)sizeof(g_last_app));

    /* XRecord: observe device key presses/releases from all clients. */
    PlXRecordRange *range = XRecordAllocRange();
    if (!range)
        return -2;
    memset(range, 0, sizeof(*range));
    range->device_events.first = KeyPress;
    range->device_events.last = KeyRelease;
    XRecordClientSpec clients = SHORTCODE_XRecordAllClients;
    g_rec_ctx = XRecordCreateContext(g_rec_dpy, 0, &clients, 1, &range, 1);
    XFree(range);
    if (!g_rec_ctx)
        return -2;
    if (!XRecordEnableContextAsync(g_rec_dpy, g_rec_ctx, record_callback,
                                   NULL))
        return -2;
    XFlush(g_rec_dpy);

    g_initialized = 1;
    return 0;
}

static void process_x_events(void) {
    while (XPending(g_dpy) > 0) {
        XEvent ev;
        XNextEvent(g_dpy, &ev);
        if (ev.type == Expose && ev.xexpose.window == g_popup) {
            draw_popup();
        } else if (ev.type == ButtonPress && ev.xbutton.window == g_popup) {
            if (ev.xbutton.button == Button1 && g_popup_visible) {
                int row = (ev.xbutton.y - 4) / ROW_H;
                if (row >= 0 && row < g_row_count) {
                    char event[64];
                    snprintf(event, sizeof(event), "click\t%d", row);
                    enqueue(event);
                }
            }
        } else if (ev.type == KeyPress && ev.xkey.window == g_root) {
            /* Delivered via our passive nav-key grab: already swallowed. */
            handle_key_press(ev.xkey.keycode, ev.xkey.state, 1);
        } else if (ev.type == PropertyNotify &&
                   ev.xproperty.atom == g_atom_active_window) {
            poll_frontmost_app();
        }
    }
}

int shortcode_shell_next_event(int timeout_ms, char *buf, int cap) {
    if (!g_dpy || cap <= 0)
        return 0;
    int64_t deadline = now_ms() + (timeout_ms > 0 ? timeout_ms : 0);
    for (;;) {
        int len = dequeue(buf, cap);
        if (len > 0)
            return len;
        /* Every other Xlib call can read events into Xlib's own queue,
         * where poll() does not see them. So look there each time, and
         * last, right before waiting. Recorded keys first: they were
         * typed before a grabbed one that is already here. */
        poll_frontmost_app();
        XRecordProcessReplies(g_rec_dpy);
        process_x_events();
        if (g_q_count > 0)
            continue;
        int64_t remaining = deadline - now_ms();
        if (remaining <= 0)
            return 0;

        struct pollfd fds[2] = {
            {.fd = ConnectionNumber(g_dpy), .events = POLLIN},
            {.fd = ConnectionNumber(g_rec_dpy), .events = POLLIN},
        };
        /* Wake at least every 200 ms to notice frontmost-app changes
         * even if the PropertyNotify was missed. */
        poll(fds, 2, remaining > 200 ? 200 : (int)remaining);
    }
}

void shortcode_shell_set_paused(int paused) {
    g_paused = paused ? 1 : 0;
    if (g_paused)
        ungrab_nav_keys();
    else if (g_popup_visible)
        grab_nav_keys();
}

int shortcode_shell_frontmost_app(char *buf, int cap) {
    if (!g_dpy) {
        if (cap > 0)
            buf[0] = '\0';
        return 0;
    }
    return read_frontmost_app(buf, cap);
}

/* ------------------------------------------------------------------ */
/* Synthetic typing (XTest)                                            */
/* ------------------------------------------------------------------ */

static void note_synthetic_presses(int count) {
    g_synth_pending += count;
    g_synth_deadline_ms = now_ms() + 3000;
}

static void fake_key(KeyCode kc, int press) {
    if (kc != 0 && XTestFakeKeyEvent)
        XTestFakeKeyEvent(g_dpy, kc, press ? True : False, 0);
}

static void fake_tap(KeyCode kc) {
    fake_key(kc, 1);
    fake_key(kc, 0);
}

/* The key that chose the emoji is still down, and with it the grab: until
 * that ends, everything we type would come back to us. */
static void release_keyboard(void) {
    ungrab_nav_keys();
    XUngrabKeyboard(g_dpy, CurrentTime);
}

static void send_backspaces(int count) {
    if (count <= 0)
        return;
    KeyCode kc = XKeysymToKeycode(g_dpy, XK_BackSpace);
    note_synthetic_presses(count);
    for (int i = 0; i < count; i++)
        fake_tap(kc);
    XFlush(g_dpy);
}

static void send_ctrl_v(void) {
    KeyCode ctrl = XKeysymToKeycode(g_dpy, XK_Control_L);
    KeyCode v = XKeysymToKeycode(g_dpy, XK_v);
    note_synthetic_presses(2);
    fake_key(ctrl, 1);
    fake_tap(v);
    fake_key(ctrl, 0);
    XFlush(g_dpy);
    /* Note: terminals usually paste with Ctrl+Shift+V, not Ctrl+V.
     * Clipboard paste is only the fallback path; the keymap-remap
     * typing path below works in terminals too. */
}

static KeySym keysym_for_codepoint(uint32_t cp) {
    if (cp == '\n')
        return XK_Return;
    if (cp == '\t')
        return XK_Tab;
    if (cp >= 0x20 && cp <= 0xff && cp != 0x7f)
        return (KeySym)cp;
    return (KeySym)(0x01000000UL | cp);
}

/* Type UTF-8 text with synthetic key events. Codepoints already on the
 * keymap are typed directly (with Shift for level-1 keysyms); the rest
 * are temporarily remapped onto spare NoSymbol keycodes. Returns 0 on
 * success, -1 if there are not enough spare keycodes (caller falls back
 * to clipboard paste). */
static int type_text(const char *utf8, int len) {
    int min_kc = 0, max_kc = 0;
    XDisplayKeycodes(g_dpy, &min_kc, &max_kc);
    int count = max_kc - min_kc + 1;
    int per = 0;
    KeySym *map = XGetKeyboardMapping(g_dpy, (KeyCode)min_kc, count, &per);
    if (!map || per <= 0) {
        if (map)
            XFree(map);
        return -1;
    }

    /* Decode codepoints and collect the distinct unmapped keysyms. */
    uint32_t *cps = malloc(sizeof(uint32_t) * (size_t)(len + 1));
    KeySym *unmapped = malloc(sizeof(KeySym) * (size_t)(len + 1));
    if (!cps || !unmapped) {
        free(cps);
        free(unmapped);
        XFree(map);
        return -1;
    }
    int n_cps = 0, n_unmapped = 0;
    for (int i = 0; i < len;) {
        uint32_t cp = 0;
        int step = decode_utf8(utf8 + i, len - i, &cp);
        if (step <= 0)
            break;
        i += step;
        cps[n_cps++] = cp;
        KeySym ks = keysym_for_codepoint(cp);
        int found = 0;
        for (int k = 0; k < count && !found; k++)
            for (int level = 0; level < per && level < 2; level++)
                if (map[k * per + level] == ks)
                    found = 1;
        if (!found) {
            int seen = 0;
            for (int u = 0; u < n_unmapped; u++)
                if (unmapped[u] == ks)
                    seen = 1;
            if (!seen)
                unmapped[n_unmapped++] = ks;
        }
    }

    /* Find spare keycodes (NoSymbol at every level). */
    KeyCode *spares = malloc(sizeof(KeyCode) * (size_t)(n_unmapped + 1));
    int n_spares = 0;
    for (int k = 0; k < count && n_spares < n_unmapped; k++) {
        int spare = 1;
        for (int level = 0; level < per; level++)
            if (map[k * per + level] != NoSymbol)
                spare = 0;
        if (spare)
            spares[n_spares++] = (KeyCode)(min_kc + k);
    }
    if (n_spares < n_unmapped) {
        free(cps);
        free(unmapped);
        free(spares);
        XFree(map);
        return -1;
    }

    /* Remap spares to the unmapped keysyms (level 0 and 1 so Shift
     * state cannot change the result). */
    if (n_unmapped > 0) {
        for (int u = 0; u < n_unmapped; u++) {
            KeySym syms[2] = {unmapped[u], unmapped[u]};
            XChangeKeyboardMapping(g_dpy, spares[u], 2, syms, 1);
        }
        XSync(g_dpy, False);
        /* Give clients a moment to process MappingNotify before the
         * synthetic presses arrive; without this, some apps translate
         * the keycode with their stale mapping cache. */
        sleep_ms(15);
    }

    KeyCode shift_kc = XKeysymToKeycode(g_dpy, XK_Shift_L);
    int presses = 0;
    for (int i = 0; i < n_cps; i++) {
        KeySym ks = keysym_for_codepoint(cps[i]);
        KeyCode kc = 0;
        int need_shift = 0;
        for (int k = 0; k < count && kc == 0; k++) {
            if (map[k * per] == ks)
                kc = (KeyCode)(min_kc + k);
            else if (per > 1 && map[k * per + 1] == ks) {
                kc = (KeyCode)(min_kc + k);
                need_shift = 1;
            }
        }
        if (kc == 0) {
            for (int u = 0; u < n_unmapped; u++)
                if (unmapped[u] == ks)
                    kc = spares[u];
        }
        if (kc == 0)
            continue;
        if (need_shift) {
            fake_key(shift_kc, 1);
            presses++;
        }
        fake_tap(kc);
        presses++;
        if (need_shift)
            fake_key(shift_kc, 0);
    }
    note_synthetic_presses(presses);
    XFlush(g_dpy);

    if (n_unmapped > 0) {
        sleep_ms(15);
        for (int u = 0; u < n_unmapped; u++) {
            KeySym syms[2] = {NoSymbol, NoSymbol};
            XChangeKeyboardMapping(g_dpy, spares[u], 2, syms, 1);
        }
        XSync(g_dpy, False);
    }
    free(cps);
    free(unmapped);
    free(spares);
    XFree(map);
    return 0;
}

/* ------------------------------------------------------------------ */
/* Clipboard selection ownership helper                                */
/*                                                                     */
/* X11 selections are served by their owner, so copy/paste spawns a    */
/* detached helper (double-fork) that owns CLIPBOARD and answers       */
/* SelectionRequest events until another owner takes over or it times  */
/* out. It reports readiness ('R') and each data serve ('S') to the    */
/* parent over a pipe so insert can sequence Ctrl+V and clipboard      */
/* restoration. INCR (incremental) transfers are not implemented;      */
/* very large images may fail to paste into some apps.                 */
/* ------------------------------------------------------------------ */

struct clip_payload {
    const unsigned char *data;
    size_t len;
    const char *mime; /* e.g. "image/png"; NULL for plain text */
    int is_text;
    int exit_after_serve; /* a paste, vs. a restored clipboard that must live on */
};

static unsigned char *read_whole_file(const char *path, size_t *out_len) {
    FILE *f = fopen(path, "rb");
    if (!f)
        return NULL;
    size_t cap = 65536, len = 0;
    unsigned char *buf = malloc(cap);
    if (!buf) {
        fclose(f);
        return NULL;
    }
    for (;;) {
        if (len == cap) {
            cap *= 2;
            unsigned char *grown = realloc(buf, cap);
            if (!grown) {
                free(buf);
                fclose(f);
                return NULL;
            }
            buf = grown;
        }
        size_t got = fread(buf + len, 1, cap - len, f);
        len += got;
        if (got == 0)
            break;
    }
    fclose(f);
    *out_len = len;
    return buf;
}

/* Runs in the detached helper process. Never returns. */
static void clip_helper_main(const struct clip_payload *payload,
                             int report_fd) {
    Display *dpy = XOpenDisplay(NULL);
    if (!dpy)
        _exit(1);
    int screen = DefaultScreen(dpy);
    Window win = XCreateSimpleWindow(dpy, RootWindow(dpy, screen), 0, 0, 1, 1,
                                     0, 0, 0);
    Atom clipboard = XInternAtom(dpy, "CLIPBOARD", False);
    Atom targets_atom = XInternAtom(dpy, "TARGETS", False);
    Atom utf8_atom = XInternAtom(dpy, "UTF8_STRING", False);
    Atom text_plain_atom = XInternAtom(dpy, "text/plain;charset=utf-8", False);
    Atom mime_atom = payload->mime ? XInternAtom(dpy, payload->mime, False)
                                   : None;

    XSetSelectionOwner(dpy, clipboard, win, CurrentTime);
    XFlush(dpy);
    if (XGetSelectionOwner(dpy, clipboard) != win)
        _exit(1);
    if (report_fd >= 0) {
        char r = 'R';
        ssize_t ignored = write(report_fd, &r, 1);
        (void)ignored;
    }

    int64_t deadline = now_ms() + (payload->exit_after_serve ? 10000 : 300000);
    int64_t exit_at = 0;
    for (;;) {
        int64_t now = now_ms();
        if (now >= deadline || (exit_at && now >= exit_at))
            break;
        int64_t wake = deadline;
        if (exit_at && exit_at < wake)
            wake = exit_at;
        struct pollfd pfd;
        pfd.fd = ConnectionNumber(dpy);
        pfd.events = POLLIN;
        pfd.revents = 0;
        int timeout = (int)(wake - now);
        if (poll(&pfd, 1, timeout) <= 0)
            continue;
        while (XPending(dpy) > 0) {
            XEvent ev;
            XNextEvent(dpy, &ev);
            if (ev.type == SelectionClear) {
                _exit(0); /* someone else owns the clipboard now */
            } else if (ev.type == SelectionRequest) {
                XSelectionRequestEvent *req = &ev.xselectionrequest;
                XSelectionEvent notify;
                memset(&notify, 0, sizeof(notify));
                notify.type = SelectionNotify;
                notify.display = dpy;
                notify.requestor = req->requestor;
                notify.selection = req->selection;
                notify.target = req->target;
                notify.time = req->time;
                notify.property = None;
                Atom prop = req->property != None ? req->property
                                                  : req->target;
                if (req->target == targets_atom) {
                    Atom offered[4];
                    int n = 0;
                    offered[n++] = targets_atom;
                    if (payload->is_text) {
                        offered[n++] = utf8_atom;
                        offered[n++] = text_plain_atom;
                        offered[n++] = XA_STRING;
                    } else if (mime_atom != None) {
                        offered[n++] = mime_atom;
                    }
                    XChangeProperty(dpy, req->requestor, prop, XA_ATOM, 32,
                                    PropModeReplace,
                                    (const unsigned char *)offered, n);
                    notify.property = prop;
                } else if (payload->is_text &&
                           (req->target == utf8_atom ||
                            req->target == text_plain_atom ||
                            req->target == XA_STRING)) {
                    XChangeProperty(dpy, req->requestor, prop, req->target, 8,
                                    PropModeReplace, payload->data,
                                    (int)payload->len);
                    notify.property = prop;
                } else if (!payload->is_text && mime_atom != None &&
                           req->target == mime_atom) {
                    XChangeProperty(dpy, req->requestor, prop, mime_atom, 8,
                                    PropModeReplace, payload->data,
                                    (int)payload->len);
                    notify.property = prop;
                }
                XSendEvent(dpy, req->requestor, False, 0, (XEvent *)&notify);
                XFlush(dpy);
                if (notify.property != None && req->target != targets_atom) {
                    if (report_fd >= 0) {
                        char s = 'S';
                        ssize_t ignored = write(report_fd, &s, 1);
                        (void)ignored;
                    }
                    if (payload->exit_after_serve)
                        exit_at = now_ms() + 400;
                }
            }
        }
    }
    _exit(0);
}

/* Spawn the clipboard helper. If wait_ready, block until it owns the
 * selection (or timeout). Returns the report pipe read fd (caller reads
 * 'S' notifications, then closes), or -1 on failure. */
static int spawn_clip_helper(const struct clip_payload *payload) {
    int pipefd[2];
    if (pipe(pipefd) != 0)
        return -1;
    pid_t pid = fork();
    if (pid < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        return -1;
    }
    if (pid == 0) {
        /* Intermediate child: fork again so the helper is reparented
         * and never becomes our zombie. */
        pid_t grandchild = fork();
        if (grandchild != 0)
            _exit(grandchild < 0 ? 1 : 0);
        close(pipefd[0]);
        setsid();
        clip_helper_main(payload, pipefd[1]);
        _exit(1);
    }
    close(pipefd[1]);
    int status = 0;
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {
    }
    /* Wait for 'R' (ownership established). */
    struct pollfd pfd;
    pfd.fd = pipefd[0];
    pfd.events = POLLIN;
    pfd.revents = 0;
    char byte = 0;
    if (poll(&pfd, 1, 2000) <= 0 || read(pipefd[0], &byte, 1) != 1 ||
        byte != 'R') {
        close(pipefd[0]);
        return -1;
    }
    return pipefd[0];
}

/* Wait up to timeout_ms for the helper to report a data serve. */
static void wait_clip_served(int report_fd, int timeout_ms) {
    if (report_fd < 0)
        return;
    struct pollfd pfd;
    pfd.fd = report_fd;
    pfd.events = POLLIN;
    pfd.revents = 0;
    if (poll(&pfd, 1, timeout_ms) > 0) {
        char buf[16];
        ssize_t ignored = read(report_fd, buf, sizeof(buf));
        (void)ignored;
    }
}

/* Fetch current clipboard text (for restoration after a paste that
 * clobbers it). Returns malloc'ed NUL-terminated text or NULL. */
static char *fetch_clipboard_text(void) {
    if (!g_dpy || g_popup == None)
        return NULL;
    if (XGetSelectionOwner(g_dpy, g_atom_clipboard) == None)
        return NULL;
    Atom prop = XInternAtom(g_dpy, "SHORTCODE_CLIP_SAVE", False);
    XConvertSelection(g_dpy, g_atom_clipboard, g_atom_utf8, prop, g_popup,
                      CurrentTime);
    XFlush(g_dpy);
    int64_t deadline = now_ms() + 300;
    while (now_ms() < deadline) {
        struct pollfd pfd;
        pfd.fd = ConnectionNumber(g_dpy);
        pfd.events = POLLIN;
        pfd.revents = 0;
        if (poll(&pfd, 1, 50) <= 0)
            continue;
        while (XPending(g_dpy) > 0) {
            XEvent ev;
            XNextEvent(g_dpy, &ev);
            if (ev.type == SelectionNotify &&
                ev.xselection.property == prop) {
                Atom type = None;
                int format = 0;
                unsigned long nitems = 0, after = 0;
                unsigned char *data = NULL;
                if (XGetWindowProperty(g_dpy, g_popup, prop, 0, 1 << 20,
                                       True, AnyPropertyType, &type, &format,
                                       &nitems, &after, &data) == Success &&
                    data) {
                    char *copy = malloc(nitems + 1);
                    if (copy) {
                        memcpy(copy, data, nitems);
                        copy[nitems] = '\0';
                    }
                    XFree(data);
                    return copy;
                }
                return NULL;
            }
            if (ev.type == SelectionNotify)
                return NULL; /* conversion refused */
            /* Other events (expose/click/grab) are dropped here; this
             * only runs mid-insert while the popup is already hidden. */
        }
    }
    return NULL;
}

static void restore_clipboard_text(char *saved) {
    if (!saved)
        return;
    struct clip_payload payload;
    payload.data = (const unsigned char *)saved;
    payload.len = strlen(saved);
    payload.mime = NULL;
    payload.is_text = 1;
    payload.exit_after_serve = 0;
    int fd = spawn_clip_helper(&payload);
    if (fd >= 0)
        close(fd);
    /* The helper forked a copy of the payload data, so freeing the
     * parent's buffer after spawn is safe. */
    free(saved);
}

void shortcode_shell_insert(const char *utf8, int len, int delete_chars) {
    if (!g_dpy || !utf8 || len < 0)
        return;
    release_keyboard();
    send_backspaces(delete_chars);
    if (len == 0)
        return;
    if (type_text(utf8, len) == 0)
        return;
    /* Fallback: clipboard paste, restoring the previous clipboard text
     * afterwards. Ctrl+V does not paste in most terminals. */
    char *saved = fetch_clipboard_text();
    struct clip_payload payload;
    payload.data = (const unsigned char *)utf8;
    payload.len = (size_t)len;
    payload.mime = NULL;
    payload.is_text = 1;
    payload.exit_after_serve = 1;
    int fd = spawn_clip_helper(&payload);
    if (fd < 0) {
        free(saved);
        return;
    }
    send_ctrl_v();
    wait_clip_served(fd, 800);
    close(fd);
    restore_clipboard_text(saved);
}

int shortcode_shell_insert_file(const char *path, int len, int delete_chars) {
    if (!g_dpy || !path || len <= 0)
        return -1;
    char *path_copy = malloc((size_t)len + 1);
    if (!path_copy)
        return -1;
    memcpy(path_copy, path, (size_t)len);
    path_copy[len] = '\0';

    const char *dot = strrchr(path_copy, '.');
    const char *mime = NULL;
    if (dot) {
        if (strcasecmp(dot, ".png") == 0)
            mime = "image/png";
        else if (strcasecmp(dot, ".gif") == 0)
            mime = "image/gif";
        else if (strcasecmp(dot, ".jpg") == 0 ||
                 strcasecmp(dot, ".jpeg") == 0)
            mime = "image/jpeg";
        else if (strcasecmp(dot, ".webp") == 0)
            mime = "image/webp";
    }
    if (!mime) {
        free(path_copy);
        return -1;
    }
    size_t data_len = 0;
    unsigned char *data = read_whole_file(path_copy, &data_len);
    free(path_copy);
    if (!data || data_len == 0) {
        free(data);
        return -1;
    }

    char *saved = fetch_clipboard_text();
    release_keyboard();
    send_backspaces(delete_chars);
    struct clip_payload payload;
    payload.data = data;
    payload.len = data_len;
    payload.mime = mime;
    payload.is_text = 0;
    payload.exit_after_serve = 1;
    int fd = spawn_clip_helper(&payload);
    free(data); /* helper forked its own copy */
    if (fd < 0) {
        free(saved);
        return -1;
    }
    send_ctrl_v();
    wait_clip_served(fd, 1000);
    close(fd);
    restore_clipboard_text(saved);
    return 0;
}

/* ------------------------------------------------------------------ */
/* Config dir / spawning                                               */
/* ------------------------------------------------------------------ */

static int mkdir_p(const char *path) {
    char tmp[PATH_MAX];
    snprintf(tmp, sizeof(tmp), "%s", path);
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            mkdir(tmp, 0755);
            *p = '/';
        }
    }
    if (mkdir(tmp, 0755) != 0 && errno != EEXIST)
        return -1;
    return 0;
}

int shortcode_shell_config_dir(char *buf, int cap) {
    if (cap <= 0)
        return 0;
    buf[0] = '\0';
    const char *override = getenv("SHORTCODE_CONFIG_DIR");
    const char *xdg = getenv("XDG_CONFIG_HOME");
    const char *home = getenv("HOME");
    char path[PATH_MAX];
    if (override && *override)
        snprintf(path, sizeof(path), "%s", override);
    else if (xdg && *xdg)
        snprintf(path, sizeof(path), "%s/shortcode", xdg);
    else if (home && *home)
        snprintf(path, sizeof(path), "%s/.config/shortcode", home);
    else
        return 0;
    mkdir_p(path);
    snprintf(buf, (size_t)cap, "%s", path);
    return (int)strlen(buf);
}

/* Detached spawn with exec-failure detection via a CLOEXEC pipe. */
static int spawn_detached(char *const argv[]) {
    int pipefd[2];
    if (pipe(pipefd) != 0)
        return -1;
    int flags = fcntl(pipefd[1], F_GETFD);
    if (flags >= 0)
        fcntl(pipefd[1], F_SETFD, flags | FD_CLOEXEC);
    pid_t pid = fork();
    if (pid < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        return -1;
    }
    if (pid == 0) {
        pid_t grandchild = fork();
        if (grandchild != 0)
            _exit(grandchild < 0 ? 1 : 0);
        close(pipefd[0]);
        setsid();
        execvp(argv[0], argv);
        int err = errno;
        ssize_t ignored = write(pipefd[1], &err, sizeof(err));
        (void)ignored;
        _exit(127);
    }
    close(pipefd[1]);
    int status = 0;
    while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {
    }
    /* EOF with no data means exec succeeded (CLOEXEC closed the pipe). */
    int err = 0;
    ssize_t got = read(pipefd[0], &err, sizeof(err));
    close(pipefd[0]);
    return got == 0 ? 0 : -1;
}

int shortcode_shell_open_browse(void) {
    char path[PATH_MAX];
    const char *override = getenv("SHORTCODE_BROWSE");
    if (override && *override) {
        snprintf(path, sizeof(path), "%s", override);
    } else {
        ssize_t n = readlink("/proc/self/exe", path, sizeof(path) - 1);
        if (n <= 0)
            return -1;
        path[n] = '\0';
        char *slash = strrchr(path, '/');
        if (!slash)
            return -1;
        snprintf(slash + 1, sizeof(path) - (size_t)(slash + 1 - path),
                 "shortcode-browse");
    }
    char *argv[] = {path, NULL};
    return spawn_detached(argv);
}
