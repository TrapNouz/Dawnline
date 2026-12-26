import Foundation

/// One icon and the words that lead to it. The first phrase is also its name.
public struct CatalogIcon: Identifiable, Hashable, Sendable {
    public let symbol: String
    public let label: String
    let words: [String]
    let phrases: [Phrase]

    struct Phrase: Hashable, Sendable {
        let words: [String]
        /// The words cut to their roots.
        let stems: [String]
        let score: Int
    }

    public var id: String { symbol }
}

public struct IconCategory: Identifiable, Sendable {
    public let name: String
    public let icons: [CatalogIcon]
    public var id: String { name }
}

/// Every icon a task or to-do can have, and the rules that pick one from its name.
public enum IconCatalog {
    public static let categories: [IconCategory] = iconLibrary.map { section in
        IconCategory(name: section.name, icons: section.lines.split(separator: "\n").map(icon))
    }
    public static let all: [CatalogIcon] = categories.flatMap(\.icons)
    private static let labels = Dictionary(all.map { ($0.symbol, $0.label) }, uniquingKeysWith: { first, _ in first })

    /// Reads the whole list, which takes a moment the first time. Called ahead, so that no page has to wait for it.
    public static func prepare() { _ = (match("water"), label("drop.fill")) }

    /// What VoiceOver reads for an icon.
    public static func label(_ symbol: String) -> String { labels[symbol] ?? symbol.replacingOccurrences(of: ".", with: " ") }

    /// The icon that fits the words best, or nil when none does.
    public static func match(_ text: String) -> String? { ranked(tokens(text)).first }

    /// Icons that fit the words, best first. A whole phrase ("clean clothes") beats a single word ("clothes"),
    /// a telling word beats a common one ("clean"), then the word that comes first wins,
    /// and then the exact word: "win" is a trophy, though it shares its root with "wine".
    public static func suggestions(for text: String, limit: Int) -> [String] { Array(ranked(tokens(text)).prefix(limit)) }

    private struct Hit {
        let order: Int
        let score: Int
        let position: Int
        let exact: Int

        func beats(_ other: Hit) -> Bool {
            if score != other.score { return score > other.score }
            if position != other.position { return position < other.position }
            if exact != other.exact { return exact > other.exact }
            return order < other.order
        }
    }

    private static func ranked(_ typed: [String]) -> [String] {
        var position: [String: Int] = [:]
        for (index, word) in typed.map(stem).enumerated() where position[word] == nil { position[word] = index }
        let spelled = Set(typed)

        var best: [Int: Hit] = [:]
        for word in position.keys {
            for entry in index[word] ?? [] {
                let places = entry.phrase.stems.compactMap { position[$0] }
                guard places.count == entry.phrase.stems.count, let first = places.min() else { continue }
                let hit = Hit(order: entry.order, score: entry.phrase.score, position: first, exact: entry.phrase.words.count { spelled.contains($0) })
                if best[entry.order].map(hit.beats) ?? true { best[entry.order] = hit }
            }
        }
        return best.values.sorted { $0.beats($1) }.map { all[$0.order].symbol }
    }

    /// Every phrase by its first word, so only those that can fit are looked at.
    private static let index: [String: [(order: Int, phrase: CatalogIcon.Phrase)]] = {
        var index: [String: [(order: Int, phrase: CatalogIcon.Phrase)]] = [:]
        for (order, icon) in all.enumerated() {
            for phrase in icon.phrases { if let first = phrase.stems.first { index[first, default: []].append((order, phrase)) } }
        }
        return index
    }()

    /// For the search field: every typed word has to begin one of the icon's words.
    public static func search(_ query: String) -> [CatalogIcon] {
        let typed = tokens(query)
        guard !typed.isEmpty else { return all }
        let hits = all.filter { icon in typed.allSatisfy { part in icon.words.contains { $0.hasPrefix(part) } } }
        let exact = typed.joined(separator: " ")
        return hits.filter { $0.label == exact } + hits.filter { $0.label != exact }
    }

    // MARK: Words

    private static func icon(_ line: Substring) -> CatalogIcon {
        let parts = line.split(separator: "|", maxSplits: 1)
        let phrases = parts[1].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        return CatalogIcon(symbol: parts[0].trimmingCharacters(in: .whitespaces), label: phrases[0],
                           words: phrases.flatMap(tokens), phrases: phrases.map(tokens).map { words in
            let stems = words.map(stem)
            return CatalogIcon.Phrase(words: words, stems: stems, score: stems.reduce(0) { $0 + weight($1) } + (stems.count > 1 ? 1 : 0))
        })
    }

    static func tokens(_ text: String) -> [String] {
        text.lowercased().replacingOccurrences(of: "’", with: "'").replacingOccurrences(of: "'s", with: "")
            .split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// Cuts a word to its root, so "brushing", "brushes" and "brush" are the same. Only has to agree with itself.
    static func stem(_ word: String) -> String {
        var w = word
        if w.count > 4, w.hasSuffix("ies") { w = String(w.dropLast(3)) + "y" }
        else if w.count > 4, ["ses", "xes", "zes", "ches", "shes"].contains(where: w.hasSuffix) { w = String(w.dropLast(2)) }
        else if w.count > 3, w.hasSuffix("s"), !w.hasSuffix("ss") { w = String(w.dropLast()) }
        if w.count > 5, w.hasSuffix("ing") { w = String(w.dropLast(3)) }
        else if w.count > 4, w.hasSuffix("ed") { w = String(w.dropLast(2)) }
        if w.count > 3, w.hasSuffix("e") { w = String(w.dropLast()) }
        if w.count > 2, w.last == w.dropLast().last { w = String(w.dropLast()) }
        if w.count > 2, w.hasSuffix("y") { w = String(w.dropLast()) + "i" }
        return w
    }

    private static func weight(_ word: String) -> Int { common.contains(word) ? 1 : people.contains(word) ? 2 : 3 }

    /// Words that say little on their own.
    private static let common = Set(["clean", "make", "get", "go", "take", "do", "new", "put", "buy", "check", "my", "start", "finish", "prepare",
                                     "prep", "pick", "work", "home", "house", "time", "day", "morning", "evening", "night", "today", "tomorrow",
                                     "good", "set", "up", "out", "on", "in", "off", "practice", "play", "watch", "change", "fill", "open", "close", "turn",
                                     "eat", "drink", "class", "living", "team", "wash", "room", "book", "plan", "learn", "send", "fix", "feed", "more"].map(stem))
    private static let people = Set(["mom", "mum", "mother", "dad", "father", "friend", "baby", "kid", "child", "family", "brother", "sister", "son",
                                     "daughter", "wife", "husband", "boss", "grandma", "grandpa", "parent", "partner"].map(stem))
}

/// "symbol | name, phrase, phrase". One line per icon.
private let iconLibrary: [(name: String, lines: String)] = [
    ("Body and care", """
    shower.fill | shower, take shower
    bathtub.fill | bath, bathtub, bathe, take bath, soak, bubble bath
    shower.handheld.fill | rinse, wash hair, shampoo, conditioner
    sink.fill | wash face, sink, skincare, skin care, skin, face, cleanser, wash hands, wash up
    mouth.fill | teeth, brush teeth, tooth, toothbrush, toothpaste, floss, mouthwash, dentist, orthodontist, braces, lips, lipstick, lip balm, smile, mouth
    comb.fill | hair, comb, brush hair, hairbrush, haircut, hairdresser, barber, salon, style hair, braid
    mustache.fill | shave, beard, mustache, razor, trim beard
    hands.sparkles.fill | hand cream, lotion, moisturizer, moisturise, moisturize, sanitizer, clean hands
    hand.raised.fingers.spread.fill | nails, manicure, nail polish, cut nails, trim nails, fingers
    paintbrush.pointed.fill | makeup, make up, mascara, foundation, eyeliner, nail art, eyeshadow, contour
    eye.fill | eye, eyes, eye drops, eye exam, optician, look, eye test, eye doctor, new lenses
    eyeglasses | glasses, eyeglasses, contacts, contact lenses, reading glasses
    ear.fill | ears, ear, clean ears, listen
    nose.fill | nose, blow nose, smell, perfume, cologne, deodorant
    eyebrow | eyebrow, eyebrows, pluck eyebrows
    toilet.fill | toilet, bathroom, clean toilet, clean bathroom, pee, restroom
    scalemass.fill | weigh, scale, weight, weigh myself, weigh in, weigh food, kitchen scale, measure ingredients
    tshirt.fill | clothes, get dressed, dressed, dress up, shirt, tshirt, outfit, wear, fold clothes, fold laundry, choose clothes, change clothes, put away clothes
    jacket.fill | jacket, hoodie, sweater, put on jacket
    coat.fill | coat, winter coat, raincoat
    hanger | iron, ironing, iron shirt, iron clothes, hang clothes, hanger, closet, wardrobe, dry cleaning, dry cleaner
    shoe.fill | shoe, sneaker, trainers, new shoes, boots
    shoe.2.fill | shoes, put on shoes, clean shoes, polish shoes, shoelaces
    hat.cap.fill | cap, baseball cap
    hat.widebrim.fill | hat, sun hat, cowboy
    sunglasses.fill | sunglasses, shades
    facemask.fill | mask, facemask, face mask, sheet mask
    figure.stand.dress | wear dress, gown, skirt, try on dress
    figure.stand | posture, stand up, stand straight, fix posture
    figure.seated.side | sit up straight, desk posture
    figure.arms.open | hug, body scan, open arms, stretch arms
    eyes | eye contact, rest eyes, look around, keep an eye on
    eye.half.closed.fill | eye cream, dry eyes, eye strain, eye mask
    eyedropper.full | serum, dropper, retinol, toner
    drop.halffull | oil hair, face oil, beard oil, essential oil
    shoeprints.fill | feet, pedicure, foot care, foot cream, footprints
    shower.sidejet.fill | body wash, shower gel, exfoliate, body scrub
    hand.palm.facing.fill | palm, henna, hand massage
    hearingaid.ear | hearing aid, clean hearing aid
    ear.and.waveform | hearing, hearing test, earwax
    face.dashed.fill | face cream, acne, pimple, pores
    lanyardcard.fill | badge, name tag, lanyard, wear badge
    mirror.side.right | mirror, clean mirror, look in mirror
    figure | body, body care, whole body, body lotion
    figure.child | kid bath, dress kids, get kids ready, toddler, kindergarten, preschool, potty training, nephew, niece
    person.crop.artframe | portrait, passport photo, headshot
    person.bust.fill | shoulders, neck, neck stretch, massage, massage neck
    heart.text.square.fill | self care list, health record, health app
    light.beacon.min.fill | red light therapy, led mask
    wand.and.rays | blow dry, blow dry hair, straighten hair, curl hair, hair dryer
    sun.min.fill | after sun, aloe vera, vitamin d
    """),
    ("Home and cleaning", """
    bed.double.fill | bed, make bed, bedroom, bedsheets, sheets, change sheets, pillow, hotel, mattress, blanket, guest room, guest bed, air mattress
    washer.fill | laundry, wash clothes, clean clothes, washing machine, do laundry, start laundry, wash laundry, wash towels, wash sheets, dirty clothes, washer, clean washer, descale, laundry room, laundry day
    dryer.fill | dryer, dry clothes, dry laundry, tumble dry, lint, clean lint filter, drying rack
    dishwasher.fill | dishes, wash dishes, clean dishes, dishwasher, do dishes, load dishwasher, empty dishwasher, plates, clean plates, dishwasher salt, clean dishwasher, rinse aid
    bubbles.and.sparkles.fill | clean, cleaning, wash, soap, scrub, clean room, clean house, clean kitchen, mop, wipe, wipe counters, disinfect, bubbles, dust, sweep, broom, chores
    sparkles | tidy, tidy up, declutter, organize, organise, shine, polish, sparkle, magic, neat
    robotic.vacuum.fill | vacuum, hoover, vacuuming, clean floor, carpet, rug
    trash.fill | trash, garbage, rubbish, bin, take out trash, throw away, waste, junk, trash day, bin day, garbage day, empty bins, trash bags
    arrow.3.trianglepath | recycle, recycling, reuse, compost
    house.fill | home, house, housework, rent, mortgage, go home, move house, apartment, home owner, mortgage payment, home insurance
    house.lodge.fill | cabin, lodge, cottage, chalet
    sofa.fill | sofa, couch, living room, furniture, relax on couch, upholstery, clean sofa, cushions, throw pillows
    chair.fill | chair, sit, sit down, dining chair
    chair.lounge.fill | lounge, lounge chair, chill, relax, deckchair
    table.furniture.fill | table, set table, dining table, desk, tidy desk, clean desk, clean table
    lamp.desk.fill | desk lamp, lamp, late work
    lamp.floor.fill | floor lamp, lights, turn off lights
    lightbulb.fill | light, light bulb, lightbulb, idea, brainstorm, ideas, think, electricity bill, electricity, new idea, invention, side project, startup
    fireplace.fill | fireplace, firewood, chimney, cozy, ash, clean ashes, chimney sweep
    window.casement | window, open window, windows, clean windows, fresh air
    curtains.closed | curtain, curtains, open curtains, blinds
    door.left.hand.open | door, leave, leave house, front door, go out, close door
    door.garage.closed | garage, garage door, clean garage
    key.fill | key, keys, unlock, password, passwords, spare key
    lock.fill | lock, lock door, lock up, security, safe, locked in, lock phone, app limits, lock screen
    refrigerator.fill | fridge, refrigerator, clean fridge, freezer, defrost, leftovers, expired food, clean out fridge, fridge inventory, thaw, marinate, overnight oats, defrost meat
    oven.fill | oven, bake, baking, roast, preheat oven, clean oven, degrease, clean grease, oven tray
    stove.fill | stove, clean stove, boil, simmer, kitchen
    microwave.fill | microwave, heat up, reheat
    cabinet.fill | cabinet, cupboard, pantry, drawer, drawers, shelf, medicine shelf, kitchen cabinet
    fan.fill | fan, ventilate, cool room
    air.conditioner.horizontal.fill | air conditioner, air conditioning, ac, change filter
    heater.vertical.fill | heater, heating, radiator, furnace
    humidifier.fill | humidifier, humidity, diffuser
    spigot.fill | tap, faucet, spigot, garden hose, hose, dripping tap, outdoor tap
    sprinkler.and.droplets.fill | sprinkler, irrigation, water lawn, water grass
    wrench.adjustable.fill | wrench, plumber, plumbing, fix sink, fix leak, leak, fix toilet, fix tap
    wrench.and.screwdriver.fill | repair, fix, fix up, tools, maintenance, handyman, mechanic, fix bike, assemble
    hammer.fill | hammer, build, nail, diy, renovate, construction, carpenter, build project, prototype, compile
    screwdriver.fill | screwdriver, screws, install
    paint.bucket.classic | paint wall, paint room, paint house, paint bucket, paint walls
    ruler.fill | measure, ruler, measurements
    stairs | stairs, staircase, clean stairs, vacuum stairs, handrail
    smoke.fill | smoke, smoke alarm, smoke detector, quit smoking, smoking, cigarette, vape, stop smoking
    fire.extinguisher.fill | fire extinguisher, fire drill, fire safety
    video.doorbell.fill | doorbell, visitor, delivery arrives
    archivebox.fill | storage, archive, attic, basement, storage box, put away, seasonal clothes, storage unit, garage sale
    bed.double.badge.checkmark.fill | bed made, strip bed, flip mattress
    lamp.ceiling.fill | ceiling lamp, change light bulb, replace bulb
    lamp.table.fill | bedside lamp, table lamp, reading lamp
    chandelier.fill | chandelier, dust chandelier
    lightswitch.on.fill | light switch, switch on lights, lights on
    lightswitch.off.fill | lights off, switch off lights, save electricity
    lightbulb.led.fill | led light, smart bulb, energy saving bulb
    lightbulb.max.fill | bright light, bright idea, light therapy
    lightbulb.min.fill | dim lights, soft light
    light.ribbon.fill | led strip, light strip, christmas lights, hang lights, fairy lights
    light.recessed.fill | spotlight, recessed light
    light.panel.fill | light panel, ring light
    flashlight.on.fill | flashlight, torch, power outage, blackout
    flashlight.off.fill | flashlight batteries, emergency light
    curtains.open | open drapes, wash curtains, let light in
    blinds.horizontal.closed | venetian blinds, close blinds, dust blinds, shutters
    blinds.vertical.open | open blinds, clean blinds
    roller.shade.closed | roller shade, pull down shade
    window.shade.open | window shade, skylight
    window.awning | awning, porch
    window.horizontal | window frame, seal windows, drafty window
    window.ceiling | roof window, attic window
    window.casement.closed | shut windows, check windows
    door.left.hand.closed | door shut, slam door, door handle
    door.french.open | balcony, patio, balcony door, terrace, air out balcony
    door.sliding.left.hand.closed | sliding door, closet door, shower door
    door.garage.open | open garage, organize garage, workshop
    pedestrian.gate.closed | gate, close gate, fix fence, build fence, paint fence
    pedestrian.gate.open | garden gate, gatekeeper
    key.2.on.ring.fill | house keys, car keys, keychain, find keys, copy keys
    key.card.fill | key card, hotel key, access card
    key.horizontal.fill | mailbox key, lost key
    lock.open.fill | unlock door, open lock
    lock.rotation | change lock, locksmith, change password, reset password
    entry.lever.keypad.fill | door code, keypad, smart lock
    light.beacon.max.fill | siren, burglar alarm, home alarm, arm alarm
    web.camera.fill | webcam, security camera, baby monitor, check cameras
    sensor.fill | sensor, motion sensor, test sensors
    carbon.monoxide.cloud.fill | carbon monoxide, gas leak, test detectors
    carbon.dioxide.cloud.fill | carbon dioxide, co2, carbon footprint
    air.purifier.fill | air purifier, purifier, air quality, clean air
    air.conditioner.vertical.fill | portable ac, ac unit, clean ac
    dehumidifier.fill | dehumidifier, mold, mould, damp
    humidifier.and.droplets.fill | refill humidifier, mist, steam room
    fan.ceiling.fill | ceiling fan, dust fan
    fan.desk.fill | desk fan, small fan
    fan.floor.fill | standing fan, summer fan
    fanblades.fill | exhaust fan, range hood, extractor
    vent.heat.waves.upward | vent, air duct, clean vents
    heat.waves | floor heating, warm room, heating pad
    thermometer.variable | thermostat, set thermostat, room temperature
    pipe.and.drop.fill | pipe, drain, unclog drain, clogged drain, gutters, clean gutters
    wrench.fill | tighten, plumbing tools, spanner
    level.fill | level, hang shelf, hang picture, hang painting, spirit level, mount tv
    latch.2.case.fill | toolbox, tool box, toolkit, drill
    square.grid.3x3.fill | tiles, grout, clean grout, retile
    square.stack.3d.up.fill | stack, floor plan, layers, stack boxes
    house.and.flag.fill | open house, housewarming, new home
    poweroutlet.type.b.fill | outlet, power outlet, socket
    poweroutlet.strip.fill | power strip, extension cord
    bolt.house.fill | home energy, electric bill, solar panels, power bill, utilities
    tray.full.fill | clutter, inbox full, sort mail, mail pile
    tray.fill | tray, empty tray, tidy drawer
    hourglass.badge.plus | decluttering timer, ten minute tidy
    """),
    ("Food and drink", """
    drop.fill | water, drink water, hydrate, hydration, glass water, sip water, hydrating mask, essence, hyaluronic
    waterbottle.fill | water bottle, bottle, refill bottle, fill bottle, protein shake, shake, electrolytes, sports drink, gatorade
    cup.and.saucer.fill | coffee, cup, espresso, latte, cappuccino, cafe, make coffee, drink coffee, caffeine, decaf, afternoon coffee, barista
    mug.fill | tea, mug, make tea, hot chocolate, cocoa, matcha, green tea, chai, thermos
    cup.and.heat.waves.fill | hot drink, herbal tea, warm drink, broth
    fork.knife | eat, breakfast, lunch, dinner, meal, food, brunch, supper, restaurant, eat out, dine, utensils, portion, calories, count calories, track meals, food log, macros, protein
    frying.pan.fill | cook, cooking, fry, eggs, omelette, pancakes, make breakfast, make lunch, make dinner, cook breakfast, cook dinner, cook lunch, meal prep, recipe, bacon, stir fry, saute, steak, tofu
    carrot.fill | vegetables, carrot, veggies, salad, fruit, apple, banana, healthy food, eat healthy, vegan, diet, berries, orange, peel vegetables, chop vegetables, juice cleanse, smoothie bowl
    fish.fill | fish, seafood, sushi, salmon, aquarium, feed fish, tuna, fish tank, clean aquarium, shrimp, omega
    birthday.cake.fill | cake, birthday, birthday cake, birthday party, dessert, bake cake, cupcake, pie, anniversary, order cake, cookies, bake cookies, muffins, brownies
    popcorn.fill | popcorn, snack, eat snack, chips, crisps, nuts, almonds, trail mix, pretzels
    takeoutbag.and.cup.and.straw.fill | takeout, fast food, takeaway, burger, fries, order food, pizza, soda, juice, smoothie, sandwich, pack lunch, lunchbox, food delivery, bubble tea, milkshake, drive thru
    wineglass.fill | wine, drinks, cocktail, bar, alcohol, toast, champagne, beer, pub, wine tasting, happy hour, no alcohol, sober, dry january
    menucard.fill | menu, choose restaurant, reserve table, book table, reservation
    spoon.serving | spoon, cereal, soup, oatmeal, porridge, yogurt, ice cream, rice, pasta, noodles
    cooktop.fill | cooktop, hob, clean cooktop, turn off stove, check stove
    drop.triangle.fill | dish soap, olive oil, cooking oil, vinegar, sauce
    list.bullet.clipboard.fill | shopping list, grocery list, write grocery list, meal plan
    cube.fill | ice cube, sugar, sugar cube, butter, cheese
    """),
    ("Fitness and sport", """
    dumbbell.fill | workout, gym, dumbbell, weights, lift weights, work out, exercise, training, lifting, arms day, muscle, push ups, pull ups, fitness, train legs, train arms, train chest, train back, train hard, train gym
    gym.bag.fill | gym bag, pack gym bag, sports bag
    figure.walk | walk, go walk, walking, steps, stroll, commute, walk home, ten thousand steps, 10000 steps, step goal, lunch walk, evening walk
    figure.run | run, running, jog, jogging, sprint, marathon, cardio, tempo run, interval run, long run, 5k, 10k, half marathon
    figure.run.treadmill | treadmill, run indoors
    figure.flexibility | stretch, stretching, flexibility, warm up, splits
    figure.cooldown | cool down, cooldown, recovery, foam roll, rest day, active recovery, mobility
    figure.yoga | yoga, yoga class, sun salutation, morning yoga, downward dog, headstand, handstand
    figure.pilates | pilates
    figure.barre | barre, ballet
    figure.mind.and.body | meditate, meditation, mindful, mindfulness, calm, breathe, breathing, breathwork, zen, body relax, muscle relaxation, visualization, guided meditation
    figure.core.training | abs, core, sit ups, crunches, plank, core workout, six pack, russian twist, leg raises
    figure.strengthtraining.traditional | squats, deadlift, barbell, bench press, leg day, strength, powerlifting, upper body, lower body, glutes, hip thrust, bicep, tricep, chest day, back day
    figure.strengthtraining.functional | kettlebell, functional training, resistance band, lunges
    figure.highintensity.intervaltraining | hiit, burpees, jumping jacks, circuit, bootcamp
    figure.cross.training | cross training, crossfit
    figure.jumprope | jump rope, skipping rope, jump
    figure.stair.stepper | stair stepper, stairmaster, climb stairs
    figure.elliptical | elliptical, cross trainer
    figure.rower | rowing machine, rower
    figure.outdoor.rowing | rowing, row, kayak, canoe, paddle
    figure.outdoor.cycle | cycling, bike ride, ride bike, cycle, mountain bike, long ride, bike trail
    figure.indoor.cycle | spin class, spinning, stationary bike, exercise bike
    bicycle | bike, bicycle, bike to work, clean bike
    figure.pool.swim | swim, swimming, pool, laps, swim lesson, swim practice, freestyle, backstroke
    figure.open.water.swim | open water, lake, swim in lake
    figure.water.fitness | aqua aerobics, water aerobics
    figure.hiking | hike, hiking, trail, trek, hiking boots, day hike
    figure.climbing | climb, climbing, bouldering, rock climbing, climbing gym, belay
    figure.dance | dance, dancing, dance class, zumba, choreography, just dance, dance practice, dance recital
    figure.boxing | boxing, punching bag, spar, shadow boxing, heavy bag, jab
    figure.kickboxing | kickboxing, muay thai
    figure.martial.arts | martial arts, karate, judo, taekwondo, jiu jitsu, mma, self defense
    figure.wrestling | wrestling
    figure.fencing | fencing, sword
    figure.archery | archery, bow, arrows
    figure.gymnastics | gymnastics, cartwheel, tumbling
    figure.taichi | tai chi, qigong
    figure.golf | golf, driving range, tee time
    figure.bowling | bowling, bowl
    figure.badminton | badminton, shuttlecock
    figure.pickleball | pickleball
    figure.table.tennis | table tennis, ping pong
    figure.squash | squash, racquetball
    figure.handball | handball
    figure.lacrosse | lacrosse
    figure.cricket | cricket, play cricket
    figure.equestrian.sports | horse, horse riding, ride horse, equestrian, feed horse, stable
    figure.fishing | fishing, go fishing, fishing rod
    figure.skating | roller skating, rollerblade, skating
    figure.ice.skating | ice skating, ice rink, figure skating
    figure.skiing.downhill | skiing, ski
    figure.skiing.crosscountry | cross country skiing
    figure.track.and.field | track, athletics, long jump, hurdles
    figure.disc.sports | frisbee, disc golf
    figure.waterpolo | water polo
    figure.sailing | sailing, sail
    figure.surfing | surfing, surf, waves
    soccerball | soccer, football match, play football, football, soccer practice, soccer game, world cup, soccer league, champions league, soccer training bag
    basketball.fill | basketball, hoops, shoot hoops, nba, basketball game, three pointers
    american.football.fill | american football, nfl, touchdown, super bowl
    baseball.fill | baseball, softball, batting, little league, world series
    volleyball.fill | volleyball, beach volleyball, volleyball game, volleyball tournament
    tennis.racket | tennis, tennis racket, tennis lesson
    rugbyball.fill | rugby
    hockey.puck.fill | hockey, ice hockey, puck
    skateboard.fill | skateboard, skateboarding, skate, skatepark
    snowboard.fill | snowboard, snowboarding
    surfboard.fill | surfboard, wax surfboard
    skis.fill | skis, rent skis, ski trip
    helmet.fill | helmet, bike helmet, safety gear
    sportscourt.fill | sport, sports, court, match, book court, stadium, field, tournament, watch game, watch match
    trophy.fill | trophy, win, competition, champion, goal, achievement, contest, personal record, personal best, new record, victory
    medal.fill | medal, award, race, reward, prize
    figure.american.football | flag football, football drills
    figure.australian.football | aussie rules, afl
    australian.football.fill | footy, footy practice
    american.football.professional.fill | fantasy football, football night
    figure.baseball | baseball practice, batting cage, catch ball
    figure.softball | softball practice, softball game
    figure.basketball | basketball practice, dribble, free throws
    figure.outdoor.soccer | soccer training, penalty kicks
    figure.indoor.soccer | futsal, indoor soccer
    figure.volleyball | volleyball practice, spike
    figure.tennis | tennis practice, tennis match, serve practice
    tennisball.fill | tennis ball, padel, dog ball
    figure.racquetball | racket sports, racquet
    figure.rugby | rugby practice, rugby match, scrum
    figure.hockey | hockey practice, stick handling
    figure.field.hockey | field hockey
    figure.ice.hockey | hockey game, face off
    figure.curling | curling
    figure.hunting | hunting, shooting range, target practice
    figure.snowboarding | snowboard lesson, snow park
    figure.skateboarding | skateboard tricks, ollie, longboard
    figure.socialdance | salsa, ballroom, tango, waltz, bachata, dance partner
    figure.stairs | stair workout, take stairs
    figure.step.training | step aerobics, aerobics, step ups
    figure.mixed.cardio | mixed workout, cardio day, burn fat
    figure.indoor.rowing | erg
    oar.2.crossed | oars, crew practice, paddle board
    figure.hand.cycling | hand cycle, arm bike
    figure.roll | wheelchair workout, wheelchair walk
    figure.roll.runningpace | wheelchair race
    figure.walk.motion | brisk walk, power walk, fast walk
    figure.walk.treadmill | walk on treadmill, walking pad, incline walk
    figure.run.square.stack.fill | training plan, running plan, race training
    figure.fall | fall, balance, balance exercise, fall prevention
    figure.2 | gym buddy, partner workout, spotter, twins, playdate, siblings
    cricket.ball.fill | cricket ball, cricket match, bowling practice
    duffle.bag.fill | duffel bag, overnight bag, swim bag, pack swimsuit
    medal.star.fill | gold medal, reward myself, weekly goal
    laurel.leading.laurel.trailing | accomplishment, proud, daily win, small win
    flag.2.crossed.fill | rivalry, sports event, olympics
    gauge.with.dots.needle.67percent | pace, intensity, effort, push harder
    heart.circle.fill | resting heart rate, zone 2, cardio health
    """),
    ("Health and rest", """
    pills.fill | medicine, pills, vitamins, take vitamins, medication, meds, supplements, tablets, take medicine, antibiotics, pharmacy, prescription, painkiller, pill box, pill organizer, fill pill box, iron pill, magnesium
    pill.fill | pill, vitamin, birth control, take pill, probiotic, melatonin
    cross.case.fill | first aid, medical kit, first aid kit, medicine cabinet, travel first aid, emergency kit, survival kit
    stethoscope | doctor, stethoscope, doctor appointment, checkup, physical, medical, clinic, nurse, hospital, doctor visit, annual checkup, specialist, dermatologist, pediatrician, gynecologist, cardiology, surgery
    syringe.fill | vaccine, shot, injection, insulin, flu shot, vaccination, blood test, blood work, allergy shot, booster, vaccinate, pet vaccine
    bandage.fill | bandage, wound, cut, injury, plaster, bruise, change bandage, blister
    medical.thermometer.fill | temperature, fever, sick, flu, thermometer
    inhaler.fill | inhaler, asthma
    lungs.fill | lungs, deep breath, deep breaths, cough, breathing exercise, box breathing, pneumonia
    heart.fill | heart, love, wedding, self care, self love, health, date night, valentine, wellness, relationship
    waveform.path.ecg | heart rate, pulse, ecg, cardiologist
    blood.pressure.cuff.fill | blood pressure, blood sugar, check blood pressure
    brain.head.profile.fill | therapy, therapist, mental health, brain, mind, psychologist, mindset, affirmations, focus, concentrate, memorize, deep work, study session, no distractions
    allergens.fill | allergy, allergies, pollen, hay fever
    ivfluid.bag.fill | blood donation, donate blood, infusion
    wheelchair | wheelchair, physiotherapy, physio, accessibility
    moon.zzz.fill | sleep, nap, go to sleep, go to bed, bedtime, power nap, rest, get rest, early night, asleep
    zzz | snooze, sleepy, sleep in, lie in, tired
    bolt.heart.fill | energy, recharge, boost
    pause.circle.fill | break, pause, take break, coffee break, stop, breather
    cross.fill | health insurance, urgent care, er visit, pharmacist, pick up prescription, refill prescription
    cross.vial.fill | lab results, blood results, vial, medication refill
    staroflife.fill | ambulance, paramedic, emergency contact, cpr, cpr class
    microbe.fill | virus, bacteria, germs, infection, covid, covid test, sick day, stomach bug
    brain.head.profile | calm down, anxiety, stress, overthinking, clear head
    brain.filled.head.profile | psychiatrist, neurologist, adhd, counseling
    brain.fill | brain training, memory, memory training, migraine, headache
    medical.thermometer | take temperature, period, cycle tracking, ovulation
    thermometer.high | high fever
    heart.square.fill | cholesterol, heart health, kindness
    bolt.heart | stress test, energy level, burnout
    bed.double | bed rest, lie down, naptime
    powersleep | sleep mode, no screens, wind down phone, do not disturb
    sleep | sleep tracker, log sleep, sleep score
    wake | wake up early, get out of bed, no snooze
    ear.badge.checkmark | ear appointment, audiologist
    apple.meditate | mindful minute, mindfulness app
    humidity.fill | sweat, steam, sauna session, hot yoga
    figure.2.arms.open | support group, group therapy
    waveform.path.ecg.rectangle.fill | ecg test, heart monitor, hospital visit
    clock.badge.checkmark.fill | medication time, take on time, on schedule
    """),
    ("Work and study", """
    briefcase.fill | work, job, office, go to work, business, briefcase, leave for work, interview, job interview, shift, career, first day at work, night shift, overtime, part time job
    laptopcomputer | laptop, computer, work from home, online, website, browse, internet, remote work, job application
    desktopcomputer | desktop, pc, monitor, clean computer, set up computer
    keyboard.fill | typing, keyboard, type, data entry
    chevron.left.forwardslash.chevron.right | code, coding, programming, program, developer, software, debug, app
    person.3.fill | meeting, team, team meeting, group, conference, standup, club, community, volunteer, meet up, reunion, family reunion, crowd
    video.fill | video call, zoom, webinar, online meeting, record video, film video, youtube, vlog, facetime, home video, record dance, live stream
    chart.bar.fill | report, chart, sales, statistics, results, numbers, analytics
    chart.pie.fill | budget, budgeting, finances, finance, expenses, track spending
    chart.line.uptrend.xyaxis | stocks, invest, investing, investment, crypto, growth, progress, trading, dividends, retirement, pension, raise, ask for raise, side hustle
    play.rectangle.on.rectangle.fill | presentation, slides, present, pitch, slideshow, speech
    doc.text.fill | document, essay, write essay, contract, paperwork, form, forms, write report, resume, cv, application, paper, letter, insurance
    folder.fill | folder, file, files, sort files, documents
    paperclip | attach, attachment, paperclip, staple, binder, attach receipt
    list.clipboard.fill | list, checklist, inventory, survey, plan day, plan week, to do list, errands, agenda, inspection
    calendar | calendar, schedule, appointment, plan, date, check calendar, event, book appointment, deadline, planner, week, monthly, month, monthly review, plan month, holiday planning
    printer.fill | print, printer, photocopy, copies
    scanner.fill | scan, scanner, scan documents
    signature | sign, signature, sign papers, sign contract
    pencil | write, pencil, writing, notes, take notes, review notes, note, blog, edit, thank you note
    highlighter | highlight, highlighter, revise, revision, flashcards
    book.fill | read, book, reading, read book, chapter, novel, bible, quran, scripture, library book, finish book, book club, audiobook chapter, reading list
    book.closed.fill | journal, diary, write journal, journaling, gratitude, gratitude journal, reflect
    books.vertical.fill | library, books, bookshelf, bookstore, return books, literature, return library books, donate books, sort books
    bookmark.fill | bookmark, save, save for later, page, saved posts, saved recipe, save article
    magazine.fill | magazine, comic, comics, catalog
    newspaper.fill | news, newspaper, article, read news, headlines, press, write article, substack
    graduationcap.fill | study, exam, graduation, school, college, university, course, test, class, lesson, learn, studying, quiz, lecture, tutor, degree, scholarship, thesis, dissertation, admission, apply university
    studentdesk | classroom, tutoring, detention, teacher, teach, teach class
    backpack.fill | backpack, school bag, pack backpack, pack bag, bag for school, pack for school
    pencil.and.ruler.fill | homework, assignment, do homework, worksheet, project, school project, design, geometry
    function | math, maths, algebra, equation, calculus, formula
    plus.forwardslash.minus | calculate, calculator, add up, accounting, accountant, taxes, tax, tax return
    atom | science, physics, atom, chemistry homework
    flask.fill | chemistry, lab, experiment, laboratory, science project
    testtube.2 | lab test, test tube, sample, biology
    globe.americas.fill | geography, world, earth, languages, language, language lesson, practice spanish, spanish, french, english, duolingo, country
    character.bubble.fill | translate, translation, vocabulary, grammar, speak
    building.columns.fill | bank, church, museum, history, mosque, temple, court date, government, city hall, politics, synagogue, lawyer, attorney, jury duty, courthouse, legal
    building.2.fill | city, downtown, building, landlord, real estate, town, condo, landlord call, building manager, city break, city trip, weekend trip, hostel
    checkmark.seal.fill | approve, verify, certificate, certified, confirm, quality
    flag.fill | flag, milestone, important, priority, report issue, red flag, follow up important
    target | target, aim, focus goal, objective, darts
    case.fill | suit case, client, client meeting, sales call
    person.2.wave.2.fill | one on one, mentoring, coaching
    person.3.sequence.fill | all hands, workshop day, staff meeting, scrum meeting, sprint planning
    person.wave.2.fill | public speaking, give speech, voice training, pronounce
    rectangle.and.pencil.and.ellipsis | fill form, fill out form, application form, sign up, register
    list.bullet.rectangle.fill | outline, table contents, write outline, requirements
    list.number | top three, ranking, prioritize, order tasks, top 3 tasks
    list.star | wish list, bucket list, goals list, new year resolutions
    checklist.checked | weekly review, finished list, close tasks
    checklist.unchecked | open tasks, backlog, pending
    pencil.and.list.clipboard | exam prep, test prep, take test, grade papers, grading
    note.text | sticky note, memo, brain dump, jot down, write down
    text.book.closed.fill | textbook, dictionary, handbook, manual
    book.pages.fill | read pages, read 10 pages, read chapter, book report
    character.book.closed.fill | german, italian, portuguese, korean, japanese, chinese, arabic, learn language, kanji
    textformat.abc | alphabet, spelling, spelling words, phonics, handwriting
    textformat.size | font, typography, large print
    abc | abc, learn letters
    numbers | sequence, counting, multiplication, times tables
    sum | sum, total, total up, statistics homework
    percent | percent, percentage, interest, interest rate, tip calculator
    angle | angle, trigonometry, protractor
    pi | pi, pi day
    squareroot | square root, math test, math exam
    x.squareroot | algebra homework, precalculus
    compass.drawing | compass, technical drawing, geometry homework, blueprint, architect
    eraser.fill | erase, eraser, correct mistakes, proofread
    paintbrush.pointed | brush lettering, art homework
    externaldrive.badge.checkmark | verify backup, sync files
    terminal.fill | terminal, command line, server, deploy, linux
    curlybraces | javascript, json, web development, script
    cpu.fill | processor, computer parts, build pc, artificial intelligence, robot, robotics
    memorychip.fill | ram, memory upgrade, electronics
    server.rack | data center, home server
    network | computer network, nas
    keyboard | typing practice, type faster, piano keys cover
    computermouse.fill | computer mouse, new mouse
    printer.dotmatrix.fill | print tickets, printer ink, printer paper
    faxmachine.fill | fax, send fax
    display.2 | dual monitor, second monitor, multitask
    display | big screen, screen, clean screen, screen sharing
    videoprojector.fill | projector, set up projector, movie projector
    chart.bar.xaxis | poll, compare, benchmark, metrics
    chart.dots.scatter | data, data analysis, spreadsheet data
    chart.bar.doc.horizontal.fill | monthly report, quarterly report, business plan, proposal
    chart.line.downtrend.xyaxis | loss, decrease, lose weight, spend less
    tablecells.fill | spreadsheet, excel, table chart, timesheet, fill timesheet, update spreadsheet
    flowchart.fill | flowchart, process, workflow, organization chart
    point.3.connected.trianglepath.dotted | mind map, connect ideas, connections
    timer.square | time tracking, billable hours, clock in
    door.right.hand.open | clock out, leave office, quit job, resign
    calendar.badge.plus | add to calendar, schedule meeting, make appointment, plan event
    calendar.badge.clock | due, due date, reschedule, book time
    calendar.badge.checkmark | confirm appointment, attend, availability
    calendar.badge.exclamationmark | overdue, last day, deadline tomorrow
    calendar.day.timeline.left | plan tomorrow, day planner, daily plan
    folder.badge.plus | new folder, organize files, sort documents
    doc.on.doc.fill | duplicate, make copies, copy homework
    doc.richtext.fill | brochure, flyer, poster, make poster
    doc.badge.plus | new document, draft, write draft, first draft
    doc.text.magnifyingglass | read contract, terms, background check, review document
    document.on.clipboard.fill | paste, templates
    lock.doc.fill | confidential, will, testament, legal papers
    tray.and.arrow.down.fill | receive, incoming, inbox zero, clear inbox
    tray.and.arrow.up.fill | hand in, turn in, turn in homework, submit assignment, submit report
    scroll.fill | scroll, diploma, poem, poetry, write poem, torah, genealogy
    seal.fill | seal, stamp document, notary
    pin.fill | pin, pinboard, pinterest
    globe.asia.australia.fill | asia, australia, japan trip, time zone
    globe.badge.chevron.backward | foreign exchange, study abroad, exchange student
    """),
    ("People and messages", """
    phone.fill | call, phone, ring, phone call, call mom, call dad, call family, telephone, call back, voicemail, hotline, customer service, call bank, call insurance, call school
    message.fill | text, message, sms, reply, whatsapp, chat, dm, respond
    bubble.left.and.bubble.right.fill | talk, conversation, discuss, catch up, gossip, debate, speak with
    envelope.fill | email, mail, inbox, send email, check email, emails, newsletter, cover letter, love letter, email teacher
    envelope.open.fill | open mail, invitation, invite, rsvp, open letter
    paperplane.fill | submit, send, send message, post, share
    person.fill | person, personal, me, profile, myself, mom, dad, brother, sister, boss, grandma, grandpa, alone time
    person.2.fill | friend, friends, hang out, meet friend, couple, partner, husband, wife, roommate, visit friend, date with, neighbor, double date, best friend, girls night, boys night, coworker
    figure.2.and.child.holdinghands | family, family time, parents, visit family, kids, children, playground, pick up kids
    figure.and.child.holdinghands | child, daycare, walk to school, babysit, babysitting, son, daughter, school run, drop off kids, nursery
    stroller.fill | baby, stroller, diaper, nappy, feed baby, pram, newborn
    teddybear.fill | teddy bear, toys, toy, pick up toys, put away toys, playtime, bedtime story
    hand.wave.fill | hello, wave, greet, goodbye, say hi, welcome
    hand.thumbsup.fill | like, thumbs up, approve request, well done, compliment
    hands.clap.fill | clap, applause, congratulate, celebrate win, thank
    hands.and.sparkles.fill | pray, prayer, prayers, worship, bless, faith, spiritual
    face.smiling.fill | happy, mood, have fun, fun, joy, laugh
    party.popper.fill | party, celebrate, celebration, new year, confetti, graduation party, surprise party, housewarming party, throw party, party supplies
    balloon.2.fill | balloons, balloon, decorate, decorations, baby shower
    gift.fill | gift, present for, buy gift, christmas, wrap gifts, wrap presents, secret santa, presents, holiday gifts, gift ideas, stocking stuffers, return gift, gift list
    greetingcard.fill | card, birthday card, greeting card, postcard, write card
    megaphone.fill | announce, announcement, marketing, advertise, protest, promote, newsletter launch, campaign, vote, election
    quote.bubble.fill | quote, motivation, feedback, review, comment
    person.crop.circle.badge.plus | add contact, networking, new friend, contact
    phone.down.fill | hang up, end call, screen free
    phone.arrow.up.right.fill | outgoing call, call grandma, call grandpa, call parents
    phone.arrow.down.left.fill | expect call, incoming call
    phone.badge.checkmark | returned call, follow up call
    phone.bubble.fill | voicemail check, phone interview, wake up call
    bubble.left.fill | leave comment, reply comment
    ellipsis.bubble.fill | reply later, unanswered messages, waiting for reply, follow up
    questionmark.bubble.fill | trivia, quiz night, ask teacher, ask boss
    exclamationmark.bubble.fill | apologize, apology, say sorry, important talk
    checkmark.bubble.fill | confirm plans, agree, promise
    star.bubble.fill | leave review, testimonial, positive feedback
    heart.text.clipboard.fill | care plan, patient form
    text.bubble.fill | write caption, subtitles, script lines
    bubble.and.pencil | write reply, draft message
    plus.message.fill | new message, group chat, invite friends
    envelope.badge.fill | unread emails, answer emails, urgent email
    envelope.stack.fill | bulk mail, send invitations, holiday cards, thank you cards
    mail.stack.fill | mail stack, get mail, check mailbox, post office
    at | email address, username, new account
    person.circle.fill | profile picture, update profile, linkedin
    person.fill.checkmark | attendance, hire, sign in
    person.fill.questionmark | who, meet new people, stranger
    person.badge.plus | recruit, invite someone, add friend
    person.badge.clock.fill | wait for someone, on call, visitor time
    person.badge.key.fill | house sitter, house guest, airbnb guest
    person.2.badge.plus.fill | join club, join group, make friends
    figure.2.left.holdinghands | hold hands, romantic walk, marriage, boyfriend, girlfriend, fiance, spouse
    figure.child.and.lock.fill | childproof, child safety, parental controls
    figure.walk.arrival | get home, come home, guests arrive
    figure.walk.departure | head out, go outside, get out house
    person.line.dotted.person.fill | social distancing, keep distance, mediator
    person.crop.square.filled.and.at.rectangle.fill | business card, contacts list, address book
    hand.thumbsdown.fill | dislike, complain, complaint, bad habit
    hand.point.up.left.fill | point out, pay attention, notice
    hand.rays.fill | high five, praise, energy healing, reiki
    heart.slash.fill | breakup, heartbreak, unfollow
    suit.heart.fill | sweetheart, crush, kiss, i love you
    face.smiling.inverse | smile more, be positive, positive thinking
    balloon.fill | inflate balloons, birthday decorations, piñata
    horn.fill | party horn, trumpet, trombone, horn
    horn.blast.fill | cheer, cheerleading, cheer up, fan club
    fleuron.fill | elegant, stationery, handwritten letter, wedding invitations, seating chart
    sos | sos, call for help, panic
    """),
    ("Shopping and money", """
    cart.fill | groceries, shopping, buy groceries, grocery, supermarket, buy, grocery shopping, buy food, buy milk, go shopping, shop, costco, walmart, aldi, target run, trader joe, instacart
    basket.fill | basket, market, farmers market, pick up groceries, picnic, harvest, pick berries, easter basket
    bag.fill | shopping bag, mall, bag, retail, boutique, buy clothes, outlet mall, black friday, window shopping
    handbag.fill | handbag, purse, tote
    storefront.fill | store, storefront, corner shop, shop opening, bakery, small business, etsy, pop up
    tag.fill | price, sale, discount, tag, label, sell, coupon, deal, clearance, price check, compare prices, ebay, marketplace, sell clothes
    barcode | barcode, product code
    shippingbox.fill | package, parcel, box, return package, delivery, ship, shipping, pack boxes, amazon, moving boxes, return parcel, unbox, track package, pick up package, customs
    creditcard.fill | credit card, pay card, subscription, subscriptions, pay off card, debit card, credit score, credit report, cancel subscription, free trial, cancel free trial
    banknote.fill | pay, money, cash, bills, pay bills, bill, salary, pay rent, allowance, payday, invoice, donate, donation, tip
    dollarsign.circle.fill | save money, dollar, savings, cost, refund, loan, debt
    receipt.fill | receipt, receipts, keep receipt, expense report
    wallet.bifold.fill | wallet, find wallet
    giftcard.fill | gift card, voucher, redeem gift card, loyalty points
    crown.fill | crown, vip, treat myself, king, queen, royal
    cart.badge.plus | order online, add to cart, weekly shop, restock
    bag.badge.plus | reusable bags, thrift, thrift store, goodwill
    creditcard.and.123 | card number, bank details, pin code
    dollarsign.square.fill | cash back, pocket money, piggy bank, emergency fund
    dollarsign.arrow.circlepath | recurring payment, auto pay, transfer, transfer money
    dollarsign.bank.building.fill | bank transfer, deposit, deposit check, atm, withdraw cash, savings account
    eurosign.circle.fill | euro
    sterlingsign.circle.fill | pound, pounds sterling, british pounds
    yensign.circle.fill | yen, yuan
    indianrupeesign.circle.fill | rupee
    wonsign.circle.fill | korean won
    bitcoinsign.circle.fill | bitcoin, ethereum, crypto wallet
    pesosign.circle.fill | peso
    francsign.circle.fill | franc
    turkishlirasign.circle.fill | lira
    brazilianrealsign.circle.fill | brazilian real, pix
    centsign.circle.fill | cents, coins, change jar
    chart.pie | split bill, share costs, net worth
    barcode.viewfinder | scan barcode, scan product, returns
    bag.fill.badge.minus | no spend day, no shopping, return clothes
    umbrella.percent.fill | insurance claim, insurance renewal, insurance quote
    wallet.pass.fill | boarding pass, membership card, loyalty card
    shippingbox.and.arrow.backward.fill | send back, exchange item, return shoes
    hand.raised.slash.fill | impulse buy, no takeout
    """),
    ("Travel and transport", """
    car.fill | car, drive, wash car, driving, clean car, driving lesson, carpool, uber, taxi, parking, park car, carwash, car inspection, car registration
    car.2.fill | traffic, cars, car dealer, rent car
    bolt.car.fill | electric car, charge car, tesla, ev, charge ev, ev road trip
    fuelpump.fill | gas, fuel, petrol, gas station, fill up gas, refuel, fill tank, diesel, gas prices, gas money, fuel up
    ev.charger.fill | charger, charging station
    engine.combustion.fill | engine, oil change, change oil, car service, car repair
    tire | tire, tyre, tires, change tires, winter tires, tire pressure, flat tire
    steeringwheel | steering wheel, road trip, driving test, driving license, driving practice, learner permit, drive friend
    bus.fill | bus, catch bus, bus stop, school bus, shuttle
    tram.fill | tram, subway, metro, train, catch train, train station, underground, commute by train
    ferry.fill | ferry, boat, cruise, ship ride
    sailboat.fill | sailboat, yacht, regatta
    motorcycle.fill | motorcycle, motorbike, ride motorcycle
    moped.fill | moped, vespa, scooter delivery, food courier, doordash, uber eats
    scooter | scooter, ride scooter
    box.truck.fill | truck, moving truck, moving day, move furniture, removal van, van
    airplane | airplane, flight, fly, plane, book flight, airport, check in flight, layover, long flight, jet lag, travel day
    airplane.departure | departure, takeoff, leave for airport
    airplane.arrival | arrival, landing, pick up from airport, arrive
    suitcase.fill | suitcase, pack, trip, travel, pack suitcase, packing, vacation, business trip, unpack, pack trip, weekend bag
    suitcase.rolling.fill | luggage, baggage, rolling suitcase
    beach.umbrella.fill | beach, holiday, go to beach, summer vacation, seaside, resort, beach bag, tropical, all inclusive, island
    tent.fill | camping, tent, camp, set up tent, campsite, festival, circus, carnival, fair, state fair, renaissance fair, music festival
    map.fill | map, plan trip, route, itinerary, explore, sightseeing, tour, treasure hunt, scavenger hunt, travel guide
    mappin.and.ellipse | location, address, place, visit, meet at, find place
    location.fill | directions, navigate, gps, share location, find my, airtag location, geocache
    signpost.right.fill | signpost, detour, way, choose direction
    globe.desk.fill | globe, abroad, travel the world, embassy
    ticket.fill | ticket, tickets, buy tickets, concert, concert tickets, show, event ticket, raffle, lottery, lottery ticket, museum ticket, season ticket, amusement park
    person.text.rectangle.fill | passport, id card, visa, renew passport, license, driver license, id
    binoculars.fill | binoculars, birdwatching, lookout, safari, spy, whale watching, bird watching, wildlife
    mountain.2.fill | mountain, mountains, summit, nature, alps, national park, ridge, volcano, alpine
    building.fill | hotel booking, skyscraper, check out hotel
    fossil.shell.fill | shell, seashell, fossil, collect shells
    car.side.fill | sedan, buy car, sell car, used car
    car.side.front.open.fill | open hood, washer fluid, coolant, check oil, check engine
    car.side.rear.open.fill | trunk, load car, unload car, load trunk
    car.side.lock.fill | lock car, park garage
    car.side.roof.cargo.carrier.fill | roof rack, roof box
    car.side.hill.up.fill | hill, drive mountain, driving in snow
    carseat.left.fill | car seat, install car seat, booster seat
    car.window.left | tinted windows, roll up windows, car window
    convertible.side.fill | convertible, sunday drive, sports car
    suv.side.fill | suv, off road, jeep, 4x4
    truck.pickup.side.fill | pickup truck, haul, dump, dump run
    truck.box.fill | freight, garbage truck, delivery truck, courier
    truck.box.badge.clock.fill | delivery window, wait for delivery, delivery date
    bus.doubledecker.fill | double decker, city tour, coach trip
    cablecar.fill | cable car, gondola, ski lift
    lightrail.fill | light rail, streetcar, tramway
    train.side.front.car | high speed train, amtrak, eurostar
    tram.card.fill | bus pass, metro card, train ticket, transit card, top up card
    tram.fill.tunnel | tunnel, subway station
    car.ferry.fill | car ferry, island trip
    helm | captain, boat trip, steer
    road.lanes | road, highway, long drive, freeway
    road.lanes.curved.right | scenic route, back road
    fuelpump.and.filter | fuel filter, adblue
    ev.plug.ac.type.2.fill | charging cable, ev plug
    oilcan.fill | motor oil, lubricate, oil chain, oil hinge, squeaky door
    tirepressure | check tires, inflate tires, pump tires, air pressure
    exclamationmark.tirepressure | puncture, spare tire, tire repair
    minus.plus.batteryblock.fill | car battery, jump start, replace battery
    speedometer | speed limit, mileage, odometer, speeding
    parkingsign.circle.fill | parking spot, pay parking, parking ticket, parking permit
    licenseplate.fill | license plate, renew registration, dmv
    warninglight.fill | hazard, roadside assistance, breakdown, tow truck
    headlight.high.beam.fill | headlights, fix headlight
    windshield.front.and.wiper | windshield, wipers, wiper blades, windshield wiper, clean windshield
    windshield.front.and.heat.waves | defrost windshield, scrape ice, warm up car
    airplane.ticket.fill | plane ticket, flight ticket, book plane
    airplane.landed | flight arrives, runway
    airplane.cloud | in flight, fear flying, airline
    airplaneseat | seat, choose seat, seat selection, window seat
    clock.badge.airplane.fill | flight delay, flight time, flight status
    suitcase.cart.fill | baggage claim, checked bag, luggage cart
    suitcase.rolling.and.suitcase.fill | family trip, pack kids bags, honeymoon
    figure.walk.suitcase.rolling | leave for trip, travel light, check out
    tent.2.fill | campground, glamping, scout, scout camp
    mappin.circle.fill | neighborhood, landmark, nearby, local
    location.north.fill | north, compass direction, orienteering
    signpost.right.and.left.fill | decide, decision, make decision, crossroads, choose
    signpost.left.fill | turn left, shortcut, side street
    point.topleft.down.to.point.bottomright.curvepath.fill | plan route, delivery route, running route
    globe.americas | south america, north america, latin america
    globe.europe.africa | europe, africa, europe trip, interrail
    drone.fill | drone, fly drone, aerial
    """),
    ("Pets and nature", """
    dog.fill | dog, walk dog, puppy, feed dog, dog food, dog walk, wash dog, dog park, dog training, potty break, dog treats, dog sitter, leash, brush dog, groom dog
    cat.fill | cat, kitten, feed cat, litter, litter box, cat food, clean litter, cat treats, play with cat, cat tree, scratching post, brush cat, groom cat
    pawprint.fill | pet, pets, vet, feed pets, animal, groom, zoo, animals, pet food, shelter, flea, flea treatment, deworm, dog groomer, pet insurance, brush pet, pet medicine
    bird.fill | bird, parrot, feed birds, chickens, feed chickens, duck, bird feeder, fill bird feeder, bird cage, clean cage
    lizard.fill | lizard, reptile, gecko, snake, terrarium, heat lamp, feed reptile
    hare.fill | rabbit, bunny, hare, hurry, fast, hamster, guinea pig, clean hutch, small pet, hay
    tortoise.fill | turtle, tortoise, slow, slow down, take it slow, turtle tank, take time, no rush
    ant.fill | ant, bugs, pest control, insects, bug, termites, exterminator, cockroach
    ladybug.fill | ladybug, beetle, bug hunt, fix bug, bug report, insect hotel, bug spray, mosquito
    pet.carrier.fill | pet carrier, pick up pet, pet sitter
    leaf.fill | plants, plant, water plants, garden, gardening, leaf, leaves, rake leaves, weeds, pull weeds, herbs, repot, seeds, nature walk, eco, vegetarian, plant based, organic, lettuce, spinach, meatless monday, water garden, plant bulbs
    tree.fill | tree, lawn, mow lawn, forest, park, woods, go to park, cut grass, mow, grass, christmas tree, hedge, plant tree, prune, trim hedge, branches, woodland
    camera.macro | flower, flowers, buy flowers, bouquet, rose, water flowers, florist, orchid, tulips, plant flowers, flower bed, sunflower
    flame.fill | fire, bbq, barbecue, grill, candle, candles, light candle, burn, streak, hot, campfire, burn calories, sauna, spicy, roast coffee, slow cooker, bbq sauce, smoker, bonfire, fire pit, smores, marshmallow
    globe.europe.africa.fill | planet, climate, earth day, environment
    service.dog.fill | service dog, guide dog, therapy dog
    fish | goldfish, koi, betta, pond, clean pond
    leaf.arrow.circlepath | sustainability, zero waste, compost bin, reuse bags, upcycle
    sprinkler.fill | lawn sprinkler, turn on sprinkler, sprinkler system
    water.waves.and.arrow.up | high tide, water level
    water.waves.and.arrow.down | low tide, tide pool
    """),
    ("Weather and time", """
    sun.max.fill | sun, sunscreen, sunny, sunbathe, tan, morning, sunlight, day, summer, suncream, sun cream, put on sunscreen, uv index, sun protection, heat wave
    sun.horizon.fill | wake up, sunrise, dawn, wake, get up, early start, good morning, morning routine, morning pages, morning walk, slow morning, morning light
    sunset.fill | sunset, dusk, golden hour
    moon.fill | moon, night, night routine, dark, ramadan, fast until, sleep schedule, sleep early, eight hours, lights out
    moon.stars.fill | evening, evening routine, stars, stargaze, good night, wind down, late night, night sky, meteor shower, milky way, eclipse, aurora, northern lights
    sparkle | north star, wish, twinkle
    cloud.fill | cloud, weather, cloudy, check weather, daydream, cloud storage, icloud, dropbox, google drive
    cloud.rain.fill | rain, rainy, rainy day
    cloud.bolt.rain.fill | storm, thunder, thunderstorm, lightning storm
    cloud.sun.fill | forecast, partly cloudy, spring
    snowflake | snow, snowflake, winter, shovel snow, cold, freeze, ice, cold shower, cold plunge, ice bath, salt driveway, de ice, winter clothes, freezer meals, ice pack, ice knee, shovel, shovel driveway, driveway
    wind | wind, windy, air, air out, fly kite, kite
    umbrella.fill | umbrella, bring umbrella
    rainbow | rainbow, pride, colorful
    drop.degreesign.fill | dew, water temperature
    tornado | tornado, chaos, emergency plan
    water.waves | sea, ocean, river, tide, flood
    thermometer.sun.fill | heatwave, hot day, hot weather
    clock.fill | clock, time, on time, be on time, hour, wait, waiting, late, arrive on time, world clock, daylight saving, change clocks, set clock
    alarm.fill | alarm, set alarm, alarm clock
    timer | timer, countdown, set timer, pomodoro, focus time, minutes, egg timer, boil eggs, rice cooker, steep tea
    stopwatch.fill | stopwatch, time trial, lap time, speed, tabata, emom, sprint intervals
    hourglass | hourglass, someday, later, patience, screen time, procrastinate, fasting, intermittent fasting, sand timer, time out, wait five minutes
    watch.analog | wristwatch, wear watch, put on watch
    bell.fill | reminder, bell, remind, remember, dont forget, notification, alert, school bell, ring bell, dinner bell
    sunrise.fill | first light, early bird, before sunrise, fajr
    sun.haze.fill | haze, humid day, smog
    sun.dust.fill | dust storm, desert
    sun.rain.fill | sun shower, april showers
    sun.snow.fill | winter sun, ski day
    sun.and.horizon.fill | end day, before sunset, sunset walk
    moon.haze.fill | haunted, spooky, halloween, costume, halloween costume, pumpkin, trick or treat
    moon.dust.fill | midnight, stay up, all nighter
    moonrise.fill | nightfall, iftar, suhoor, break fast
    moonphase.full.moon | full moon, moon phase, lunar, lunar new year, mooncake
    moonphase.new.moon | new moon, set intentions
    moonphase.waxing.crescent | crescent, eid, eid prayer, isha, maghrib
    moonphase.first.quarter | half moon, quarter moon
    cloud.drizzle.fill | drizzle, light rain, raincoat weather
    cloud.heavyrain.fill | heavy rain, downpour, monsoon
    cloud.fog.fill | fog, foggy, brain fog
    cloud.hail.fill | hail, cover car
    cloud.sleet.fill | sleet, slush
    cloud.snow.fill | snowfall, snow day, snowman, build snowman, snowball fight, sledding
    cloud.bolt.fill | lightning strike, power surge
    cloud.moon.fill | cloudy night, quiet night
    cloud.sun.rain.fill | changing weather, pack umbrella
    wind.snow | blizzard, snowstorm, windchill
    hurricane | hurricane, hurricane prep, evacuation
    tropicalstorm | tropical storm, cyclone, typhoon
    thermometer.snowflake | frost, below zero, wear gloves, gloves, scarf
    thermometer.low | cold weather, keep warm, warm clothes
    clock.arrow.circlepath | again later, history log, past week, look back
    clock.badge.exclamationmark.fill | running late, hurry up, almost late
    clock.badge.questionmark.fill | when, what time, pick time
    clock.arrow.2.circlepath | routine reset, shift change, rotate
    deskclock.fill | desk clock, wall clock, clock battery, grandfather clock
    gauge.with.needle.fill | barometer, pressure gauge, water meter, read meter, gas meter, electric meter
    hourglass.bottomhalf.filled | half time, time running out
    alarm.waves.left.and.right.fill | alarm goes off, second alarm, morning alarm
    bell.badge.fill | new alert, check notifications, clear notifications
    bell.slash.fill | mute, mute notifications, silence, silent, quiet, quiet time
    bell.and.waves.left.and.right.fill | remind someone, remind me, alert family
    backward.fill | rewind, look back at day, flashback
    forward.fill | fast forward, look ahead, next week
    """),
    ("Hobbies and fun", """
    music.note | music, song, listen to music, playlist, sing along, album, spotify
    guitars.fill | guitar, practice guitar, bass, play guitar, guitar lesson, band, ukulele, violin
    pianokeys | piano, practice piano, play piano, piano lesson, organ
    metronome.fill | metronome, rhythm, tempo, drums, practice drums, drum
    tuningfork | tune, tuning, tune guitar
    music.microphone | sing, singing, karaoke, choir, vocals, practice singing, rap
    microphone.fill | podcast, record podcast, microphone, record, voice memo, record audio, radio show
    headphones | headphones, audiobook, listen to podcast, noise cancelling, earphones, noise cancelling headphones, asmr, binaural, focus music
    radio.fill | radio, listen to radio
    opticaldisc.fill | vinyl, record player, cd, dvd, dj
    gamecontroller.fill | game, games, video games, gaming, play video games, playstation, xbox, nintendo, minecraft, roblox, fortnite, stream, game tournament, esports, co op, new game, twitch
    arcade.stick.console.fill | arcade, retro game, retro games
    dice.fill | board game, dice, game night, board games, monopoly, gamble, casino
    puzzlepiece.fill | puzzle, jigsaw, puzzles, sudoku, crossword, brain teaser, lego, wordle, figure out, solve, solve problem, troubleshooting
    suit.spade.fill | poker, cards, card game, play cards, solitaire, blackjack
    checkerboard.rectangle | chess, checkers, play chess
    movieclapper.fill | movie, film, movies, cinema, watch movie, movie night, netflix
    film.fill | edit video, video editing, film roll, tiktok, reels
    tv.fill | tv, television, show episode, watch tv, series, watch show, episode, anime, binge, watch, reality show, news channel, sports channel, football on tv
    theatermasks.fill | theater, theatre, drama, play rehearsal, acting, rehearsal, opera, comedy, audition, musical, broadway, play tickets, cosplay
    camera.fill | photo, camera, photos, take photos, photography, picture, take pictures, photoshoot, selfie, film camera, polaroid, clean lens
    photo.fill | gallery, sort photos, photo album, wallpaper, print photos, frame photo, instagram, vision board, mood board, photo challenge
    paintpalette.fill | art, hobby, hobbies, creative, paint, painting, palette, colour, color, coloring, art class, watercolor, paint by numbers, acrylic, oil painting, finger paint, art project
    paintbrush.fill | paintbrush, brush, touch up paint, craft, crafts, model kit, pottery, ceramics, repaint, varnish, stain wood, primer
    pencil.and.scribble | draw, drawing, sketch, doodle, calligraphy, illustrate
    scissors | scissors, sew, sewing, cut paper, cut hair, knit, knitting, crochet, fabric, scrapbook, stitch, embroidery, tailor, trim hair, bangs, split ends
    wand.and.stars | magic trick, magic wand, surprise, manifest, transform
    sparkle.magnifyingglass | telescope, astronomy, observe stars
    fireworks | fireworks, fourth of july, new year eve, bonfire night, diwali, sparklers
    flag.checkered | finish line, finish race, checkered flag, formula one, go kart
    figure.play | playful, recess, play outside, play with kids, trampoline, playground time, tag game, hopscotch, bounce house, play date
    music.note.list | make playlist, setlist, learn song, song list
    music.note.house.fill | home concert, house party, home studio
    music.quarternote.3 | melody, compose, write song, songwriting, produce music, make music
    music.pages.fill | sheet music, read music, music theory, music lesson, cello, flute, saxophone, clarinet
    music.mic | sing song, open mic, stage
    music.note.tv.fill | music video, eurovision, talent show
    amplifier | amplifier, amp, electric guitar, soundcheck
    hifispeaker.fill | speaker, stereo, sound system
    hifispeaker.2.fill | home theater, surround sound
    speaker.wave.3.fill | volume, loud, turn up music, white noise
    speaker.slash.fill | no sound, no music, silent mode, noise complaint
    headset | headset, call center, gaming headset
    earbuds | earbuds, charge earbuds
    recordingtape | cassette, mixtape, answering machine
    waveform | sound, edit audio, voice, voice practice, edit podcast, sound design, record song
    radio | walkie talkie, ham radio
    pianokeys.inverse | practice scales, keyboard lesson, synthesizer, chords
    guitars | guitar strings, change strings, tune ukulele, banjo, mandolin
    arcade.stick | joystick, pinball
    formfitting.gamecontroller.fill | charge controller, handheld console, steam deck
    dpad.fill | d pad, pokemon, mario, zelda
    die.face.5.fill | roll dice, dungeons and dragons, dnd, yahtzee, tabletop
    die.face.1.fill | lucky roll, try luck
    suit.club.fill | bridge, bridge club, rummy
    suit.diamond.fill | card trick, gin rummy, uno
    puzzlepiece.extension.fill | escape room, rubik cube, riddle, model building
    theatermask.and.paintbrush.fill | set design, face paint, stage makeup
    sparkles.tv.fill | new season, premiere, documentary, disney, hulu, cartoons
    play.tv.fill | tv show, stream movie, hbo, prime video
    play.circle.fill | press play, watch video, watch lecture, tutorial, watch tutorial, ted talk
    play.square.stack.fill | watchlist, watch later, video course, online course
    film.stack.fill | movie marathon, film festival, trilogy
    list.and.film | shot list, storyboard, screenplay
    camera.aperture | aperture, lens, camera settings, photo walk
    camera.filters | filter, edit photos, lightroom, photoshop
    photo.stack.fill | delete photos, organize photos, scrapbook photos, slideshow photos
    photo.artframe | hang art, art gallery, art exhibition, picture frame
    crop | crop, crop photo, resize
    swatchpalette.fill | swatches, paint colors, choose colors, interior design, redecorate, room makeover
    eyedropper | color picker, dye, tie dye, dye hair, dye eggs
    pencil.tip | fountain pen, ink, sharpen pencil
    pencil.and.outline | sketchbook, comics drawing, trace, design logo
    scribble.variable | squiggle, warm up drawing, zentangle
    lasso | rope, lasso, macrame, knots, tie knots
    hands.and.sparkles | craft night, origami, handmade
    cube.transparent.fill | 3d print, 3d model, blender, cad
    printer.filled.and.paper | print coloring pages, print pictures
    wand.and.sparkles | harry potter, wizard, tarot, magic show
    books.vertical | manga, book series, collect comics
    crown | princess, dress up game, prom, homecoming, pageant
    flag.checkered.2.crossed | race day, nascar, motogp, grand prix
    scope | telescope target, laser tag, paintball, nerf, airsoft
    """),
    ("Tech and other", """
    smartphone | smartphone, phone screen, clean phone, new phone, phone repair, delete apps, social media, no phone, phone away
    powerplug.fill | charge, plug, charge phone, unplug, plug in, charge laptop, charge watch, charger cable
    battery.100percent | battery, batteries, change batteries, low battery, power
    bolt.fill | bolt, quick, lightning, electrician, flash, urgent, quick task
    wifi | wifi, router, reset router, internet connection
    externaldrive.fill | backup, back up, back up computer, hard drive, backup photos, usb, save files
    arrow.down.circle.fill | download, update, install app, update phone, update app
    arrow.up.circle.fill | upload, publish, upgrade, level up, improve
    magnifyingglass | search, find, look for, research, look up, lost, investigate, google, job search, apartment hunting, inspect, zoom in, look closely, spot
    gearshape.fill | settings, set up, setup, configure, gear, adjust
    camera.viewfinder | screenshot, focus photo
    qrcode | qr code, menu code
    trash.slash.fill | no waste, keep, do not throw away
    shield.fill | shield, protect, protection, antivirus, defend
    exclamationmark.triangle.fill | warning, careful, danger, emergency, problem, issue
    questionmark.circle.fill | question, ask, help, faq, ask question, why
    info.circle.fill | info, information, details, instructions, read manual
    checkmark.circle.fill | done, complete, task, finish, to do, check, habit, routine
    checklist | tasks, tick off, review list
    star.fill | star, favorite, favourite, rate, special, best
    circle.fill | circle, dot, simple, habit dot
    square.fill | square, block, time block
    triangle.fill | triangle
    diamond.fill | diamond, jewelry, jewellery, gem, necklace, engagement
    hexagon.fill | hexagon, honey, bee
    infinity | infinity, forever, always, every day
    repeat | repeat, again, redo, loop, daily habit
    plus.circle.fill | extra, add, more, bonus
    minus.circle.fill | less, reduce, cut down, minus, limit
    xmark.circle.fill | cancel, avoid, no, quit, remove, delete, unsubscribe, no sugar
    eye.slash.fill | hide, private, secret, blindfold
    hand.raised.fill | say no, boundaries, stop sign, volunteer hand, break habit, stop biting nails, quit vaping, quit sugar, resist
    lifepreserver.fill | life jacket, rescue, support, lifeguard
    iphone | iphone, back up iphone, ios update
    ipad | ipad, charge ipad, clean ipad
    macbook | macbook, charge macbook, mac
    applewatch | apple watch, charge apple watch
    airpods | airpods, charge airpods, clean airpods
    appletv.fill | apple tv, streaming box
    homepod.fill | homepod, smart speaker, siri
    airtag.fill | airtag, airtag battery, track keys
    candybarphone | dumb phone, old phone, sell phone
    flipphone | flip phone, digital detox, phone free day
    simcard.fill | sim card, phone plan, roaming, esim, change carrier
    sdcard.fill | sd card, memory card, transfer photos
    antenna.radiowaves.left.and.right | signal, antenna, reception, hotspot
    wifi.router.fill | restart router, internet provider, wifi password
    cable.connector | cable, organize cables, hdmi, cable management
    powercord.fill | power cord, appliance cord, unplug iron, unplug appliances
    bolt.circle.fill | fast charge, power up, quick win, five minute task
    bolt.batteryblock.fill | power bank, charge power bank, portable charger
    batteryblock.fill | battery recycling, camera batteries, rechargeable batteries
    battery.25percent | almost empty, running low, low energy
    battery.100percent.bolt | full charge, charge everything, charge toothbrush
    av.remote.fill | remote, tv remote, remote batteries, find remote
    internaldrive.fill | free up space, storage full, disk, clean up computer
    opticaldiscdrive.fill | burn cd, rip dvd
    arrow.clockwise.circle.fill | refresh, restart, reboot, restart computer, restart phone
    arrow.triangle.2.circlepath | sync, synchronize, switch, swap, rotate mattress
    arrow.uturn.backward.circle.fill | undo, go back, return item
    arrow.left.arrow.right | exchange, compare options
    arrow.right.circle.fill | next, next step, continue, move on
    arrow.left.circle.fill | previous, step back
    arrow.up.right.circle.fill | open link, visit website, external
    arrow.down.app.fill | install software, new app, try app
    square.and.arrow.up.fill | export, airdrop, share photos, share file
    square.and.arrow.down.fill | import, save image, download files
    square.and.pencil | new note, rewrite, edit essay
    link.circle.fill | link, share link, hyperlink, link accounts
    safari.fill | safari browser, clear history, clear tabs, close tabs
    gearshape.2.fill | machine, automation, automate, clockwork
    slider.horizontal.3 | sliders, options, customize, preferences, equalizer
    switch.2 | toggles, turn on, turn off
    dial.medium.fill | knob, turn down, thermostat dial
    lock.shield.fill | vpn, two factor, privacy, privacy settings, identity theft
    checkmark.shield.fill | safety check, virus scan, security update, warranty
    exclamationmark.shield.fill | scam, spam, hacked, security alert
    faceid | face id, set up face id
    app.badge.fill | app notifications, badge count, red badge
    square.grid.2x2.fill | home screen, organize apps, widgets, app folders
    circle.grid.3x3.fill | grid, pattern, bead, bullet journal
    delete.left.fill | delete emails, delete account, clean inbox
    clear.fill | clear, wipe data, clear cache
    star.circle.fill | gold star, bonus star, star chart, reward chart, astrology, horoscope
    star.square.fill | hall of fame, feature, top choice
    seal | approval stamp, official
    rosette | rosette, ribbon, first place, blue ribbon
    purchased | paid, already bought, all paid
    nosign | forbidden, ban, not allowed, no junk food, no caffeine
    hand.raised.app.fill | permission, consent, permission slip, sign permission slip
    exclamationmark.circle.fill | must do, do not forget, urgent call, critical
    exclamationmark.octagon.fill | stop now, do not, big problem
    ellipsis.circle.fill | etc, other, miscellaneous, misc, random
    number.circle.fill | phone number, count down days, house number
    pyramid.fill | pyramid, egypt, food pyramid
    cone.fill | cone, traffic cone, roadwork, ice cream cone
    cylinder.fill | cylinder, tank, propane, propane tank, gas bottle, water tank
    shuffle | shuffle, mix, mix up, random order, switch it up
    repeat.1 | once more, one more time, one more set, last round
    oval.fill | eggs hunt, easter, easter eggs
    heart.rectangle.fill | love note, valentine card, thank you gift
    sparkles.rectangle.stack.fill | flash cards, study cards, anki
    1.circle.fill | first, step one, first thing, one, number one, 1
    2.circle.fill | second, step two, two, twice, 2
    3.circle.fill | third, step three, three, 3
    4.circle.fill | fourth, step four, four, 4
    5.circle.fill | fifth, step five, five, 5
    6.circle.fill | sixth, six, 6
    7.circle.fill | seventh, seven, 7
    8.circle.fill | eighth, eight, 8
    9.circle.fill | ninth, nine, 9
    10.circle.fill | tenth, ten, 10
    """)
]
