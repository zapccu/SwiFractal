//
//  periods.metal
//  SwiFractal
//
//  Period and orbit detection for the inside of Mandelbrot and Julia sets.
//  Same algorithms as the CPU implementation (FractalCalc+Periods.swift):
//  A detector delivers period candidates, the candidates are verified with Newton's method.
//

#include <metal_stdlib>
#include <c64.h>
#include "mandelbrot.h"

using namespace metal;


// MARK: - Cycle derivatives and verification

// p iterations of z -> z² + c, the derivatives are calculated along.
// Order of updates is important! Old values on the right hand side.
CycleDerivatives iterateCycle(c64 z0, c64 c, int p) {
    c64 z = z0;
    c64 dz = c64(1.0f);
    c64 dc = c64();
    c64 dzz = c64();
    c64 dzc = c64();
    for (int k = 0; k < p; k++) {
        c64 ndzz = 2.0f * (dz * dz + z * dzz);
        c64 ndzc = 2.0f * (dc * dz + z * dzc);
        c64 ndc  = 2.0f * z * dc + 1.0f;
        c64 ndz  = 2.0f * z * dz;
        z = sqr(z) + c;
        dz = ndz; dc = ndc; dzz = ndzz; dzc = ndzc;
    }
    return { z, dz, dc, dzz, dzc };
}

// Newton refinement of a cycle of period q, starting near Z.
// - Returns: true, if Newton converges. zOut = cycle point, rOut = derivatives at zOut
bool refineCycle(c64 Z, c64 C, int q, constant MetalComputeParameters *MP,
                 thread c64 &zOut, thread CycleDerivatives &rOut) {
    if (q < 1) { return false; }
    f64 tNewton = f64(MP->tNewton);
    c64 z = Z;
    for (int s = 0; s < MP->newtonSteps; s++) {
        CycleDerivatives r = iterateCycle(z, C, q);
        c64 denom = r.dz - 1.0f;
        if (norm(denom) < f64(1.0e-20f)) { return false; }    // λ ≈ 1: parabolic, no decision
        c64 delta = (r.z - z) / denom;
        z = z - delta;
        if (norm(delta) < tNewton) {
            zOut = z;
            rOut = iterateCycle(z, C, q);                       // Derivatives at z*
            return true;
        }
    }
    return false;
}

// Checks the divisors of the candidate period in ascending order.
// - Returns: true, if an attracting cycle near Z was found. cycle contains the smallest period
bool verifyCycle(c64 Z, c64 C, int p, constant MetalComputeParameters *MP, thread CycleInfo &cycle) {
    if (p < 1) { return false; }
    f64 t2 = f64(MP->t2);
    for (int q = 1; q <= p; q++) {
        if (p % q != 0) { continue; }
        c64 z;
        CycleDerivatives r;
        if (!refineCycle(Z, C, q, MP, z, r)) { continue; }
        if (!(norm(z - Z) < t2)) { continue; }                  // Orbit is really there
        if (!(norm(r.dz) < f64(1.0f))) { continue; }            // Attracting
        cycle.period = q;
        cycle.z = z;
        cycle.r = r;
        return true;
    }
    return false;
}


// MARK: - Results

// Continuous iteration count: iteration at which the orbit came closer than ε to the cycle.
f64 smoothConvergence(int i, c64 Z, thread const CycleInfo &cycle, constant MetalComputeParameters *MP) {
    f64 eps = f64(MP->eps);                 // Detection distance = sqrt(t1)
    f64 d = abs(Z - cycle.z);
    f64 absL = abs(cycle.r.dz);
    f64 smooth = f64(float(i));
    if (d > f64(0.0f) && absL > f64(0.0f) && absL < f64(1.0f)) {
        smooth = smooth + f64(float(cycle.period)) * log(eps / d) / log(absL);
    }
    return max(smooth, f64(0.0f));
}

// Interior distance estimate, normalized for color mapping (0...1)
f64 interiorDistance(thread const CycleInfo &cycle, constant MetalComputeParameters *MP) {
    f64 lam2 = norm(cycle.r.dz);
    f64 denom = abs(cycle.r.dzc + cycle.r.dzz * cycle.r.dc / (1.0f - cycle.r.dz));
    if (!(denom > f64(0.0f))) { return f64(0.0f); }
    f64 d = log((f64(1.0f) - lam2) / denom);
    f64 logPixel = f64(MP->logPixel);
    f64 logMinSize = f64(MP->logMinSize);
    f64 v = (d - logPixel) / (logMinSize - logPixel);
    return min(max(v, f64(0.0f)), f64(1.0f));
}

// Builds the result for a point inside the set, depending on colorizeInside.
//   CI_DISTANCE:                         smoothIter = period,           nZ = |λ|, distance = interior distance
//   CI_ORBITS, CI_BRENT, CI_BRENT_LAMBDA: smoothIter = smooth iteration, nZ = |λ|, distance = period
MandelbrotResult insideResult(int i, c64 Z, thread const CycleInfo &cycle, constant MetalComputeParameters *MP) {
    f64 absL = abs(cycle.r.dz);
    if (MP->colorizeInside == CI_DISTANCE) {
        return {
            flt2(float(cycle.period)),              // smoothIter = period
            absL.v,                                 // nZ = |λ|
            F2_ZERO, F2_ZERO,                       // normal
            interiorDistance(cycle, MP).v,          // distance
            F2_ZERO,                                // stripeAvg
            F2_ZERO,                                // filament
            R_INSIDE
        };
    }
    return {
        smoothConvergence(i, Z, cycle, MP).v,       // smoothIter
        absL.v,                                     // nZ = |λ|
        F2_ZERO, F2_ZERO,                           // normal
        flt2(float(cycle.period)),                  // distance = period
        F2_ZERO,                                    // stripeAvg
        F2_ZERO,                                    // filament
        R_INSIDE
    };
}


// MARK: - Detectors

// Initialize period detector
// - Parameters:
//   - d: Detector
//   - Z0: Start value of the iteration
//   - MP: Compute parameters
void initPeriodDetector(thread PeriodDetector &d, c64 Z0, constant MetalComputeParameters *MP) {
    // Ring buffer
    d.orbitCapacity = clamp(MP->orbitLength, 1, MAX_ORBIT_LENGTH);
    d.orbits[0] = Z0;
    d.orbitCount = 1;
    d.orbitHead = 1 % d.orbitCapacity;

    // Brent. Z0 belongs to iteration -1, because Z in loop step i is Z_(i+1)
    d.zRef = Z0;
    d.refIter = -1;
    d.power = 1;

    // Fast orbit detection
    d.Z1 = Z0;
    d.hasZ1 = false;
    d.period = 0;

    d.blockedUntil = 0;
}

// Period detection in iteration step i.
// - Parameters:
//   - d: Detector
//   - i: Current iteration
//   - Z: Current Z
//   - C: Mandelbrot: complex point, Julia: Julia point
//   - MP: Compute parameters
//   - result: Result for a point inside the set, if function returns true
// - Returns: true, if the point is inside the set
bool detectPeriod(thread PeriodDetector &d, int i, c64 Z, c64 C, constant MetalComputeParameters *MP,
                  thread MandelbrotResult &result) {
    f64 t1 = f64(MP->t1);

    switch (MP->colorizeInside) {
        case CI_ORBITS: {
            // Ring buffer: search stored values from newest to oldest
            if (i >= d.blockedUntil) {
                int candidate = 0;
                int index = d.orbitHead;
                for (int dist = 1; dist <= d.orbitCount; dist++) {
                    index = index == 0 ? d.orbitCount - 1 : index - 1;
                    if (norm(d.orbits[index] - Z) < t1) {
                        candidate = dist;
                        break;
                    }
                }
                if (candidate > 0) {
                    CycleInfo cycle;
                    if (verifyCycle(Z, C, candidate, MP, cycle)) {
                        result = insideResult(i, Z, cycle, MP);
                        return true;
                    }
                    d.blockedUntil = i + 4 * candidate;     // Failed: don't verify again in every iteration
                }
            }

            // Store Z. Overwrite the oldest value if the buffer is full.
            // If the buffer isn't full, orbitHead == orbitCount.
            d.orbits[d.orbitHead] = Z;
            if (d.orbitCount < d.orbitCapacity) { d.orbitCount++; }
            d.orbitHead++;
            if (d.orbitHead == d.orbitCapacity) { d.orbitHead = 0; }
            return false;
        }

        case CI_BRENT:
        case CI_BRENT_LAMBDA:
        case CI_DISTANCE: {
            // Brent: any period
            if (i >= d.blockedUntil && norm(Z - d.zRef) < t1) {
                int candidate = i - d.refIter;
                CycleInfo cycle;
                if (verifyCycle(Z, C, candidate, MP, cycle)) {
                    result = insideResult(i, Z, cycle, MP);
                    return true;
                }
                d.blockedUntil = i + 4 * candidate;         // Failed: don't verify again in every iteration
            }
            // Renew reference at power-of-2 intervals. Independent of blockedUntil.
            if (i - d.refIter >= d.power) {
                d.zRef = Z;
                d.refIter = i;
                d.power *= 2;
            }
            return false;
        }

        case CI_FAST_ORBITS: {
            // Simplified periodicity check, no verification
            if (d.hasZ1 && norm(Z - d.Z1) < f64(MP->fastOrbitTolerance)) {
                result = {
                    flt2(float(i)),             // smoothIter
                    F2_ZERO,                    // nZ
                    F2_ZERO, F2_ZERO,           // normal
                    flt2(float(d.period)),      // distance = period
                    F2_ZERO,                    // stripeAvg
                    F2_ZERO,                    // filament
                    R_INSIDE
                };
                return true;
            }
            d.period++;
            if (d.period > d.orbitCapacity) {
                d.period = 0;
                d.Z1 = Z;
                d.hasZ1 = true;
            }
            return false;
        }

        default:
            return false;
    }
}

// Period search for points that were not detected until the iteration limit.
// Fallback for slowly converging points near the boundary.
// - Parameters:
//   - Zn: Last Z of the iteration
//   - C: Mandelbrot: complex point, Julia: Julia point
//   - MP: Compute parameters
//   - result: Result for a point inside the set, if function returns true
// - Returns: true, if a cycle was found
bool detectPeriodAfterIteration(c64 Zn, c64 C, constant MetalComputeParameters *MP, thread MandelbrotResult &result) {
    int ci = MP->colorizeInside;
    if (ci != CI_ORBITS && ci != CI_BRENT && ci != CI_BRENT_LAMBDA && ci != CI_DISTANCE) { return false; }

    int maxPeriod = max(1, min(MP->iterations / 10, 512));
    f64 prefilter = f64(4.0f) * f64(MP->t2);        // |f^p(Zn) - Zn| ≈ |λ^p - 1|·|Zn - z*| ≤ 2·|Zn - z*|

    c64 w = Zn;
    for (int p = 1; p <= maxPeriod; p++) {
        w = sqr(w) + C;
        if (!(norm(w - Zn) < prefilter)) { continue; }
        CycleInfo cycle;
        if (verifyCycle(Zn, C, p, MP, cycle)) {
            result = insideResult(MP->iterations, Zn, cycle, MP);
            return true;
        }
    }
    return false;
}
