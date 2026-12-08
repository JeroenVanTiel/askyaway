import SwiftUI
import WidgetKit
import MeanwhileKit

@main
struct MeanwhileWidgetBundle: WidgetBundle {
    var body: some Widget {
        PlaceWidget()
        if #available(iOS 18.0, *) {
            PlaceControl()
        }
    }
}
