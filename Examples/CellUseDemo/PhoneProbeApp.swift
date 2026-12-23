import PhoneProbeCore
import SwiftUI
import UIKit

@main
struct PhoneProbeApp: App {
    init() {
        SessionActivity.clearPreviousSessions()
        ContinuedWork.shared.prepareConfiguration()
        SkydiveCommandCenter.shared.install()
    }
    var body: some Scene {
        WindowGroup { GlideHome() }
    }
}
