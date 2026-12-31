/* What linux.c implements for shell.blood next to it. Each function is the
 * operation of the same name in ../shell.blood, which says what it must do
 * and which events there are.
 */
#ifndef SHORTCODE_SHELL_H
#define SHORTCODE_SHELL_H

/* 0 on success, -2 without a usable X display (Wayland), -3 when
 * SHORTCODE_TARGET_PID is set: only macOS can be confined to one process. */
int shortcode_shell_init(void);

/* Block up to timeout_ms for one event. Writes a NUL-terminated event
 * string into buf. Returns its length, or 0 on timeout. */
int shortcode_shell_next_event(int timeout_ms, char *buf, int cap);

/* Show/update the popup near the text caret (fallback: mouse pointer).
 * lines: rows of "emoji\t:alias:\tdescription" joined by '\n'.
 * selected: index of the highlighted row. */
void shortcode_shell_show_popup(const char *lines, int len, int selected);
void shortcode_shell_hide_popup(void);

/* Delete delete_chars characters before the caret (synthetic backspaces),
 * then insert utf8 text (synthetic unicode typing; clipboard paste is an
 * acceptable fallback if the clipboard is restored afterwards). */
void shortcode_shell_insert(const char *utf8, int len, int delete_chars);

/* Delete delete_chars, then paste the image/gif file at path. 0 on success. */
int shortcode_shell_insert_file(const char *path, int len, int delete_chars);

/* While paused the shell reports no key events. */
void shortcode_shell_set_paused(int paused);

/* Frontmost app id into buf (NUL-terminated). Returns length. */
int shortcode_shell_frontmost_app(char *buf, int cap);

/* Per-user config directory into buf (created if needed). Returns length.
 * $SHORTCODE_CONFIG_DIR when set, else $XDG_CONFIG_HOME/shortcode or
 * ~/.config/shortcode. */
int shortcode_shell_config_dir(char *buf, int cap);

/* Open the window: $SHORTCODE_BROWSE, or shortcode-browse next to this
 * executable. 0 on success. */
int shortcode_shell_open_browse(void);

#endif
