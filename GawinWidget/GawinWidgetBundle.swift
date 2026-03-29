import SwiftUI
import WidgetKit

@main
struct GawinWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        UpcomingWidget()
        LockScreenWidget()
    }
}
