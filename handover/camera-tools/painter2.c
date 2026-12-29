// Sprite painter: renders a posed figure made of simple solids to pixels with a fixed colour ramp per
// material. Build: gcc -O3 -march=native -ffast-math -fopenmp -shared -fPIC -o painter.so painter.c -lm
#include <math.h>
#include <stdlib.h>
#include <string.h>
typedef struct {
    int type, mat, grp, det;
    float k, c[3], ax[9], h[3], r, a[3], b[3], r1, r2, n[3], fl, tp, bc[3], br, dv;
} Prim;
#define V(p) p[0], p[1], p[2]
static inline float dot3(const float *a, const float *b) { return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; }
static inline float cl(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static float sd(const Prim *q, const float *p) {
    if (q->type == 0) {
        float ba[3], pa[3], v[3];
        for (int i = 0; i < 3; i++) {
            ba[i] = q->b[i] - q->a[i];
            pa[i] = p[i] - q->a[i];
        }
        float bb = dot3(ba, ba);
        float h = bb > 1e-9f ? cl(dot3(pa, ba) / bb, 0, 1) : 0;
        for (int i = 0; i < 3; i++)
            v[i] = pa[i] - ba[i] * h;
        float r = q->r1 + (q->r2 - q->r1) * h;
        if (q->fl > 1.01f) {
            float s = q->fl, vn = dot3(v, q->n);
            for (int i = 0; i < 3; i++)
                v[i] += q->n[i] * vn * (s - 1);
            float L = sqrtf(dot3(v, v));
            float g = L > 1e-6f ? sqrtf(1 + (s * s - 1) * (vn * s / L) * (vn * s / L)) : 1;
            return (L - r) / g;
        }
        return sqrtf(dot3(v, v)) - r;
    }
    float d[3], l[3];
    for (int i = 0; i < 3; i++)
        d[i] = p[i] - q->c[i];
    for (int i = 0; i < 3; i++)
        l[i] = d[0] * q->ax[i * 3] + d[1] * q->ax[i * 3 + 1] + d[2] * q->ax[i * 3 + 2];
    if (q->type == 1) {
        float s = 1;
        if (q->tp != 0) {
            s = 1 - q->tp * cl(l[2] / q->h[2], -1, 1);
            l[0] /= s;
            l[1] /= s;
        }
        float m = 0, o = 0;
        for (int i = 0; i < 3; i++) {
            float e = fabsf(l[i]) - (q->h[i] - q->r);
            if (e > 0)
                o += e * e;
            m = i ? (e > m ? e : m) : e;
        }
        float r = sqrtf(o) + (m < 0 ? m : 0) - q->r;
        return q->tp != 0 ? r * .8f * (s < 1 ? s : 1) : r;
    }
    float k0 = 0, k1 = 0;
    for (int i = 0; i < 3; i++) {
        float a = l[i] / q->h[i], b = a / q->h[i];
        k0 += a * a;
        k1 += b * b;
    }
    k0 = sqrtf(k0);
    k1 = sqrtf(k1);
    return k1 < 1e-9f ? -q->h[0] : k0 * (k0 - 1) / k1;
}
static float map(const Prim *P, const int *id, int n, const float *p, int *hit) {
    float best = 1e9, g = 1e9, gr = 1e9;
    int gi = -1, bi = -1, cg = -99999;
    for (int j = 0; j < n; j++) {
        const Prim *q = P + id[j];
        float d = sd(q, p);
        if (q->grp != cg) {
            if (g < best) {
                best = g;
                bi = gi;
            }
            cg = q->grp;
            g = d;
            gr = d;
            gi = id[j];
        } else {
            float k = q->k, h = k > 0 ? cl(.5f + .5f * (g - d) / k, 0, 1) : (d < g ? 1 : 0);
            if (d < gr) {
                gr = d;
                gi = id[j];
            }
            g = g * (1 - h) + d * h - k * h * (1 - h);
        }
    }
    if (g < best) {
        best = g;
        bi = gi;
    }
    *hit = bi;
    return best;
}
static int tag[4096];
// out: ramp tone per sample; W,H final size; ss supersample
void render(const Prim *P, int n, int W, int H, int ss, float S, float ox, float oy, float tilt,
            const float *L, const int *rampN, const unsigned char *ramp, const float *matp,
            unsigned char *out, float *depth, int *ids) {
    int w = W * ss, h = H * ss;
    float st = sinf(tilt), ct = cosf(tilt);
    float dir[3] = {0, ct, -st}, U[3] = {0, st, ct};
    int *M = malloc(sizeof(int) * w * h), *T = malloc(sizeof(int) * w * h);
    float *D = malloc(sizeof(float) * w * h);
    int *I = malloc(sizeof(int) * w * h);
    void sample(int x, int y) {
            int c[512];
            int o = y * w + x;
            M[o] = -1;
            D[o] = 1e9;
            I[o] = -1;
            float X = ((x + .5f) / ss - ox) / S, Vv = -((y + .5f) / ss - oy) / S;
            int m = 0;
            float t0 = 1e9, t1 = -1e9;
            for (int j = 0; j < n; j++) {
                const Prim *q = P + j;
                float dx = X - q->bc[0], dy = Vv - (q->bc[1] * st + q->bc[2] * ct),
                      rr = q->br + q->k * .6f + .004f;
                float e = rr * rr - dx * dx - dy * dy;
                if (e <= 0)
                    continue;
                c[m++] = j;
                float z = q->bc[1] * ct - q->bc[2] * st, s = sqrtf(e);
                if (z - s < t0)
                    t0 = z - s;
                if (z + s > t1)
                    t1 = z + s;
                if (m >= 512)
                    break;
            }
            if (!m)
                return;
            float og[3] = {X, Vv * U[1], Vv * U[2]};
            float t = t0;
            int hit = -1;
            float p[3];
            int ok = 0;
            for (int i = 0; i < 90 && t < t1 + .01f; i++) {
                for (int a = 0; a < 3; a++)
                    p[a] = og[a] + dir[a] * t;
                float d = map(P, c, m, p, &hit);
                if (d < .0012f) {
                    ok = 1;
                    break;
                }
                t += d * .82f > .001f ? d * .82f : .001f;
            }
            if (!ok)
                return;
            float N[3];
            const float e = .004f;
            int z;
            for (int a = 0; a < 3; a++) {
                float q1[3] = {V(p)}, q2[3] = {V(p)};
                q1[a] += e;
                q2[a] -= e;
                N[a] = map(P, c, m, q1, &z) - map(P, c, m, q2, &z);
            }
            float nl = sqrtf(dot3(N, N)) + 1e-9f;
            for (int a = 0; a < 3; a++)
                N[a] /= nl;
            const Prim *q = P + hit;
            const float *mp = matp + q->mat * 4; /*metal,emis,-,-*/
            float ndl = dot3(N, L);
            float sh = 1;
            if (ndl > 0) {
                int cs[512], k = 0;
                for (int j = 0; j < n; j++) {
                    const Prim *g = P + j;
                    float v[3] = {g->bc[0] - p[0], g->bc[1] - p[1], g->bc[2] - p[2]};
                    float tt = dot3(v, L), d2 = dot3(v, v) - tt * tt;
                    if (tt + g->br < .02f || d2 > (g->br + .02f) * (g->br + .02f))
                        continue;
                    cs[k++] = j;
                }
                float s = .035f;
                for (int i = 0; i < 26 && s < 1.6f && k; i++) {
                    float r[3] = {p[0] + N[0] * .012f + L[0] * s, p[1] + N[1] * .012f + L[1] * s,
                                  p[2] + N[2] * .012f + L[2] * s};
                    float d = map(P, cs, k, r, &z);
                    if (d < .004f) {
                        sh = 0;
                        break;
                    }
                    float g = d / (s * .16f);
                    if (g < sh)
                        sh = g;
                    s += d > .012f ? d : .012f;
                }
            }
            float ao;
            {
                float r[3] = {p[0] + N[0] * .07f, p[1] + N[1] * .07f, p[2] + N[2] * .07f};
                ao = cl(map(P, c, m, r, &z) / .07f, 0, 1);
            }
            float v = .085f + .27f * (N[2] * .5f + .5f) * (.35f + .65f * ao) +
                      (ndl > 0 ? powf(ndl, 1.15f) * sh * .60f : 0);
            float hv[3] = {L[0] - dir[0], L[1] - dir[1], L[2] - dir[2]};
            float hl = sqrtf(dot3(hv, hv));
            float sp = cl((N[0] * hv[0] + N[1] * hv[1] + N[2] * hv[2]) / hl, 0, 1);
            if (mp[0] > 0 && sh > .4f)
                v += mp[0] * powf(sp, 26);
            // cool edge light from behind right
            float R[3] = {.62f, .62f, .42f};
            float rim = cl(dot3(N, R), 0, 1) * powf(1 - cl(-dot3(N, dir), 0, 1), 1.6f);
            v += rim * .42f * (.4f + .6f * ao);
            int mat = q->mat;
            if (q->det) {
                float l[3], d3[3];
                for (int a = 0; a < 3; a++)
                    d3[a] = p[a] - (q->type ? q->c[a] : q->a[a]);
                if (q->type) {
                    for (int a = 0; a < 3; a++)
                        l[a] = (d3[0] * q->ax[a * 3] + d3[1] * q->ax[a * 3 + 1] + d3[2] * q->ax[a * 3 + 2]) /
                               q->h[a];
                } else {
                    float ba[3];
                    for (int a = 0; a < 3; a++)
                        ba[a] = q->b[a] - q->a[a];
                    float bb = dot3(ba, ba);
                    l[2] = 2 * dot3(d3, ba) / bb - 1;
                    l[0] = l[1] = 0;
                }
                if (q->det == 1 && l[2] < -q->dv)
                    mat = q->mat + 1; /* trim at the lower edge */
                if (q->det == 2) {
                    float f = (l[2] * .5f + .5f) * q->dv;
                    f -= floorf(f);
                    if (f < .2f)
                        v -= .26f;
                    else if (f > .84f)
                        v += .12f;
                } /* bands */
                if (q->det == 3 && fabsf(l[0]) < q->dv)
                    v -= .24f; /* seam */
                if (q->det == 4 && fabsf(l[0]) < q->dv && l[1] > 0)
                    mat = q->mat + 1;
                if (q->det == 6) { /* hair strands along a lock */
                    float ba[3], w3[3], sd3[3];
                    for (int a = 0; a < 3; a++) ba[a] = q->b[a] - q->a[a];
                    float bb = dot3(ba, ba), hh = dot3(d3, ba) / bb;
                    for (int a = 0; a < 3; a++) w3[a] = d3[a] - ba[a] * hh;
                    sd3[0] = ba[1] * dir[2] - ba[2] * dir[1];
                    sd3[1] = ba[2] * dir[0] - ba[0] * dir[2];
                    sd3[2] = ba[0] * dir[1] - ba[1] * dir[0];
                    float x = dot3(w3, sd3) / sqrtf(dot3(sd3, sd3) + 1e-9f) / q->r1;
                    float s1 = sinf(x * 5.5f + q->dv * 7.f), s2 = sinf(x * 11.f + q->dv * 3.1f);
                    v += .075f * s1 + .05f * s2 + .05f * (sinf(q->dv * 12.9f));
                }
                if (q->det == 5 && (fabsf(l[0]) > q->dv || l[2] < -q->dv))
                    mat = q->mat + 1;
            }
            int Rn = rampN[mat];
            const float *m2 = matp + mat * 4;
            int tn;
            if (m2[1] > 0)
                tn = Rn - 1 - (sp < .55f ? 1 : 0);
            else
                tn = (int)floorf(cl(v, 0, .999f) * Rn);
            M[o] = mat;
            T[o] = tn;
            D[o] = t;
            I[o] = hit;
    }
#pragma omp parallel for schedule(dynamic, 1)
    for (int Y = 0; Y < H; Y++)
        for (int Xp = 0; Xp < W; Xp++) {
            int e = ss - 1, q[4] = {(Y * ss) * w + Xp * ss, (Y * ss) * w + Xp * ss + e, (Y * ss + e) * w + Xp * ss, (Y * ss + e) * w + Xp * ss + e};
            sample(Xp * ss, Y * ss); sample(Xp * ss + e, Y * ss); sample(Xp * ss, Y * ss + e); sample(Xp * ss + e, Y * ss + e);
            int same = 1;
            for (int k = 1; k < 4; k++)
                if (M[q[k]] != M[q[0]] || (M[q[0]] >= 0 && T[q[k]] != T[q[0]])) same = 0;
            for (int j = 0; j < ss; j++)
                for (int i = 0; i < ss; i++) {
                    if ((i == 0 || i == e) && (j == 0 || j == e)) continue;
                    if (!same) sample(Xp * ss + i, Y * ss + j);
                    else { int o = (Y * ss + j) * w + Xp * ss + i; M[o] = M[q[0]]; T[o] = T[q[0]]; D[o] = D[q[0]]; I[o] = I[q[0]]; }
                }
        }
    // majority vote per pixel
    for (int y = 0; y < H; y++)
        for (int x = 0; x < W; x++) {
            int o = y * W + x, cnt = 0, bk = -1, bn = 0;
            float dz = 1e9;
            int keys[64], num[64], K = 0, idk[64];
            for (int j = 0; j < ss; j++)
                for (int i = 0; i < ss; i++) {
                    int s = (y * ss + j) * w + x * ss + i;
                    if (M[s] < 0)
                        continue;
                    cnt++;
                    int key = M[s] * 16 + T[s];
                    int f = -1;
                    for (int q = 0; q < K; q++)
                        if (keys[q] == key) {
                            f = q;
                            break;
                        }
                    if (f < 0) {
                        f = K++;
                        keys[f] = key;
                        num[f] = 0;
                        idk[f] = I[s];
                    }
                    num[f]++;
                    if (D[s] < dz)
                        dz = D[s];
                }
            depth[o] = 1e9;
            ids[o] = -1;
            out[o * 4 + 3] = 0;
            if (cnt * 2 < ss * ss)
                continue;
            for (int q = 0; q < K; q++) {
                int wgt = num[q] * (matp[(keys[q] >> 4) * 4 + 1] > 0 ? 2 : 1);
                if (wgt > bn) {
                    bn = wgt;
                    bk = q;
                }
            }
            int mt = keys[bk] >> 4, tn = keys[bk] & 15;
            memcpy(out + o * 4, ramp + (mt * 8 + tn) * 4, 3);
            out[o * 4 + 3] = 255;
            depth[o] = dz;
            ids[o] = idk[bk] | (mt << 12) | (tn << 20);
        }
    free(M);
    free(T);
    free(D);
    free(I);
}
