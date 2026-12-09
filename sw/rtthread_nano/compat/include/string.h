#ifndef MYCPU_COMPAT_STRING_H__
#define MYCPU_COMPAT_STRING_H__

#include <stddef.h>

void *memcpy(void *dst, const void *src, size_t n);
void *memmove(void *dst, const void *src, size_t n);
void *memset(void *dst, int value, size_t n);
int memcmp(const void *lhs, const void *rhs, size_t n);
size_t strlen(const char *text);
char *strcpy(char *dst, const char *src);
char *strncpy(char *dst, const char *src, size_t n);
char *strcat(char *dst, const char *src);
int strcmp(const char *lhs, const char *rhs);
int strncmp(const char *lhs, const char *rhs, size_t n);
char *strstr(const char *haystack, const char *needle);

#endif /* MYCPU_COMPAT_STRING_H__ */
