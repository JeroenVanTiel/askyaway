import SwiftUI
import WidgetKit
import MeanwhileKit

@main
struct MeanwhileWidgetBundle: WidgetBundle {
    var body: some Widget {
        ShellWidget()
    }
}

/// Placeholder widget (S15) so the extension builds and installs. S10 replaces it.
struct ShellWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "app.meanwhile.shell", provider: ShellProvider()) { _ in
            Text(verbatim: "Meanwhile")
                .containerBackground(.black, for: .widget)
        }
        .supportedFamilies([.systemSmall])
    }
}

struct ShellEntry: TimelineEntry {
    let date: Date
}

struct ShellProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShellEntry { ShellEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (ShellEntry) -> Void) {
        completion(ShellEntry(date: Date()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ShellEntry>) -> Void) {
        completion(Timeline(entries: [ShellEntry(date: Date())], policy: .never))
    }
}
