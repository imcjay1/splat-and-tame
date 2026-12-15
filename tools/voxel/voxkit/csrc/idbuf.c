/* Id-buffer rasteriser for holecheck.py: the nearest triangle per pixel, both facings (no culling), with
 * perspective-correct depth.
 *
 * xy   : n*3*2 float, screen pixels (y down)
 * iz   : n*3 float, inverse view depth (1 / depth along the view axis; larger = nearer)
 * out  : W*H int (pre-filled -1), the index of the nearest triangle
 * izbuf: W*H float (pre-filled 0), its inverse depth
 */
#include <math.h>

static inline float edge(float ax, float ay, float bx, float by, float px, float py)
{
    return (bx - ax) * (py - ay) - (by - ay) * (px - ax);
}

void idbuf(int n, const float *xy, const float *iz, int *out, float *izbuf, int W, int H)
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
        const float *zz = iz + t * 3;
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
                if (d <= izbuf[i]) continue;
                izbuf[i] = d;
                out[i] = t;
            }
        }
    }
}
