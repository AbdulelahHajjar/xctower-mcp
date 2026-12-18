#include "terminal.h"
#include <stdlib.h>
#include <errno.h>
#include <locale.h>
#include <signal.h>
#include <unistd.h>

// Signal handlers only set flags. Restore the terminal from normal control flow.
static volatile sig_atomic_t xc_pending = 0;
static void xc_signal(int signalNumber) { xc_pending = signalNumber; }
static int xc_signals[] = { SIGINT, SIGTERM, SIGHUP, SIGTSTP, SIGPIPE };
static struct sigaction xc_previous[5] = {0};
static int xc_colors;
static SCREEN *xc_screen = NULL;
int xc_open(void) {
    setlocale(LC_CTYPE, "");
    xc_screen = newterm(NULL, stdout, stdin);
    if (!xc_screen) return 0;
    if (cbreak() == ERR || noecho() == ERR || keypad(stdscr, TRUE) == ERR) {
        endwin();
        delscreen(xc_screen);
        return 0;
    }
    curs_set(0);
    xc_colors = !getenv("NO_COLOR") && has_colors() && start_color() != ERR;
    if (xc_colors) {
        use_default_colors();
        init_pair(1, COLOR_CYAN, -1);
        init_pair(2, COLOR_GREEN, -1);
        init_pair(3, COLOR_YELLOW, -1);
    }
    struct sigaction action = {0};
    action.sa_handler = xc_signal;
    sigemptyset(&action.sa_mask);
    xc_pending = 0;
    for (int i = 0; i < 5; i++) sigaction(xc_signals[i], &action, &xc_previous[i]);
    return 1;
}
void xc_close(void) {
    curs_set(1);
    endwin();
    delscreen(xc_screen);
    for (int i = 0; i < 5; i++) sigaction(xc_signals[i], &xc_previous[i], NULL);
}
int xc_width(void) { return getmaxx(stdscr); }
int xc_height(void) { return getmaxy(stdscr); }
void xc_clear(void) { erase(); }
void xc_line(int y, const char *text, int style) {
    attrset(style ? A_BOLD | (xc_colors ? COLOR_PAIR(style) : 0) : A_NORMAL);
    mvaddstr(y, 1, text);
}
int xc_key(int ms) {
    refresh();
    timeout(ms);
    int key = xc_pending ? ERR : getch();
    if (xc_pending == SIGTSTP) {
        xc_pending = 0;
        endwin();
        kill(getpid(), SIGSTOP);
        refresh();
        return KEY_RESIZE;
    }
    if (xc_pending || (key == ERR && ms < 0 && errno != EINTR)) return 3;
    return key;
}
