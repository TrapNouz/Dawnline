import Foundation
import Testing
@testable import DawnlineCore

@Suite struct IconCatalogTests {
    @Test func hasMoreThanThreeHundredDifferentIcons() {
        let symbols = IconCatalog.all.map(\.symbol)
        #expect(symbols.count > 300)
        #expect(Set(symbols).count == symbols.count)
        #expect(Set(IconCatalog.all.map(\.label)).count == symbols.count, "two icons share a name")
    }

    @Test(arguments: [
        ("clean my clothes", "washer.fill"), ("Clean my clothes!", "washer.fill"), ("do the laundry", "washer.fill"),
        ("dry the clothes", "dryer.fill"), ("fold clothes", "tshirt.fill"), ("get dressed", "tshirt.fill"),
        ("iron my shirt", "hanger"), ("wash the dishes", "dishwasher.fill"), ("doing dishes", "dishwasher.fill"),
        ("brush my teeth", "mouth.fill"), ("brushing teeth", "mouth.fill"), ("brush my hair", "comb.fill"),
        ("take a shower", "shower.fill"), ("take a bath", "bathtub.fill"), ("wash my face", "sink.fill"),
        ("wash the car", "car.fill"), ("shave", "mustache.fill"), ("clean my room", "bubbles.and.sparkles.fill"),
        ("make my bed", "bed.double.fill"), ("vacuum the living room", "robotic.vacuum.fill"),
        ("take out the trash", "trash.fill"), ("clean the toilet", "toilet.fill"), ("clean the fridge", "refrigerator.fill"),
        ("fix the sink", "wrench.adjustable.fill"), ("drink water", "drop.fill"), ("drink coffee", "cup.and.saucer.fill"),
        ("make tea", "mug.fill"), ("eat breakfast", "fork.knife"), ("cook dinner", "frying.pan.fill"),
        ("eat an apple", "carrot.fill"), ("go for a run", "figure.run"), ("walk", "figure.walk"),
        ("walk the dog", "dog.fill"), ("feed the cat", "cat.fill"), ("lift weights", "dumbbell.fill"),
        ("go to the gym", "dumbbell.fill"), ("do some yoga", "figure.yoga"), ("stretching", "figure.flexibility"),
        ("play basketball", "basketball.fill"), ("go swimming", "figure.pool.swim"), ("meditate", "figure.mind.and.body"),
        ("take my vitamins", "pills.fill"), ("take medicine", "pills.fill"), ("doctor appointment", "stethoscope"),
        ("call mom", "phone.fill"), ("Mom's birthday", "birthday.cake.fill"), ("text my friend", "message.fill"),
        ("send an email", "envelope.fill"), ("read a book", "book.fill"), ("do my homework", "pencil.and.ruler.fill"),
        ("study for the exam", "graduationcap.fill"), ("write in my journal", "book.closed.fill"),
        ("team meeting", "person.3.fill"), ("go to work", "briefcase.fill"), ("buy groceries", "cart.fill"),
        ("pay the bills", "banknote.fill"), ("return the package", "shippingbox.fill"), ("water the plants", "leaf.fill"),
        ("mow the lawn", "tree.fill"), ("catch the bus", "bus.fill"), ("book a flight", "airplane"),
        ("fill up gas", "fuelpump.fill"), ("pack my backpack", "backpack.fill"), ("practice guitar", "guitars.fill"),
        ("play video games", "gamecontroller.fill"), ("watch a movie", "movieclapper.fill"), ("take photos", "camera.fill"),
        ("listen to music", "music.note"), ("charge my phone", "powerplug.fill"), ("go to sleep", "moon.zzz.fill"),
        ("take a nap", "moon.zzz.fill"), ("feed the baby", "stroller.fill"), ("put on sunscreen", "sun.max.fill"),
        ("back up my computer", "externaldrive.fill"), ("go to church", "building.columns.fill"), ("pray", "hands.and.sparkles.fill")
    ])
    func iconMatchesTheWords(text: String, symbol: String) {
        #expect(IconCatalog.match(text) == symbol)
    }

    @Test func wordsItDoesNotKnowGiveNothing() {
        #expect(IconCatalog.match("") == nil)
        #expect(IconCatalog.match("   ") == nil)
        #expect(IconCatalog.match("xqzt blorp") == nil)
    }

    @Test func everyIconCanBeFoundByItsOwnName() {
        let lost = IconCatalog.all.filter { icon in !IconCatalog.search(icon.label).contains { $0.symbol == icon.symbol } }
        #expect(lost.map(\.symbol).isEmpty)
    }

    @Test func searchWorksWhileTyping() {
        #expect(IconCatalog.search("lau").contains { $0.symbol == "washer.fill" })
        #expect(IconCatalog.search("DOG").first?.symbol == "dog.fill")
        #expect(IconCatalog.search("xqzt").isEmpty)
        #expect(IconCatalog.search(" ").count == IconCatalog.all.count)
    }

    @Test func suggestionsStartWithTheBestMatch() {
        let found = IconCatalog.suggestions(for: "clean my clothes", limit: 5)
        #expect(found.first == "washer.fill")
        #expect(found.contains("tshirt.fill"))
        #expect(found.count <= 5)
        #expect(Set(found).count == found.count)
    }
}

@Suite struct PresetTests {
    @Test func everyPresetIsReadyToUse() {
        #expect(RoutinePreset.all.count >= 8)
        #expect(Set(RoutinePreset.all.map(\.id)).count == RoutinePreset.all.count)
        for preset in RoutinePreset.all {
            #expect(preset.steps.count >= 3)
            for step in preset.steps { #expect(IconCatalog.match(step.name) != nil, "no icon for \(step.name)") }
            #expect(preset.minutes == preset.makeTasks().reduce(0) { $0 + $1.minutes })
        }
    }

    @Test func aPresetCanBeAddedTwice() {
        var data = AppData()
        let preset = RoutinePreset.all[0]
        data.add(preset, replacing: false)
        data.add(preset, replacing: false)
        #expect(data.tasks.count == preset.steps.count * 2)
        #expect(Set(data.tasks.map(\.id)).count == data.tasks.count)
        data.add(RoutinePreset.all[1], replacing: true)
        #expect(data.tasks.map(\.name) == RoutinePreset.all[1].steps.map(\.name))
    }

    @Test func nothingIsForcedOnANewPerson() {
        let data = AppData()
        #expect(data.tasks.isEmpty)
        #expect(!data.suggestsPresets)
    }

    /// Files saved by the first build have no preset setting.
    @Test func opensAFileFromTheFirstBuild() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("dawnline-\(UUID().uuidString).json")
        let old = #"{"lists":[],"morning":{"minutes":420,"reminds":true},"tasks":[{"id":"6F1D1B7E-6A0C-4A53-9E43-0C7D0C1B7E11","kind":{"timed":{}},"minutes":5,"name":"Stretch","symbol":"figure.flexibility","weekdays":[1,2]}],"todos":[],"version":1,"water":{"2026-12-23":500}}"#
        try Data(old.utf8).write(to: url)
        let data = try #require(try DataFile(url: url).load())
        #expect(data.tasks.map(\.name) == ["Stretch"])
        #expect(data.morning.reminds)
        #expect(data.water["2026-12-23"] == 500)
        #expect(!data.suggestsPresets)
    }
}
