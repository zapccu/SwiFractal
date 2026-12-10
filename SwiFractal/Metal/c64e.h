//
//  c64e.h
//  SwiFractal
//
//  Complex number with c64 mantissa and a shared int exponent: value = m * 2^e
//
//  Used for the deltas of the perturbation iteration. The mantissa has the precision of
//  Metal64 (48 bits), the exponent extends the range beyond float (≈1e-38).
//  Real and imaginary part share one exponent, so a complex operation needs only one
//  normalization. A component which is smaller than the other one by more than ~2^60
//  loses its precision, this is irrelevant for the perturbation formula.
//

#ifndef __C64E_H
#define __C64E_H

#include <metal_stdlib>
#include <c64.h>

using namespace metal;

// Real value with f64 mantissa and int exponent. Input format for the ΔC axes.
// This struct must match exactly with the Swift struct MetalExpReal
struct ExpReal {
    float2 m;           // f64 mantissa, |m| in [0.5, 1) or 0
    int32_t e;          // Exponent
    int32_t reserved;   // Padding
};

// Complex value with c64 mantissa and int exponent. Input format for SA coefficients.
// This struct must match exactly with the Swift struct MetalExpComplex
struct ExpComplex {
    float4 m;           // c64 mantissa
    int32_t e;          // Exponent
    int32_t reserved0;  // Padding
    int32_t reserved1;
    int32_t reserved2;
};

// Complex value with c64 mantissa and int exponent
struct c64e {
    c64 m;      // Mantissa, max(|re.hi|, |im.hi|) in [0.5, 1) after normalization, or 0
    int e;      // Exponent
};

// Exact scaling by 2^k (hi and lo parts are scaled separately)
static inline c64 c64e_scale(c64 a, int k) {
    return c64(ldexp(a.v, int4(k)));
}

// True if value is 0
static inline bool c64e_isZero(c64e a) {
    return a.m.v.x == 0.0f && a.m.v.z == 0.0f;
}

// Create normalized c64e from mantissa and exponent
static inline c64e c64e_make(c64 m, int e) {
    float a = max(abs(m.v.x), abs(m.v.z));
    if (a == 0.0f) {
        return { c64(), 0 };
    }
    if (!isfinite(a)) {
        return { m, e };        // Inf / NaN are kept, the iteration escapes or reports an error
    }
    int k;
    frexp(a, k);
    return { c64e_scale(m, -k), e + k };
}

// Create c64e from c64
static inline c64e c64e_make(c64 m) {
    return c64e_make(m, 0);
}

// Create c64e from ExpComplex input
static inline c64e c64e_make(ExpComplex a) {
    return c64e_make(c64(a.m), a.e);
}

// Create c64e from real and imaginary part
static inline c64e c64e_make(ExpReal re, ExpReal im) {
    bool reZero = re.m.x == 0.0f;
    bool imZero = im.m.x == 0.0f;
    if (reZero && imZero) { return { c64(), 0 }; }
    if (imZero) { return c64e_make(c64(re.m, F2_ZERO), re.e); }
    if (reZero) { return c64e_make(c64(F2_ZERO, im.m), im.e); }
    int e = max(re.e, im.e);
    // A difference > 126 would underflow, the smaller part is irrelevant then
    float2 r = (e - re.e > 126) ? F2_ZERO : ldexp(re.m, int2(re.e - e));
    float2 i = (e - im.e > 126) ? F2_ZERO : ldexp(im.m, int2(im.e - e));
    return c64e_make(c64(r, i), e);
}

// Convert to c64. Values below the float range become 0
static inline c64 c64e_toC64(c64e a) {
    if (c64e_isZero(a) || a.e < -150) { return c64(); }
    return c64e_scale(a.m, a.e);
}

// Multiplication
static inline c64e operator * (c64e a, c64e b) {
    return c64e_make(a.m * b.m, a.e + b.e);
}

// Multiplication with c64 (exponent 0)
static inline c64e operator * (c64e a, c64 b) {
    return c64e_make(a.m * b, a.e);
}

// Multiplication with float
static inline c64e operator * (float b, c64e a) {
    return c64e_make(b * a.m, a.e);
}

// Square
static inline c64e sqr(c64e a) {
    return c64e_make(sqr(a.m), 2 * a.e);
}

// Addition: align the smaller exponent to the larger one
static inline c64e operator + (c64e a, c64e b) {
    if (c64e_isZero(a)) { return b; }
    if (c64e_isZero(b)) { return a; }
    int d = a.e - b.e;
    if (d > 60) { return a; }       // b is below the precision of a
    if (d < -60) { return b; }
    return d >= 0
        ? c64e_make(a.m + c64e_scale(b.m, -d), a.e)
        : c64e_make(c64e_scale(a.m, d) + b.m, b.e);
}

// Addition with c64 (exponent 0)
static inline c64e operator + (c64e a, c64 b) {
    return a + c64e_make(b);
}

// Addition with float
static inline c64e operator + (c64e a, float b) {
    return a + c64e_make(c64(b));
}

// True if nZ < |a|² (comparison of the exponents, then the mantissas)
static inline bool c64e_normGreater(c64e a, f64 nZ) {
    if (c64e_isZero(a)) { return false; }
    float nz = nZ.v.x;
    if (nz <= 0.0f) { return true; }
    float na = norm(a.m).v.x;       // in [0.25, 2)
    int ez, ea;
    float mz = frexp(nz, ez);
    float ma = frexp(na, ea);
    ea += 2 * a.e;
    return ez != ea ? ez < ea : mz < ma;
}

// Natural logarithm of |a|
static inline f64 c64e_logAbs(c64e a) {
    return log(abs(a.m)) + f64(float(a.e)) * F64_LOG2;
}

#endif
