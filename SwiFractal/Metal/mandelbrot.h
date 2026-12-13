//
//  mandelbrot.h
//  SwiFractal
//
//  Headerfile for Metal kernel
//
//  Created by Dirk Braner on 03.01.25.
//

#ifndef __MANDELBROT_H
#define __MANDELBROT_H

// Colorize inside flags
// Must match exactly with Swift enum EnumColorizeInside
#define CI_DEFAULT_COLOR 0  // Inside of Mandelbrot set is set to default color
#define CI_ORBITS 1         // Colorize orbits inside Mandelbrot set using full orbit detection
#define CI_BRENT 2          // Brent's period detection
#define CI_BRENT_LAMBDA 3   // Brent's period detection with lambda color assignment
#define CI_FAST_ORBITS 4    // Use fast orbit detection without coloring the interior of Mandelbrot set
#define CI_DISTANCE 5       // Colorize distance inside Mandelbrot set, implies distance calculation

// Iteration parameters
// This struct must match exactly with the Swift struct MetalComputeParameters
struct MetalComputeParameters {
    int32_t iterations;         // Maximum number of iterations
    int32_t bStripes;           // True if stripes must be calculated
    int32_t colorizeInside;     // Colorize mode for interior of Mandelbrot set
    float bailout;              // Bailout radius
    float2 logBailout;          // log(bailout)
    // float2 div_2_logBailout;    // 2 / log(bailout)
    float2 stripes;
    float2 stripeSig;
    float2 logPixel;
    float2 invDistThreshold;
    float2 logMinSize;          // Interior distance: log(min(0.5, image size))
    float2 t1;                  // Period detection: squared tolerance for candidates
    float2 t2;                  // Period verification: squared distance cycle point - Z
    float2 tNewton;             // Newton: squared tolerance of the step
    float2 eps;                 // sqrt(t1), detection distance for smooth convergence
    float2 fastOrbitTolerance;  // Fast orbit detection: squared tolerance
    int32_t orbitLength;        // Orbit buffer length, limited to MAX_ORBIT_LENGTH
    int32_t newtonSteps;        // Newton: maximum number of steps
};

// Maximum orbit buffer length. Must match maximum of orbit length in UI.
// The orbit buffer is private memory of each thread, larger values reduce occupancy.
#define MAX_ORBIT_LENGTH 20

// Result flags
// Must match exactly with Swift struct MandelbrotResultFlags
#define R_CALCULATE 1
#define R_DEFAULT_COLOR 2
#define R_MAX_ITERATIONS 4
#define R_BAILOUT 8
#define R_INSIDE 16
#define R_ERROR 32
#define R_ALLCASES (R_DEFAULT_COLOR | R_MAX_ITERATIONS | R_BAILOUT | R_INSIDE | R_ERROR)

// Iteration results
// This struct must match exactly with the Swift struct MandelbrotResultMtl
struct MandelbrotResult {
    float2 smoothIter;
    float2 nZ;
    float2 normalReal;
    float2 normalImag;
    float2 distance;
    float2 stripeAvg;
    float2 filament;
    int32_t flags;
};

c64 normalize(c64 Z, c64 D);

// Iteration Z² + C for Mandelbrot and Julia sets. Implemented in iteration.metal
MandelbrotResult iterateZ2(c64 Z0, c64 C, c64 D0, bool isJulia, constant MetalComputeParameters *MP);

// Period and orbit detection. Implemented in periods.metal

// Derivatives of f^period at z
struct CycleDerivatives {
    c64 z;
    c64 dz;     // λ
    c64 dc;
    c64 dzz;
    c64 dzc;
};

// Verified cycle
struct CycleInfo {
    int period;
    c64 z;                  // Cycle point
    CycleDerivatives r;     // Derivatives of f^period at z
};

// State of the period detectors. Only the detector matching colorizeInside is used.
struct PeriodDetector {
    // Ring buffer (CI_ORBITS)
    c64 orbits[MAX_ORBIT_LENGTH];
    int orbitCount;         // Number of stored values
    int orbitHead;          // Next write position
    int orbitCapacity;      // Buffer length, MP->orbitLength limited to MAX_ORBIT_LENGTH
    
    // Brent (CI_BRENT, CI_BRENT_LAMBDA, CI_DISTANCE)
    c64 zRef;
    int refIter;
    int power;
    
    // Fast orbit detection (CI_FAST_ORBITS)
    c64 Z1;
    bool hasZ1;
    int period;
    
    // Don't verify candidates before this iteration
    int blockedUntil;
};

void initPeriodDetector(thread PeriodDetector &d, c64 Z0, constant MetalComputeParameters *MP);
bool detectPeriod(thread PeriodDetector &d, int i, c64 Z, c64 C, constant MetalComputeParameters *MP,
                  thread MandelbrotResult &result);
bool detectPeriodAfterIteration(c64 Zn, c64 C, constant MetalComputeParameters *MP, thread MandelbrotResult &result);

// Exact scaling of a f64 value with 2^k. Implemented in mandelbrot.metal.
f64 inline scale2(f64 a, float s) { return f64(float2(a.v.x * s, a.v.y * s)); }
c64 inline scale2(c64 a, float s) { return c64(scale2(a.real(), s), scale2(a.imaginary(), s)); }


#endif

