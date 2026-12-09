#include <stddef.h>

void *memcpy(void *dst, const void *src, size_t n)
{
    unsigned char *out = (unsigned char *)dst;
    const unsigned char *in = (const unsigned char *)src;

    while (n--)
    {
        *out++ = *in++;
    }
    return dst;
}

void *memmove(void *dst, const void *src, size_t n)
{
    unsigned char *out = (unsigned char *)dst;
    const unsigned char *in = (const unsigned char *)src;

    if (out > in && out < in + n)
    {
        out += n;
        in += n;
        while (n--)
        {
            *--out = *--in;
        }
    }
    else
    {
        while (n--)
        {
            *out++ = *in++;
        }
    }
    return dst;
}

void *memset(void *dst, int value, size_t n)
{
    unsigned char *out = (unsigned char *)dst;

    while (n--)
    {
        *out++ = (unsigned char)value;
    }
    return dst;
}

int memcmp(const void *lhs, const void *rhs, size_t n)
{
    const unsigned char *left = (const unsigned char *)lhs;
    const unsigned char *right = (const unsigned char *)rhs;

    while (n--)
    {
        if (*left != *right)
        {
            return (int)*left - (int)*right;
        }
        left++;
        right++;
    }
    return 0;
}

size_t strlen(const char *text)
{
    const char *end = text;

    while (*end)
    {
        end++;
    }
    return (size_t)(end - text);
}

char *strcpy(char *dst, const char *src)
{
    char *result = dst;

    while ((*dst++ = *src++) != '\0')
    {
    }
    return result;
}

char *strncpy(char *dst, const char *src, size_t n)
{
    char *result = dst;

    while (n && *src)
    {
        *dst++ = *src++;
        n--;
    }
    while (n--)
    {
        *dst++ = '\0';
    }
    return result;
}

char *strcat(char *dst, const char *src)
{
    strcpy(dst + strlen(dst), src);
    return dst;
}

int strcmp(const char *lhs, const char *rhs)
{
    while (*lhs && *lhs == *rhs)
    {
        lhs++;
        rhs++;
    }
    return (int)(unsigned char)*lhs - (int)(unsigned char)*rhs;
}

int strncmp(const char *lhs, const char *rhs, size_t n)
{
    if (n == 0)
    {
        return 0;
    }
    while (--n && *lhs && *lhs == *rhs)
    {
        lhs++;
        rhs++;
    }
    return (int)(unsigned char)*lhs - (int)(unsigned char)*rhs;
}

char *strstr(const char *haystack, const char *needle)
{
    const char *left;
    const char *right;

    if (!*needle)
    {
        return (char *)haystack;
    }
    while (*haystack)
    {
        left = haystack;
        right = needle;
        while (*left && *right && *left == *right)
        {
            left++;
            right++;
        }
        if (!*right)
        {
            return (char *)haystack;
        }
        haystack++;
    }
    return (char *)0;
}
