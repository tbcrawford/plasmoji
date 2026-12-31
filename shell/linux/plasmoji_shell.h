/* What linux.c implements for shell.blood next to it. Each function is the
 * operation of the same name in ../shell.blood, which says what it must do
 * and which events there are.
 */
#ifndef PLASMOJI_SHELL_H
#define PLASMOJI_SHELL_H

/* 0 on success, -2 without a usable X display (Wayland), -3 when
 * PLASMOJI_TARGET_PID is set: only macOS can be confined to one process. */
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

/* While paused the shell reports no key events. */
void plasmoji_shell_set_paused(int paused);

/* Frontmost app id into buf (NUL-terminated). Returns length. */
int plasmoji_shell_frontmost_app(char *buf, int cap);

/* Per-user config directory into buf (created if needed). Returns length.
 * $PLASMOJI_CONFIG_DIR when set, else $XDG_CONFIG_HOME/plasmoji or
 * ~/.config/plasmoji. */
int plasmoji_shell_config_dir(char *buf, int cap);

/* Open the window: $PLASMOJI_BROWSE, or plasmoji-browse next to this
 * executable. 0 on success. */
int plasmoji_shell_open_browse(void);

#endif
