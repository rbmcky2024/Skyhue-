//
//  SkyhueWidgetBundle.swift
//  SkyhueWidget
//
//  Created by Robbie Bulus on 10/31/26.
//

import WidgetKit
import SwiftUI

@main
struct SkyhueWidgetBundle: WidgetBundle {
    var body: some Widget {
        SkyhueWidget()
        NextHourWidget()
    }
}
