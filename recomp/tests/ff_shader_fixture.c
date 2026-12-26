/* Expose the actual fallback shader and state packing to the Metal pixel test. */
#include "../runtime/win32/d3d9_shader.c"
#include "../runtime/win32/d3d9_fmt.c"
#include <assert.h>

char *test_ff_msl(void) { return msl_ps(FF_MSL_PS); }
void test_ff_constants(unsigned stage, int projected, float out[11][4])
{
    Dev9 d = {0}; Tex9 tex = {0}; tex.fmt = 21;
    assert(stage < FF_STAGES && FF_CONSTS == 11);
    for (unsigned s = 0; s < FF_STAGES; s++) {
        d.tss[s][1] = s > stage ? 1 : 2; /* DISABLE / SELECTARG1 */
        d.tss[s][2] = s == stage ? 2 : 1; /* TEXTURE / CURRENT */
        d.tss[s][4] = 1;
        d.tss[s][24] = s == stage ? (projected ? 0x100 : 4) : 0;
    }
    d.tex[stage] = &tex;
    ff_consts(&d, out);
    for (unsigned s = 0; s < FF_STAGES; s++) assert(out[10][s] == (float)(s == stage && projected));
}
void test_a8_sampled(void)              /* A8 texels reach the GPU as (0, 0, 0, a); other formats are unchanged */
{
    const uint8_t a8[4] = {0, 1, 128, 255}, l8[4] = {0, 1, 128, 255}; uint8_t o[16];
    d9_to_sampled(28, a8, 4, 4, 0, 1, o);
    for (int k = 0; k < 4; k++) assert(!o[4 * k] && !o[4 * k + 1] && !o[4 * k + 2] && o[4 * k + 3] == a8[k]);
    d9_to_sampled(50, l8, 4, 4, 0, 1, o);
    for (int k = 0; k < 4; k++) assert(o[4 * k] == l8[k] && o[4 * k + 1] == l8[k] && o[4 * k + 2] == l8[k] && o[4 * k + 3] == 255);
}
