#pragma once
#include <ncurses.h>
#include <wchar.h>
int xc_open(void);
void xc_close(void);
int xc_width(void);
int xc_height(void);
void xc_clear(void);
void xc_line(int y, const char *text, int style);
int xc_key(int ms);
