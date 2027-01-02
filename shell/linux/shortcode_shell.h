/* What linux.c implements for shell.blood next to it. Each function is the
 * operation of the same name in ../shell.blood, which says what it must do
 * and which events there are. One that fills `buf` ends it with a NUL and
 * returns the length.
 */
#ifndef SHORTCODE_SHELL_H
#define SHORTCODE_SHELL_H

/* -3 when SHORTCODE_TARGET_PID is set: only macOS can be confined to one
 * process. */
int shortcode_shell_init(void);
int shortcode_shell_next_event(int timeout_ms, char *buf, int cap);

/* At the mouse pointer. Rows without a picture. */
void shortcode_shell_show_popup(const char *lines, int len, int selected);
void shortcode_shell_hide_popup(void);

void shortcode_shell_insert(const char *utf8, int len, int delete_chars);
int shortcode_shell_insert_file(const char *path, int len, int delete_chars);
void shortcode_shell_set_paused(int paused);
int shortcode_shell_frontmost_app(char *buf, int cap);
int shortcode_shell_config_dir(char *buf, int cap);
int shortcode_shell_open_browse(void);

#endif
