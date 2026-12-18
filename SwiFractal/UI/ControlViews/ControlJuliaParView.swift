//
//  ControlJuliaParamtersView.swift
//  SwiFractal
//
//  Created by Dirk Braner on 04.08.26.
//

import SwiftUI


//
// Julia set specific parameters
//
struct JuliaParView<RT: PreciseFloatingPoint>: View {
    
    var fractal: Julia<RT>
        
    var body: some View {
        //
        // Julia point
        //
        VStack(alignment: .leading) {
            GroupBox(label: Text("Juliaset point").foregroundStyle(.blue).font(.headline)) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                    GridRow {
                        LabeledInputField("Real", Bindable(fractal).FP.strCPointX, width: 170)
                    }
                    GridRow {
                        LabeledInputField("Imag", Bindable(fractal).FP.strCPointY, width: 170)
                    }
                }.padding(.horizontal, 5)
            }.padding([.top], 10)
        }
    }
    
}

