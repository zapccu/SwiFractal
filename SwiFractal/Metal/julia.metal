//
//  julia.metal
//  SwiFractal
//
//  Created by Dirk Braner on 04.11.26.
//


#include <metal_stdlib>
#include <c64.h>
#include "mandelbrot.h"

using namespace metal;


// Kernel function for Julia calculation
// - Parameters:
//   - C: Array with complex coordinates
//   - J: Julia point
//   - MP: Compute parameters
//   - resultArray: Array with calculation results
kernel void julia(device const float4 *C,
                  constant float4 &J,
                  constant MetalComputeParameters *MP,
                  device MandelbrotResult *resultArray,
                  uint   index [[ thread_position_in_grid ]])
{
    c64 j = c64(J);
    
    // Result array contains a MandelbrotResultMtl element for each point in array C
    resultArray[index] = iterateZ2(c64(C[index]), j, c64(1.0f), true, MP);
}


