/* Greedy mesher for voxkit. Merges visible voxel faces by geometry only (colour is baked into the texture later),
 * so the mesh is palette-independent and every island variant reuses it.
 *
 * Grid layout: C order (x, y, z), index = (x * H + y) * D + z.
 * mask[i]  = 1 if the voxel belongs to the group being meshed.
 * occ[i]   = 1 if the voxel hides a neighbour's face (opaque solid).
 * closed   = bit per direction (0:+X 1:-X 2:+Y 3:-Y 4:+Z 5:-Z): treat outside the grid as solid on that side,
 *            so interior tiles can drop the faces that would be hidden by their neighbours.
 * out      = 6 ints per quad: dir, slice, u0, v0, du, dv. For axis a, u is axis (a+1)%3 and v is axis (a+2)%3.
 * Returns the number of quads, or -1 if max_quads was too small.
 */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

int greedy(const uint8_t *mask, const uint8_t *occ, int W, int H, int D, int closed, int *out, int max_quads)
{
    int dims[3] = {W, H, D};
    int n = 0;
    int maxdim = W > H ? W : H;
    if (D > maxdim) maxdim = D;
    uint8_t *m2 = (uint8_t *)malloc((size_t)maxdim * maxdim);
    if (!m2) return -1;
    for (int dir = 0; dir < 6; dir++) {
        int a = dir / 2, sg = (dir % 2 == 0) ? 1 : -1;
        int ua = (a + 1) % 3, va = (a + 2) % 3;
        int U = dims[ua], V = dims[va], S = dims[a];
        int outside_solid = (closed >> dir) & 1;
        for (int s = 0; s < S; s++) {
            int any = 0;
            for (int u = 0; u < U; u++) {
                for (int v = 0; v < V; v++) {
                    int p[3];
                    p[a] = s; p[ua] = u; p[va] = v;
                    int i = (p[0] * H + p[1]) * D + p[2];
                    uint8_t vis = 0;
                    if (mask[i]) {
                        int q[3] = {p[0], p[1], p[2]};
                        q[a] += sg;
                        if (q[a] < 0 || q[a] >= S) vis = !outside_solid;
                        else vis = !occ[(q[0] * H + q[1]) * D + q[2]];
                    }
                    m2[u * V + v] = vis;
                    any |= vis;
                }
            }
            if (!any) continue;
            for (int u = 0; u < U; u++) {
                for (int v = 0; v < V;) {
                    if (!m2[u * V + v]) { v++; continue; }
                    /* grow along v first, then along u while the whole strip is set */
                    int dv = 1;
                    while (v + dv < V && m2[u * V + v + dv]) dv++;
                    int du = 1;
                    for (;;) {
                        if (u + du >= U) break;
                        int ok = 1;
                        for (int k = 0; k < dv; k++)
                            if (!m2[(u + du) * V + v + k]) { ok = 0; break; }
                        if (!ok) break;
                        du++;
                    }
                    for (int uu = 0; uu < du; uu++)
                        memset(&m2[(u + uu) * V + v], 0, dv);
                    if (n >= max_quads) { free(m2); return -1; }
                    int *o = &out[n * 6];
                    o[0] = dir; o[1] = s; o[2] = u; o[3] = v; o[4] = du; o[5] = dv;
                    n++;
                    v += dv;
                }
            }
        }
    }
    free(m2);
    return n;
}
