#ifndef MYCPU_COMPAT_STDLIB_H__
#define MYCPU_COMPAT_STDLIB_H__

#include <stddef.h>

#ifndef NULL
#define NULL ((void *)0)
#endif

int atoi(const char *text);
long strtol(const char *text, char **endptr, int base);

#endif /* MYCPU_COMPAT_STDLIB_H__ */
