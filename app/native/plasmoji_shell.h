/* Plasmoji native shell ABI.
 *
 * All product logic lives in Blood (plasmoji_core + app/main.blood).
 * The per-OS shell is dumb OS glue: watch global keystrokes, draw the
 * popup, insert text, own the menu-bar/tray presence. It reports what
 * happened as text events and does what Blood tells it.
 *
 * Event protocol (one event per next_event call, tab-separated):
 *   key\t<name>\t<mods>     name: a single UTF-8 character for printable
 *                            keys, or backspace|enter|tab|escape|up|down|other
 *                            mods: bitmask 1=shift 2=ctrl 4=alt/option 8=cmd/super
 *   menu\tbrowse|settings|pause|resume|quit
 *   click\t<index>          popup row clicked with the mouse
 *   app\t<app-id>           frontmost app changed (bundle id / WM_CLASS)
 *   quit                    shell wants the daemon to exit
 *
 * The shell must swallow enter/tab/escape/up/down ONLY while the popup
 * is visible (after show_popup, before hide_popup); every other key,
 * including the typed :query itself, passes through to the user's app.
 */
#ifndef PLASMOJI_SHELL_H
#define PLASMOJI_SHELL_H

/* Start watching. Returns 0 on success, -1 when the OS permission is
 * missing (macOS Accessibility; shell should prompt), -2 when there is
 * no usable display/session (Linux Wayland without X11), -3 when
 * PLASMOJI_TARGET_PID is set but cannot be honored.
 *
 * With PLASMOJI_TARGET_PID set (macOS, for tests) the shell watches and
 * types into that one process only, shows no menu bar item, keeps the
 * popup off screen, never touches the clipboard, reports the frontmost
 * app as "plasmoji.target", and quits when the process does. */
int plasmoji_shell_init(void);

/* Block up to timeout_ms for one event. Writes a NUL-terminated event
 * string into buf. Returns its length, or 0 on timeout. */
int plasmoji_shell_next_event(int timeout_ms, char *buf, int cap);

/* Show/update the popup near the text caret (fallback: mouse pointer).
 * lines: rows of "emoji\t:alias:\tdescription" joined by '\n'.
 * selected: index of the highlighted row. */
void plasmoji_shell_show_popup(const char *lines, int len, int selected);
void plasmoji_shell_hide_popup(void);

/* Delete delete_chars characters before the caret (synthetic backspaces),
 * then insert utf8 text (synthetic unicode typing; clipboard paste is an
 * acceptable fallback if the clipboard is restored afterwards). */
void plasmoji_shell_insert(const char *utf8, int len, int delete_chars);

/* Delete delete_chars, then paste the image/gif file at path. 0 on success. */
int plasmoji_shell_insert_file(const char *path, int len, int delete_chars);

/* Reflect paused state in the menu bar / tray. While paused the shell
 * reports no key events (menu events still flow). */
void plasmoji_shell_set_paused(int paused);

/* Frontmost app id into buf (NUL-terminated). Returns length. */
int plasmoji_shell_frontmost_app(char *buf, int cap);

/* Per-user config directory into buf (created if needed). Returns length.
 * $PLASMOJI_CONFIG_DIR when set, for development builds and tests; else
 * macOS: ~/Library/Application Support/Plasmoji
 * Linux: $XDG_CONFIG_HOME/plasmoji or ~/.config/plasmoji */
int plasmoji_shell_config_dir(char *buf, int cap);

/* Spawn the sibling browse binary (plasmoji-browse next to this executable,
 * or $PLASMOJI_BROWSE). 0 on success. */
int plasmoji_shell_open_browse(void);

#endif
