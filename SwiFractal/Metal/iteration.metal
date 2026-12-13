//
//  iteration.metal
//  SwiFractal
//
//  Iteration Z² + C with derivative, used by the Mandelbrot and the Julia kernel
//

#include <metal_stdlib>
#include <c64.h>
#include "mandelbrot.h"

using namespace metal;


// Calculate normal.
// - Parameters:
//   - Z: Z value
//   - D: Derivation of Z
// - Returns: Normal as c64 value
c64 normalize(c64 Z, c64 D) {
    c64 u = Z / D;
    f64 len = abs(u);
    return len > 0.0 ? (u / len) : c64(0.0);
}

// Iteration Z² + C for Mandelbrot and Julia sets
// - Parameters:
//   - Z0: Start value of Z. Mandelbrot: 0, Julia: complex point
//   - C: Constant. Mandelbrot: complex point, Julia: Julia point
//   - D0: Start value of the derivative. Mandelbrot: 0 (dZ/dC), Julia: 1 (dZ/dZ0)
//   - isJulia: Julia set: derivative without +1
//   - MP: Compute parameters
// - Returns: Mandelbrot result
MandelbrotResult iterateZ2(c64 Z0, c64 C, c64 D0, bool isJulia, constant MetalComputeParameters *MP) {

    f64 stripeAvg = 0.0;        // Stripe average value
    f64 stripet = 0.0;          // Current stripe value

    c64 Z = Z0;                 // Start of iteration
    c64 D = D0;                 // 1st derivation of Z
    f64 nZ = 0.0;               // Squared norm of Z

    // Period / orbit detection for the inside of the set
    PeriodDetector detector;
    initPeriodDetector(detector, Z, MP);
    
    // Convert Float2 values to f64
    f64 logPixel = f64(MP->logPixel);
    f64 invDistThreshold = f64(MP->invDistThreshold);
    f64 logBailout = f64(MP->logBailout);
    f64 stripes = f64(MP->stripes);
    f64 stripeSig = f64(MP->stripeSig);

    float dExp = 0.0f;              // Exponent of D. D' = D * 2^dExp
    const float DLIM = 0x1p60f;     // |D| < 2^60 → norm(D) < 2^120, no overflow

    int i;

    for(i=0; i<=MP->iterations; i++) {
        // Derivation D of Z
        // Mandelbrot: D = (Z + Z) * D + 1, Julia: D = (Z + Z) * D
        D = (Z + Z) * D;
        if (!isJulia) {
            D = D + f64(exp2(-dExp));   // +1 in scaled system; becomes 0 with very large dExp
        }
        float dm = max(abs(D.real().v.x), abs(D.imaginary().v.x));
        if (dm > DLIM) {
            D = scale2(D, 0x1p-60f);
            dExp += 60.0f;
        }
        
        // Iteration formula
        Z = sqr(Z) + C;
        
        if (MP->bStripes) {
            stripet = (sin(stripes * atan2(Z.imaginary(), Z.real())) + 1.0) * 0.5;
        }
        
        nZ = norm(Z);
        
        if (flt(nZ) > MP->bailout) {
            f64 logAbsZ = log(nZ) * 0.5;
            
            // Calculate smooth iteration value for smooth coloring
            //
            // This value must be added to the iteration count.
            // logRatio = 2 * log(aZ) / log(bailout)
            // smoothIter = -log(logRatio) * _NC.RLOG2
            f64 smoothIter = -log(logAbsZ / logBailout) * F64_1_LOG2;
      
            // Normalize, exterior distance, filaments
            f64 dLength = abs(D);
            f64 logPixelDist = f64(FLT_MAX);
            f64 filamentStrength = 0.0;
            c64 normal = 0.0;
            if (dLength > 0.0) {
                // Normalize
                normal = normalize(Z, D);
                
                // Calculate exterior distance
                // distance = (absZ * logAbsZ * 2) / |D|, calculated in RT to avoid over-/underflow
                // - Logarithm must be calculated with arbitrary precision
                // - MandelbrotResult supports only Double values
                // - We need the logarithm of the distance for color mapping
                // D is stored scaled (D_true = D * 2^dExp), so the distance is calculated in log space
                f64 logAbsD = log(dLength) + f64(dExp) * F64_LOG2;    // log|D_true|
                // log(distance) = log(|Z| * log|Z| * 2) - log|D_true|
                f64 logDist = log(sqrt(nZ) * logAbsZ * 2.0) - logAbsD;
                logPixelDist = logDist - logPixel;

                // Calculate filament: dimensionless ratio in RT, the rest in Double
                // ratio = distance * invDistThreshold, in log space (underflow protection)
                f64 logRatio = logDist + log(invDistThreshold);
                f64 ratio = (flt(logRatio) < -80.0f) ? f64(0.0) : exp(logRatio);
                f64 t = min(max(1.5 - ratio, 0.0), 1.0);      // 1 for ratio <= 0.5, 0 for ratio >= 1.5
                filamentStrength = t * t * (3.0 - 2.0 * t);
            }

            // Calculate stripes
            if (MP->bStripes) {
                f64 frac = max(min(smoothIter, 1.0), 0.0);

                // Exponential moving average
                // stripeAvg = stripeAvg * (1.0 + smoothIter * (P.MP.stripeSig - 1.0))
                //             + stripet * smoothIter * (1.0 - P.MP.stripeSig)
                stripeAvg = (stripeAvg * (1.0 + frac * (stripeSig-1.0)) + stripet * frac * (1.0 - stripeSig));

                // BIAS correction
                // stripeAvg = stripeAvg /
                //             (1 - pow(P.colorParameters.stripeSig, Double(i))
                //             * (1 + smoothIter * (P.colorParameters.stripeSig - 1)))
                stripeAvg = stripeAvg / (1.0 - pow(stripeSig, f64(i)) * (1.0 + frac * (stripeSig - 1.0)));
            }

            smoothIter += float(i);
            
            // Check for Inf values in the results.
            // If any of the values are not finite, return flag = R_ERROR (red color on CPU side)
            if (!isfinite(nZ.v.x) || !isfinite(dLength.v.x) || !isfinite(normal.real().v.x)) {
                return { smoothIter.v, F2_ZERO, F2_ZERO, F2_ZERO, F2_ZERO, F2_ZERO, F2_ZERO, R_ERROR };
            }
            
            return {
                smoothIter.v,                           // smoothIter
                nZ.v,                                   // norm of last Z
                normal.real().v, normal.imaginary().v,  // normal.real, normal imaginary
                logPixelDist.v,                         // logarithm of distance
                stripeAvg.v,                            // stripe average value
                filamentStrength.v,                     // filament
                R_BAILOUT                               // flag
            };
        }
        
        // Period detection for the inside of the set
        if (MP->colorizeInside != CI_DEFAULT_COLOR) {
            MandelbrotResult inside;
            if (detectPeriod(detector, i, Z, C, MP, inside)) {
                return inside;
            }
        }
        
        if (MP->bStripes) {
            // Exponential moving average of stripe value, weight stripeSig on the previous average.
            // Same as expMovAvg(previousAvg:smooth:newValue:) in Statistics.swift
            stripeAvg = stripeAvg * stripeSig + stripet * (1 - stripeSig);
        }

    }
    
    // Iteration limit reached without bailout and without detected cycle.
    // Fallback for slowly converging points near the boundary.
    MandelbrotResult inside;
    if (detectPeriodAfterIteration(Z, C, MP, inside)) {
        return inside;
    }
    
    return {
        flt2(i),            // smoothIter
        F2_ZERO,            // norm of last Z
        F2_ZERO, F2_ZERO,   // normal.real, normal.imag
        F2_ZERO,            // distance
        F2_ZERO,            // stripeAvg
        F2_ZERO,            // filament
        R_MAX_ITERATIONS    // flag
    };
}
