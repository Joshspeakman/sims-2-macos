/* Imports by number: WS2_32 numbers inet_addr, inet_ntoa and ioctlsocket differently from WSOCK32 (the rest agree), and
 * both reach the same implementations, which carry WSOCK32's numbers. The link fixture is the thread lifecycle test's. */
#define main thread_lifecycle_main
#include "thread_lifecycle_test.c"
#undef main
#include <string.h>
uint32_t w32_thunk_for(const char *, const char *); const char *w32_thunk_name(uint32_t);
struct impdef { const char *name; void (*fn)(Ctx *); };
const struct impdef w32_impls[] = {{"none!none", 0}}; const unsigned w32_nimpls = 1;   /* (the generated import table: only names are looked at) */
static int is(const char *dll, const char *number, const char *want)
{
    const char *got = w32_thunk_name((w32_thunk_for(dll, number) - w32_thunk_for("first.dll", "first")) / 16);
    if (strcmp(got, want)) fprintf(stderr, "%s %s -> %s, expected %s\n", dll, number, got, want);
    return !strcmp(got, want);
}
int main(void)
{
    w32_thunk_for("first.dll", "first");                          /* (thunk 0: the others' distance from it is their index) */
    static const struct { int ws2, wsock; } same[] = {{1, 1}, {2, 2}, {3, 3}, {4, 4}, {9, 9}, {13, 13}, {16, 16}, {19, 19}, {23, 23}, {52, 52}, {57, 57}, {111, 111}, {115, 115}, {116, 116}},
        differ[] = {{10, 12}, {11, 10}, {12, 11}};                /* ioctlsocket, inet_addr, inet_ntoa */
    char a[16], b[24]; int ok = 1;
    for (unsigned k = 0; k < sizeof same / sizeof *same; k++) { snprintf(a, sizeof a, "#%d", same[k].ws2); snprintf(b, sizeof b, "wsock32!ord%d", same[k].wsock); ok &= is("WS2_32.dll", a, b) & is("WSOCK32.dll", a, b); }
    for (unsigned k = 0; k < sizeof differ / sizeof *differ; k++) { snprintf(a, sizeof a, "#%d", differ[k].ws2); snprintf(b, sizeof b, "wsock32!ord%d", differ[k].wsock); ok &= is("WS2_32.dll", a, b); snprintf(b, sizeof b, "wsock32!ord%d", differ[k].ws2); ok &= is("WSOCK32.dll", a, b); }
    ok &= is("WS2_32.dll", "WSAStartup", "wsock32!WSAStartup");
    assert(ok); puts("winsock_ordinals: WS2_32's and WSOCK32's numbers reach the right functions");
    return 0;
}
