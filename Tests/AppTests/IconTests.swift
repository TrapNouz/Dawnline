import Testing
import UIKit
import DawnlineCore
@testable import Dawnline

@MainActor
@Suite struct IconTests {
    /// A misspelled symbol name shows as an empty badge, so every one has to exist.
    @Test func everyIconExists() {
        let used = ["sun.horizon.fill", "plus", "minus", "checkmark", "xmark", "gearshape.fill", "chevron.right", "chevron.down", "minus.circle.fill", "ellipsis", "pencil", "trash", "arrow.up", "arrow.down",
                    "folder.badge.minus", "arrow.uturn.backward", "link", "slider.horizontal.3", "person.fill", "chevron.left", "line.3.horizontal.decrease", "bell", "folder", "calendar", "checkmark.circle", "eye.slash", "arrow.down", "pause.fill", "play.fill", "square.and.arrow.up", "questionmark", "lock.fill", "hourglass", "forward.end.fill", "flame.fill", "sunrise.fill", "drop.fill", "checklist", "tray", "tag", Pack.symbol] + WakeWay.allCases.map(\.symbol)
        let defaults = [TodoItem(title: "").symbol, TodoList(name: "").symbol, TodoFolder(name: "").symbol]
        let missing = (IconCatalog.all.map(\.symbol) + RoutinePreset.all.map(\.symbol) + used + defaults).filter { UIImage(systemName: $0) == nil }
        #expect(missing.isEmpty)
    }

    /// The names have to match what is in the app, or choosing one fails.
    @Test func everyAppIconIsThere() throws {
        let icons = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
        let others = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
        #expect(Set(others.keys) == Set(AppIcon.allCases.compactMap(\.alternateName)))
        #expect(AppIcon.allCases.allSatisfy { UIImage(named: $0.preview) != nil })
        #expect(UIApplication.shared.supportsAlternateIcons)
        #expect(AppIcon.main + AppIcon.more == AppIcon.allCases && AppIcon.main.first?.alternateName == nil)
    }

    /// Every way to notice that someone is up says how to set it up, and ends with one of the app's own actions.
    @Test func everyWayToGetUpIsExplained() {
        #expect(WakeWay.possible.first == .steps, "iOS 27 lets an action wait for steps")
        #expect(WakeWay.allCases.allSatisfy { $0.guide.count == 4 })
        #expect(DawnlineShortcuts.appShortcuts.count == 2)
        #expect(FirstSteps.usualHours == 3 && FirstSteps.hours == 1...8, "the action has these numbers written out")
    }

    @Test func popularIconsAreInTheLibrary() {
        let library = Set(IconCatalog.all.map(\.symbol))
        #expect(Icons.popular.filter { !library.contains($0) }.isEmpty)
        #expect(Set(Icons.popular).count == Icons.popular.count)
    }

    @Test func aHandPickedIconStaysWhenTheNameChanges() {
        var icon = AutoIcon(symbol: nil, name: "", fallback: "sun.max.fill")
        #expect(icon.symbol == "sun.max.fill")
        icon.update(name: "clean my clothes", fallback: "sun.max.fill")
        #expect(icon.symbol == "washer.fill")
        icon.pick("star.fill")
        icon.update(name: "walk the dog", fallback: "sun.max.fill")
        #expect(icon.symbol == "star.fill")
        var saved = AutoIcon(symbol: "star.fill", name: "walk the dog", fallback: "sun.max.fill")
        saved.update(name: "walk the cat", fallback: "sun.max.fill")
        #expect(saved.symbol == "star.fill")
    }
}
