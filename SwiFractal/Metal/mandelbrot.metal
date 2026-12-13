//
//  mandelbrot.metal
//  SwiFractal
//
//  Mandelbrot kernel. The iteration is implemented in iteration.metal
//

#include <metal_stdlib>
#include <c64.h>
#include "mandelbrot.h"

using namespace metal;


// Kernel function for Mandelbrot calculation
// - Parameters:
//   - C: Array with complex coordinates
//   - MP: Compute parameters
//   - resultArray: Array with calculation results
kernel void mandelbrot(device const float4 *C,
                       constant MetalComputeParameters *MP,
                       device MandelbrotResult *resultArray,
                       uint   index [[ thread_position_in_grid ]])
{
    // Result array contains a MandelbrotResultMtl element for each point in array C
    resultArray[index] = iterateZ2(c64(), c64(C[index]), c64(), false, MP);
}


