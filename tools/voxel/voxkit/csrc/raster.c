/* Triangle rasteriser for voxkit previews (stage scenes with tens of thousands of triangles).
 *
 * xy   : n*3*2 float, screen pixels (y down)
 * z    : n*3 float, depth (smaller = nearer); for perspective pass 1/w-correct depth already linearised
 * uv   : n*3*2 float, atlas uv (0..1, v down); ignored when tex_id < 0
 * col  : n*3 float, flat RGB (0..1) used when tex_id < 0, or a multiplier applied to the texel when tex_id >= 0
 * tex  : n int, texture index (or -1)
 * texs : packed RGB uint8 textures; texture k starts at byte toff[k] and is tws[k] x ths[k]
 * out  : W*H*3 float (pre-filled background), zbuf W*H float (pre-filled +inf)
 * Perspective-correct UVs are not needed: callers subdivide or accept affine error on small triangles.
 */
#include <math.h>
#include <stddef.h>
#include <stdint.h>

static inline float edge(float ax, float ay, float bx, float by, float px, float py)
{
    return (bx - ax) * (py - ay) - (by - ay) * (px - ax);
}

void raster(int n, const float *xy, const float *z, const float *uv, const float *col, const int *tex,
            const uint8_t *texs, const long long *toff, const int *tws, const int *ths, float *out, float *zbuf,
            int W, int H)
{
    for (int t = 0; t < n; t++) {
        const float *p = xy + t * 6;
        float x0 = p[0], y0 = p[1], x1 = p[2], y1 = p[3], x2 = p[4], y2 = p[5];
        float area = edge(x0, y0, x1, y1, x2, y2);
        if (fabsf(area) < 1e-9f) continue;
        int minx = (int)floorf(fminf(x0, fminf(x1, x2)));
        int maxx = (int)ceilf(fmaxf(x0, fmaxf(x1, x2)));
        int miny = (int)floorf(fminf(y0, fminf(y1, y2)));
        int maxy = (int)ceilf(fmaxf(y0, fmaxf(y1, y2)));
        if (maxx < 0 || maxy < 0 || minx >= W || miny >= H) continue;
        if (minx < 0) minx = 0;
        if (miny < 0) miny = 0;
        if (maxx > W - 1) maxx = W - 1;
        if (maxy > H - 1) maxy = H - 1;
        const float *zz = z + t * 3;
        const float *uu = uv + t * 6;
        const float *cc = col + t * 3;
        int tid = tex[t];
        for (int y = miny; y <= maxy; y++) {
            float py = y + 0.5f;
            for (int x = minx; x <= maxx; x++) {
                float px = x + 0.5f;
                float w0 = edge(x1, y1, x2, y2, px, py) / area;
                float w1 = edge(x2, y2, x0, y0, px, py) / area;
                float w2 = 1.0f - w0 - w1;
                if (w0 < -1e-5f || w1 < -1e-5f || w2 < -1e-5f) continue;
                float d = w0 * zz[0] + w1 * zz[1] + w2 * zz[2];
                int i = y * W + x;
                if (d >= zbuf[i]) continue;
                zbuf[i] = d;
                float r = cc[0], g = cc[1], b = cc[2];
                if (tid >= 0) {
                    int tw = tws[tid], th = ths[tid];
                    float u = w0 * uu[0] + w1 * uu[2] + w2 * uu[4];
                    float v = w0 * uu[1] + w1 * uu[3] + w2 * uu[5];
                    int tx = (int)(u * tw), ty = (int)(v * th);
                    if (tx < 0) tx = 0;
                    if (ty < 0) ty = 0;
                    if (tx >= tw) tx = tw - 1;
                    if (ty >= th) ty = th - 1;
                    const uint8_t *s = texs + toff[tid] + ((size_t)ty * tw + tx) * 3;
                    r *= s[0] / 255.0f;
                    g *= s[1] / 255.0f;
                    b *= s[2] / 255.0f;
                }
                out[i * 3 + 0] = r;
                out[i * 3 + 1] = g;
                out[i * 3 + 2] = b;
            }
        }
    }
}
