#ifndef MYCPU_COMPAT_CTYPE_H__
#define MYCPU_COMPAT_CTYPE_H__

static inline int isdigit(int ch)
{
    return ch >= '0' && ch <= '9';
}

static inline int isspace(int ch)
{
    return ch == ' ' || ch == '\f' || ch == '\n' ||
           ch == '\r' || ch == '\t' || ch == '\v';
}

static inline int isalpha(int ch)
{
    return (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z');
}

static inline int isalnum(int ch)
{
    return isalpha(ch) || isdigit(ch);
}

static inline int isprint(int ch)
{
    return ch >= 0x20 && ch <= 0x7e;
}

static inline int tolower(int ch)
{
    return (ch >= 'A' && ch <= 'Z') ? ch + ('a' - 'A') : ch;
}

static inline int toupper(int ch)
{
    return (ch >= 'a' && ch <= 'z') ? ch - ('a' - 'A') : ch;
}

#endif /* MYCPU_COMPAT_CTYPE_H__ */
