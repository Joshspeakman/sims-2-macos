/* A cursor made as The Sims 2 makes its camera-drag arrow: a 1-bit DIB section for the mask, the picture put into a
 * device bitmap with SetDIBits (8 bits, a grey palette), CreateIconIndirect, and DestroyCursor of the one before. The
 * 1-bit section used to be refused, and the game wrote the mask through a null pointer. The link fixture (guest memory,
 * stubs) is the thread lifecycle test's. */
#define main thread_lifecycle_main
#include "thread_lifecycle_test.c"
#undef main
void imp_gdi32_CreateDIBSection(Ctx *), imp_gdi32_CreateCompatibleBitmap(Ctx *), imp_gdi32_SetDIBits(Ctx *), imp_gdi32_DeleteObject(Ctx *);
void imp_user32_CreateIconIndirect(Ctx *), imp_user32_DestroyCursor(Ctx *);
int w32_cursor_now(uint32_t *key, const uint8_t **bgra, int *w, int *h, int *hx, int *hy);
int w32_screen_w = 640, w32_screen_h = 480, w32_cursor_visible_count;
static uint32_t shown; uint32_t w32_cursor_handle(void) { return shown; }
static uint32_t call(Ctx *c, void (*f)(Ctx *), int n, const uint32_t *a)
{
    c->esp = sp; memset(G_MEM + sp, 0, 64); for (int k = 0; k < n; k++) rt_w32(G_MEM, sp + 4 + 4 * k, a[k]);
    f(c); return c->eax;
}
#define CALL(c, f, ...) call(c, f, (int)(sizeof((uint32_t[]){__VA_ARGS__}) / 4), (uint32_t[]){__VA_ARGS__})
static void header(uint32_t at, uint32_t bpp)          /* BITMAPINFOHEADER, 32x32 bottom-up, and a palette */
{
    memset(G_MEM + at, 0, 40 + 1024); rt_w32(G_MEM, at, 40); rt_w32(G_MEM, at + 4, 32); rt_w32(G_MEM, at + 8, 32); rt_w16(G_MEM, at + 12, 1); rt_w16(G_MEM, at + 14, (uint16_t)bpp);
    for (uint32_t k = 0; k < 256 && bpp == 8; k++) rt_w32(G_MEM, at + 40 + 4 * k, k * 0x10101u);
}
int main(void)
{
    G_MEM = mmap(0, 1ull << 32, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON | MAP_NORESERVE, -1, 0); assert(G_MEM != MAP_FAILED);
    w32_process_heap = heap_create(0, 0); sp = vm_alloc(0, 1 << 20, 0x3000, 4); uint32_t m = vm_alloc(0, 1 << 16, 0x3000, 4);
    Ctx c = {.fs_base = w32_new_thread_teb(sp, sp + (1 << 20))};
    uint32_t bi = m, out = m + 0x1000, pic = m + 0x2000, ii = m + 0x3000;

    header(bi, 1); uint32_t mask = CALL(&c, imp_gdi32_CreateDIBSection, 0, bi, 0, out, 0, 0), bits = rt_r32(G_MEM, out);
    assert(mask && bits);
    memset(G_MEM + bits, 0xff, 128);                       /* all transparent, then one pixel: 5 across, 3 down */
    G_MEM[bits + (31 - 3) * 4 + 5 / 8] &= (uint8_t)~(0x80 >> 5 % 8);
    header(bi, 8); memset(G_MEM + pic, 0, 32 * 32); G_MEM[pic + (31 - 3) * 32 + 5] = 0x9c;
    uint32_t col = CALL(&c, imp_gdi32_CreateCompatibleBitmap, 0x20004, 32, 32); assert(col);
    assert(CALL(&c, imp_gdi32_SetDIBits, 0x20004, col, 0, 32, pic, bi, 0) == 32);

    uint32_t first_key = 0;
    for (int k = 0; k < 1000; k++) {                       /* a long drag: a new one each time, the last destroyed (there is room for 256) */
        if (shown) CALL(&c, imp_user32_DestroyCursor, shown);
        rt_w32(G_MEM, ii, 0); rt_w32(G_MEM, ii + 4, 16); rt_w32(G_MEM, ii + 8, 15); rt_w32(G_MEM, ii + 12, mask); rt_w32(G_MEM, ii + 16, col);
        shown = CALL(&c, imp_user32_CreateIconIndirect, ii); assert(shown >= 0x40000);
        uint32_t key; const uint8_t *px; int w, h, hx, hy; assert(w32_cursor_now(&key, &px, &w, &h, &hx, &hy));
        assert(w == 32 && h == 32 && hx == 16 && hy == 15 && key != first_key); if (!k) first_key = key;   /* (the key tells a new picture) */
        for (int y = 0; y < 32; y++) for (int x = 0; x < 32; x++) {
            uint32_t v; memcpy(&v, px + 4 * (y * 32 + x), 4); assert(v == (x == 5 && y == 3 ? 0xff9c9c9cu : 0));
        }
    }
    CALL(&c, imp_user32_DestroyCursor, shown); { uint32_t key; const uint8_t *px; int w, h, hx, hy; assert(!w32_cursor_now(&key, &px, &w, &h, &hx, &hy)); }
    CALL(&c, imp_gdi32_DeleteObject, mask); CALL(&c, imp_gdi32_DeleteObject, col);
    puts("cursor_make: 1000 cursors from a 1-bit mask and SetDIBits");
    return 0;
}
