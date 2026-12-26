import SwiftData
import SwiftUI
import UserNotifications

@main
struct TopsetApp: App {
    private let launch = Launch()

    init() {
        Self.styleTitles()
        UNUserNotificationCenter.current().delegate = ForegroundAlerts.shared
        RestControls.handler = { command in
            switch command {
            case .adjust(let seconds): RestTimer.shared.adjust(by: seconds)
            case .skip: RestTimer.shared.skip()
            }
            await RestTimer.shared.settle()
        }
    }

    /// The large titles, set like the app's own headings.
    private static func styleTitles() {
        let font = UIFont.systemFont(ofSize: 38, weight: .heavy, width: .compressed)
        UINavigationBar.appearance().largeTitleTextAttributes = [
            .font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: font, maximumPointSize: 56),
            .foregroundColor: UIColor(Color.ink),
        ]
    }

    var body: some Scene {
        WindowGroup {
            if let container = launch.container {
                RootView()
                    .modelContainer(container)
                    .environment(launch.library)
            } else {
                // The database is left untouched so it can still be recovered.
                EmptyState("Topset can't open your data", "Nothing was deleted. \(launch.error ?? "")")
            }
        }
    }
}

@MainActor
private final class Launch {
    let library = ExerciseLibrary()
    private(set) var container: ModelContainer?
    private(set) var error: String?

    init() {
        let testing = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        #if DEBUG
        let demo = DemoData.isRequested
        #else
        let demo = false
        #endif
        do {
            let container = testing || demo ? try Persistence.container(inMemory: true) : try Persistence.open()
            if !testing {
                try Catalogue.seed(container.mainContext)
                try StarterTemplates.seed(container.mainContext)
            }
            #if DEBUG
            if demo { DemoData.fill(container.mainContext) }
            #endif
            library.reload(container.mainContext)
            self.container = container
        } catch {
            self.error = error.localizedDescription
        }
    }
}
