import SwiftUI
import WidgetKit
import SkyAwayKit

@main
struct SkyAwayWidgetBundle: WidgetBundle {
    var body: some Widget {
        PlaceWidget()
        if #available(iOS 18.0, *) {
            PlaceControl()
        }
    }
}
