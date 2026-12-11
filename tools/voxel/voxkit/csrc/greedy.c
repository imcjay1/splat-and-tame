/* Greedy mesher for voxkit.
 *
 * Grid layout: C order (x, y, z), index = (x * H + y) * D + z.
 * key[i]   = 0 if the voxel is not in the group being meshed, else a merge key: only faces with equal keys merge.
 *            Shared-atlas mode passes the role slot + 1 (a quad must be one colour role); unique mode passes 1.
 * occ[i]   = 1 if the voxel hides a neighbour's face (opaque solid).
 * closed   = bit per direction (0:+X 1:-X 2:+Y 3:-Y 4:+Z 5:-Z): treat outside the grid as solid on that side.
 * cap      = if > 0, quads never cross a multiple of cap in u or v (world_spec 2.3: 16 x 16, lattice-aligned, so
 *            every voxel face maps to exactly one atlas cell). 0 = unlimited.
 * out      = 7 ints per quad: dir, slice, u0, v0, du, dv, key. For axis a, u is axis (a+1)%3 and v is (a+2)%3.
 * Returns the number of quads, or -1 if max_quads was too small.
 */
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

int greedy2(const uint8_t *key, const uint8_t *occ, int W, int H, int D, int closed, int cap, int *out, int max_quads)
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
                    if (key[i]) {
                        int q[3] = {p[0], p[1], p[2]};
                        q[a] += sg;
                        int hidden;
                        if (q[a] < 0 || q[a] >= S) hidden = outside_solid;
                        else hidden = occ[(q[0] * H + q[1]) * D + q[2]];
                        vis = hidden ? 0 : key[i];
                    }
                    m2[u * V + v] = vis;
                    any |= vis;
                }
            }
            if (!any) continue;
            for (int u = 0; u < U; u++) {
                for (int v = 0; v < V;) {
                    uint8_t k = m2[u * V + v];
                    if (!k) { v++; continue; }
                    int vlim = V, ulim = U;
                    if (cap > 0) {
                        int vb = (v / cap + 1) * cap, ub = (u / cap + 1) * cap;
                        if (vb < vlim) vlim = vb;
                        if (ub < ulim) ulim = ub;
                    }
                    int dv = 1;
                    while (v + dv < vlim && m2[u * V + v + dv] == k) dv++;
                    int du = 1;
                    for (;;) {
                        if (u + du >= ulim) break;
                        int ok = 1;
                        for (int t = 0; t < dv; t++)
                            if (m2[(u + du) * V + v + t] != k) { ok = 0; break; }
                        if (!ok) break;
                        du++;
                    }
                    for (int uu = 0; uu < du; uu++)
                        memset(&m2[(u + uu) * V + v], 0, dv);
                    if (n >= max_quads) { free(m2); return -1; }
                    int *o = &out[n * 7];
                    o[0] = dir; o[1] = s; o[2] = u; o[3] = v; o[4] = du; o[5] = dv; o[6] = k;
                    n++;
                    v += dv;
                }
            }
        }
    }
    free(m2);
    return n;
}
