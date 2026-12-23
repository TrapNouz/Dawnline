import Foundation

/// One icon and the words that lead to it. The first phrase is also its name.
public struct CatalogIcon: Identifiable, Hashable, Sendable {
    public let symbol: String
    public let label: String
    let words: [String]
    let phrases: [[String]]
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

    /// What VoiceOver reads for an icon.
    public static func label(_ symbol: String) -> String { labels[symbol] ?? symbol.replacingOccurrences(of: ".", with: " ") }

    /// The icon that fits the words best, or nil when none does.
    public static func match(_ text: String) -> String? { suggestions(for: text, limit: 1).first }

    /// Icons that fit the words, best first. A whole phrase ("clean clothes") beats a single word ("clothes"),
    /// a telling word beats a common one ("clean"), and then the word that comes first wins.
    public static func suggestions(for text: String, limit: Int) -> [String] {
        let words = tokens(text).map(stem)
        guard !words.isEmpty else { return [] }
        var position: [String: Int] = [:]
        for (index, word) in words.enumerated() where position[word] == nil { position[word] = index }

        var found: [(symbol: String, score: Int, position: Int, order: Int)] = []
        for (order, icon) in all.enumerated() {
            var best: (score: Int, position: Int)?
            for phrase in icon.phrases {
                let places = phrase.compactMap { position[$0] }
                guard places.count == phrase.count, let first = places.min() else { continue }
                let score = phrase.reduce(0) { $0 + weight($1) } + (phrase.count > 1 ? 1 : 0)
                if best.map({ score > $0.score || (score == $0.score && first < $0.position) }) ?? true { best = (score, first) }
            }
            if let best { found.append((icon.symbol, best.score, best.position, order)) }
        }
        found.sort { ($1.score, $0.position, $0.order) < ($0.score, $1.position, $1.order) }
        return found.prefix(limit).map(\.symbol)
    }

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
                           words: phrases.flatMap(tokens), phrases: phrases.map { tokens($0).map(stem) })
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
    paintbrush.pointed.fill | makeup, make up, mascara, foundation, eyeliner
    eye.fill | eye, eyes, eye drops, eye exam, optician, look
    eyeglasses | glasses, eyeglasses, contacts, contact lenses, reading glasses
    ear.fill | ears, ear, clean ears, listen
    nose.fill | nose, blow nose, smell, perfume, cologne, deodorant
    eyebrow | eyebrow, eyebrows, pluck eyebrows
    toilet.fill | toilet, bathroom, clean toilet, clean bathroom, pee, restroom
    scalemass.fill | weigh, scale, weight, weigh myself, weigh in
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
    """),
    ("Home and cleaning", """
    bed.double.fill | bed, make bed, bedroom, bedsheets, sheets, change sheets, pillow, hotel, mattress, blanket
    washer.fill | laundry, wash clothes, clean clothes, washing machine, do laundry, start laundry, wash laundry, wash towels, wash sheets, dirty clothes, washer
    dryer.fill | dryer, dry clothes, dry laundry, tumble dry
    dishwasher.fill | dishes, wash dishes, clean dishes, dishwasher, do dishes, load dishwasher, empty dishwasher, plates, clean plates
    bubbles.and.sparkles.fill | clean, cleaning, wash, soap, scrub, clean room, clean house, clean kitchen, mop, wipe, wipe counters, disinfect, bubbles, dust, sweep, broom, chores
    sparkles | tidy, tidy up, declutter, organize, organise, shine, polish, sparkle, magic, neat
    robotic.vacuum.fill | vacuum, hoover, vacuuming, clean floor, carpet, rug
    trash.fill | trash, garbage, rubbish, bin, take out trash, throw away, waste, junk
    arrow.3.trianglepath | recycle, recycling, reuse, compost
    house.fill | home, house, housework, rent, mortgage, go home, move house, apartment
    house.lodge.fill | cabin, lodge, cottage, chalet
    sofa.fill | sofa, couch, living room, furniture, relax on couch
    chair.fill | chair, sit, sit down, dining chair
    chair.lounge.fill | lounge, lounge chair, chill, relax, deckchair
    table.furniture.fill | table, set table, dining table, desk, tidy desk, clean desk, clean table
    lamp.desk.fill | desk lamp, lamp, late work
    lamp.floor.fill | floor lamp, lights, turn off lights
    lightbulb.fill | light, light bulb, lightbulb, idea, brainstorm, ideas, think, electricity bill, electricity
    fireplace.fill | fireplace, firewood, chimney, cozy
    window.casement | window, open window, windows, clean windows, fresh air
    curtains.closed | curtain, curtains, open curtains, blinds
    door.left.hand.open | door, leave, leave house, front door, go out, close door
    door.garage.closed | garage, garage door, clean garage
    key.fill | key, keys, unlock, password, passwords, spare key
    lock.fill | lock, lock door, lock up, security, safe
    refrigerator.fill | fridge, refrigerator, clean fridge, freezer, defrost, leftovers
    oven.fill | oven, bake, baking, roast, preheat oven, clean oven
    stove.fill | stove, clean stove, boil, simmer, kitchen
    microwave.fill | microwave, heat up, reheat
    cabinet.fill | cabinet, cupboard, pantry, drawer, drawers, shelf
    fan.fill | fan, ventilate, cool down
    air.conditioner.horizontal.fill | air conditioner, air conditioning, ac, change filter
    heater.vertical.fill | heater, heating, radiator, furnace
    humidifier.fill | humidifier, humidity, diffuser
    spigot.fill | tap, faucet, spigot, garden hose, hose
    sprinkler.and.droplets.fill | sprinkler, irrigation, water lawn, water grass
    wrench.adjustable.fill | wrench, plumber, plumbing, fix sink, fix leak, leak, fix toilet, fix tap
    wrench.and.screwdriver.fill | repair, fix, fix up, tools, maintenance, handyman, mechanic, fix bike, assemble
    hammer.fill | hammer, build, nail, diy, renovate, construction, carpenter
    screwdriver.fill | screwdriver, screws, install
    paint.bucket.classic | paint wall, paint room, paint house, paint bucket, paint walls
    ruler.fill | measure, ruler, measurements
    stairs | stairs, staircase, clean stairs
    smoke.fill | smoke, smoke alarm, smoke detector, quit smoking, smoking, cigarette, vape
    fire.extinguisher.fill | fire extinguisher, fire drill, fire safety
    video.doorbell.fill | doorbell, visitor, delivery arrives
    archivebox.fill | storage, archive, attic, basement, storage box, put away
    """),
    ("Food and drink", """
    drop.fill | water, drink water, hydrate, hydration, glass water, sip water
    waterbottle.fill | water bottle, bottle, refill bottle, fill bottle, protein shake, shake
    cup.and.saucer.fill | coffee, cup, espresso, latte, cappuccino, cafe, make coffee, drink coffee, caffeine
    mug.fill | tea, mug, make tea, hot chocolate, cocoa, matcha
    cup.and.heat.waves.fill | hot drink, herbal tea, warm drink, broth
    fork.knife | eat, breakfast, lunch, dinner, meal, food, brunch, supper, restaurant, eat out, dine, utensils
    frying.pan.fill | cook, cooking, fry, eggs, omelette, pancakes, make breakfast, make lunch, make dinner, cook breakfast, cook dinner, cook lunch, meal prep, recipe, bacon
    carrot.fill | vegetables, carrot, veggies, salad, fruit, apple, banana, healthy food, eat healthy, vegan, diet, berries, orange
    fish.fill | fish, seafood, sushi, salmon, aquarium, feed fish, tuna
    birthday.cake.fill | cake, birthday, birthday cake, birthday party, dessert, bake cake, cupcake, pie, anniversary
    popcorn.fill | popcorn, snack, eat snack, chips, crisps
    takeoutbag.and.cup.and.straw.fill | takeout, fast food, takeaway, burger, fries, order food, pizza, soda, juice, smoothie, sandwich, pack lunch, lunchbox, food delivery
    wineglass.fill | wine, drinks, cocktail, bar, alcohol, toast, champagne, beer, pub
    menucard.fill | menu, choose restaurant, reserve table, book table, reservation
    spoon.serving | spoon, cereal, soup, oatmeal, porridge, yogurt, ice cream, rice, pasta, noodles
    cooktop.fill | cooktop, hob, clean cooktop
    """),
    ("Fitness and sport", """
    dumbbell.fill | workout, gym, dumbbell, weights, lift weights, work out, exercise, training, train, lifting, arms day, muscle, push ups, pull ups, fitness
    gym.bag.fill | gym bag, pack gym bag, sports bag
    figure.walk | walk, go walk, walking, steps, stroll, commute, walk home
    figure.run | run, running, jog, jogging, sprint, marathon, cardio
    figure.run.treadmill | treadmill, run indoors
    figure.flexibility | stretch, stretching, flexibility, warm up, splits
    figure.cooldown | cool down, cooldown, recovery, foam roll
    figure.yoga | yoga, yoga class, sun salutation
    figure.pilates | pilates
    figure.barre | barre, ballet
    figure.mind.and.body | meditate, meditation, mindful, mindfulness, calm, breathe, breathing, breathwork, zen
    figure.core.training | abs, core, sit ups, crunches, plank, core workout
    figure.strengthtraining.traditional | squats, deadlift, barbell, bench press, leg day, strength, powerlifting
    figure.strengthtraining.functional | kettlebell, functional training, resistance band, lunges
    figure.highintensity.intervaltraining | hiit, burpees, jumping jacks, circuit, bootcamp
    figure.cross.training | cross training, crossfit
    figure.jumprope | jump rope, skipping rope, jump
    figure.stair.stepper | stair stepper, stairmaster, climb stairs
    figure.elliptical | elliptical, cross trainer
    figure.rower | rowing machine, rower
    figure.outdoor.rowing | rowing, row, kayak, canoe, paddle
    figure.outdoor.cycle | cycling, bike ride, ride bike, cycle
    figure.indoor.cycle | spin class, spinning, stationary bike, exercise bike
    bicycle | bike, bicycle, bike to work, clean bike
    figure.pool.swim | swim, swimming, pool, laps, swim lesson
    figure.open.water.swim | open water, lake, swim in lake
    figure.water.fitness | aqua aerobics, water aerobics
    figure.hiking | hike, hiking, trail, trek
    figure.climbing | climb, climbing, bouldering, rock climbing
    figure.dance | dance, dancing, dance class, zumba, choreography
    figure.boxing | boxing, box, punching bag, spar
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
    soccerball | soccer, football match, play football, football, soccer practice, soccer game
    basketball.fill | basketball, hoops, shoot hoops, nba
    american.football.fill | american football, nfl, touchdown, super bowl
    baseball.fill | baseball, softball, batting
    volleyball.fill | volleyball, beach volleyball
    tennis.racket | tennis, tennis racket, tennis lesson
    rugbyball.fill | rugby
    hockey.puck.fill | hockey, ice hockey, puck
    skateboard.fill | skateboard, skateboarding, skate, skatepark
    snowboard.fill | snowboard, snowboarding
    surfboard.fill | surfboard, wax surfboard
    skis.fill | skis, rent skis, ski trip
    helmet.fill | helmet, bike helmet, safety gear
    sportscourt.fill | sport, sports, court, match, book court, stadium, field, tournament
    trophy.fill | trophy, win, competition, champion, goal, achievement, contest
    medal.fill | medal, award, race, reward, prize
    """),
    ("Health and rest", """
    pills.fill | medicine, pills, vitamins, take vitamins, medication, meds, supplements, tablets, take medicine, antibiotics, pharmacy, prescription, painkiller
    pill.fill | pill, vitamin, birth control, take pill, probiotic, melatonin
    cross.case.fill | first aid, medical kit, first aid kit, medicine cabinet
    stethoscope | doctor, stethoscope, doctor appointment, checkup, physical, medical, clinic, nurse, hospital, doctor visit
    syringe.fill | vaccine, shot, injection, insulin, flu shot, vaccination, blood test, blood work
    bandage.fill | bandage, wound, cut, injury, plaster, bruise
    medical.thermometer.fill | temperature, fever, sick, flu, thermometer
    inhaler.fill | inhaler, asthma
    lungs.fill | lungs, deep breath, deep breaths, cough
    heart.fill | heart, love, wedding, self care, self love, health, date night, valentine, wellness, relationship
    waveform.path.ecg | heart rate, pulse, ecg, cardiologist
    blood.pressure.cuff.fill | blood pressure, blood sugar, check blood pressure
    brain.head.profile.fill | therapy, therapist, mental health, brain, mind, psychologist, mindset, affirmations, focus, concentrate, memorize
    allergens.fill | allergy, allergies, pollen, hay fever
    ivfluid.bag.fill | blood donation, donate blood, infusion
    wheelchair | wheelchair, physiotherapy, physio, accessibility
    moon.zzz.fill | sleep, nap, go to sleep, go to bed, bedtime, power nap, rest, get rest, early night, asleep
    zzz | snooze, sleepy, sleep in, lie in, tired
    bolt.heart.fill | energy, recharge, boost
    pause.circle.fill | break, pause, take break, coffee break, stop, breather
    """),
    ("Work and study", """
    briefcase.fill | work, job, office, go to work, business, briefcase, leave for work, interview, job interview, shift, career
    laptopcomputer | laptop, computer, work from home, online, website, browse, internet, remote work, job application
    desktopcomputer | desktop, pc, monitor, clean computer, set up computer
    keyboard.fill | typing, keyboard, type, data entry
    chevron.left.forwardslash.chevron.right | code, coding, programming, program, developer, software, debug, app
    person.3.fill | meeting, team, team meeting, group, conference, standup, club, community, volunteer, meet up
    video.fill | video call, zoom, webinar, online meeting, record video, film video, youtube, vlog, facetime
    chart.bar.fill | report, chart, sales, statistics, results, numbers, analytics
    chart.pie.fill | budget, budgeting, finances, finance, expenses, track spending
    chart.line.uptrend.xyaxis | stocks, invest, investing, investment, crypto, growth, progress, trading
    play.rectangle.on.rectangle.fill | presentation, slides, present, pitch, slideshow, speech
    doc.text.fill | document, essay, write essay, contract, paperwork, form, forms, write report, resume, cv, application, paper, letter, insurance
    folder.fill | folder, file, files, sort files, documents
    paperclip | attach, attachment, paperclip
    list.clipboard.fill | list, checklist, inventory, survey, plan day, plan week, to do list, errands, agenda, inspection
    calendar | calendar, schedule, appointment, plan, date, check calendar, event, book appointment, deadline, planner, week
    printer.fill | print, printer, photocopy, copies
    scanner.fill | scan, scanner, scan documents
    signature | sign, signature, sign papers, sign contract
    pencil | write, pencil, writing, notes, take notes, review notes, note, blog, edit, thank you note
    highlighter | highlight, highlighter, revise, revision, flashcards
    book.fill | read, book, reading, read book, chapter, novel, bible, quran, scripture, library book, finish book
    book.closed.fill | journal, diary, write journal, journaling, gratitude, gratitude journal, reflect
    books.vertical.fill | library, books, bookshelf, bookstore, return books, literature
    bookmark.fill | bookmark, save, save for later, page
    magazine.fill | magazine, comic, comics, catalog
    newspaper.fill | news, newspaper, article, read news, headlines
    graduationcap.fill | study, exam, graduation, school, college, university, course, test, class, lesson, learn, studying, quiz, lecture, tutor, degree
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
    building.columns.fill | bank, church, museum, history, mosque, temple, court date, government, city hall, politics, synagogue
    building.2.fill | city, downtown, building, landlord, real estate, town
    checkmark.seal.fill | approve, verify, certificate, certified, confirm, quality
    flag.fill | flag, milestone, important, priority, report issue
    target | target, aim, focus goal, objective, darts
    """),
    ("People and messages", """
    phone.fill | call, phone, ring, phone call, call mom, call dad, call family, telephone, call back, voicemail
    message.fill | text, message, sms, reply, whatsapp, chat, dm, respond
    bubble.left.and.bubble.right.fill | talk, conversation, discuss, catch up, gossip, debate, speak with
    envelope.fill | email, mail, inbox, send email, check email, emails, newsletter
    envelope.open.fill | open mail, invitation, invite, rsvp, open letter
    paperplane.fill | submit, send, send message, post, share
    person.fill | person, personal, me, profile, myself, mom, dad, brother, sister, boss, grandma, grandpa, alone time
    person.2.fill | friend, friends, hang out, meet friend, couple, partner, husband, wife, roommate, visit friend, date with, neighbor
    figure.2.and.child.holdinghands | family, family time, parents, visit family, kids, children, playground, pick up kids
    figure.and.child.holdinghands | child, daycare, walk to school, babysit, babysitting, son, daughter, school run, drop off kids, nursery
    stroller.fill | baby, stroller, diaper, nappy, feed baby, pram, newborn
    teddybear.fill | teddy bear, toys, toy, pick up toys, put away toys, playtime, bedtime story
    hand.wave.fill | hello, wave, greet, goodbye, say hi, welcome
    hand.thumbsup.fill | like, thumbs up, approve request, well done, compliment
    hands.clap.fill | clap, applause, congratulate, celebrate win, thank
    hands.and.sparkles.fill | pray, prayer, prayers, worship, bless, faith, spiritual
    face.smiling.fill | happy, mood, have fun, fun, joy, laugh
    party.popper.fill | party, celebrate, celebration, new year, confetti, graduation party
    balloon.2.fill | balloons, balloon, decorate, decorations, baby shower
    gift.fill | gift, present for, buy gift, christmas, wrap gifts, wrap presents, secret santa, presents, holiday gifts
    greetingcard.fill | card, birthday card, greeting card, postcard, write card
    megaphone.fill | announce, announcement, marketing, advertise, protest, promote
    quote.bubble.fill | quote, motivation, feedback, review, comment
    person.crop.circle.badge.plus | add contact, networking, new friend, contact
    """),
    ("Shopping and money", """
    cart.fill | groceries, shopping, buy groceries, grocery, supermarket, buy, grocery shopping, buy food, buy milk, go shopping, shop, costco, walmart
    basket.fill | basket, market, farmers market, pick up groceries, picnic
    bag.fill | shopping bag, mall, bag, retail, boutique, buy clothes
    handbag.fill | handbag, purse, tote
    storefront.fill | store, storefront, corner shop, shop opening, bakery
    tag.fill | price, sale, discount, tag, label, sell, coupon, deal
    barcode | barcode, product code
    shippingbox.fill | package, parcel, box, return package, delivery, ship, shipping, pack boxes, amazon, moving boxes, return parcel, unbox
    creditcard.fill | credit card, pay card, subscription, subscriptions, pay off card, debit card
    banknote.fill | pay, money, cash, bills, pay bills, bill, salary, pay rent, allowance, payday, invoice, donate, donation, tip
    dollarsign.circle.fill | save money, dollar, savings, cost, refund, loan, debt
    receipt.fill | receipt, receipts, keep receipt, expense report
    wallet.bifold.fill | wallet, find wallet
    giftcard.fill | gift card, voucher
    crown.fill | crown, vip, treat myself, king, queen, royal
    """),
    ("Travel and transport", """
    car.fill | car, drive, wash car, driving, clean car, driving lesson, carpool, uber, taxi, parking, park car
    car.2.fill | traffic, cars, car dealer, rent car
    bolt.car.fill | electric car, charge car, tesla, ev
    fuelpump.fill | gas, fuel, petrol, gas station, fill up gas, refuel, fill tank, diesel
    ev.charger.fill | charger, charging station
    engine.combustion.fill | engine, oil change, change oil, car service, car repair
    tire | tire, tyre, tires, change tires, winter tires, tire pressure, flat tire
    steeringwheel | steering wheel, road trip, driving test, driving license
    bus.fill | bus, catch bus, bus stop, school bus, shuttle
    tram.fill | tram, subway, metro, train, catch train, train station, underground, commute by train
    ferry.fill | ferry, boat, cruise, ship ride
    sailboat.fill | sailboat, yacht, regatta
    motorcycle.fill | motorcycle, motorbike, ride motorcycle
    moped.fill | moped, vespa, scooter delivery
    scooter | scooter, ride scooter
    box.truck.fill | truck, moving truck, moving day, move furniture, removal van, van
    airplane | airplane, flight, fly, plane, book flight, airport, check in flight
    airplane.departure | departure, takeoff, leave for airport
    airplane.arrival | arrival, landing, pick up from airport, arrive
    suitcase.fill | suitcase, pack, trip, travel, pack suitcase, packing, vacation, business trip, unpack
    suitcase.rolling.fill | luggage, baggage, rolling suitcase
    beach.umbrella.fill | beach, holiday, go to beach, summer vacation, seaside, resort
    tent.fill | camping, tent, camp, set up tent, campsite, festival
    map.fill | map, plan trip, route, itinerary, explore, sightseeing, tour
    mappin.and.ellipse | location, address, place, visit, meet at, find place
    location.fill | directions, navigate, gps, share location
    signpost.right.fill | signpost, detour, way, choose direction
    globe.desk.fill | globe, abroad, travel the world, embassy
    ticket.fill | ticket, tickets, buy tickets, concert, concert tickets, show, event ticket
    person.text.rectangle.fill | passport, id card, visa, renew passport, license, driver license, id
    binoculars.fill | binoculars, birdwatching, lookout, safari, spy
    mountain.2.fill | mountain, mountains, summit, nature, alps
    building.fill | hotel booking, skyscraper, check out hotel
    fossil.shell.fill | shell, seashell, fossil, collect shells
    """),
    ("Pets and nature", """
    dog.fill | dog, walk dog, puppy, feed dog, dog food, dog walk, wash dog, dog park
    cat.fill | cat, kitten, feed cat, litter, litter box, cat food, clean litter
    pawprint.fill | pet, pets, vet, feed pets, animal, groom, zoo, animals, pet food, shelter
    bird.fill | bird, parrot, feed birds, chickens, feed chickens, duck
    lizard.fill | lizard, reptile, gecko, snake, terrarium
    hare.fill | rabbit, bunny, hare, hurry, fast, hamster, guinea pig
    tortoise.fill | turtle, tortoise, slow, slow down, take it slow
    ant.fill | ant, bugs, pest control, insects, bug
    ladybug.fill | ladybug, beetle, bug hunt
    pet.carrier.fill | pet carrier, pick up pet, pet sitter
    leaf.fill | plants, plant, water plants, garden, gardening, leaf, leaves, rake leaves, weeds, pull weeds, herbs, repot, seeds, nature walk, eco
    tree.fill | tree, lawn, mow lawn, forest, park, woods, go to park, cut grass, mow, grass, christmas tree, hedge
    camera.macro | flower, flowers, buy flowers, bouquet, rose, water flowers, florist
    flame.fill | fire, bbq, barbecue, grill, candle, candles, light candle, burn, streak, hot, campfire, burn calories, sauna
    globe.europe.africa.fill | planet, climate, earth day, environment
    """),
    ("Weather and time", """
    sun.max.fill | sun, sunscreen, sunny, sunbathe, tan, morning, sunlight, day, summer, suncream, sun cream, put on sunscreen
    sun.horizon.fill | wake up, sunrise, dawn, wake, get up, early start, good morning, morning routine
    sunset.fill | sunset, evening, dusk, golden hour, evening routine
    moon.fill | moon, night, night routine, dark, ramadan, fast until
    moon.stars.fill | stars, stargaze, good night, wind down, late night, night sky
    sparkle | north star, wish, twinkle
    cloud.fill | cloud, weather, cloudy, check weather, daydream
    cloud.rain.fill | rain, rainy, rainy day
    cloud.bolt.rain.fill | storm, thunder, thunderstorm, lightning storm
    cloud.sun.fill | forecast, partly cloudy, spring
    snowflake | snow, snowflake, winter, shovel snow, cold, freeze, ice, cold shower, cold plunge, ice bath
    wind | wind, windy, air, air out, fly kite, kite
    umbrella.fill | umbrella, bring umbrella
    rainbow | rainbow, pride, colorful
    drop.degreesign.fill | dew, water temperature
    tornado | tornado, chaos, emergency plan
    water.waves | sea, ocean, river, tide, flood
    thermometer.sun.fill | heatwave, hot day, hot weather
    clock.fill | clock, time, on time, be on time, hour, wait, waiting, late, arrive on time
    alarm.fill | alarm, set alarm, alarm clock
    timer | timer, countdown, set timer, pomodoro, focus time, minutes
    stopwatch.fill | stopwatch, time trial, lap time, speed
    hourglass | hourglass, someday, later, patience, screen time, procrastinate, fasting, intermittent fasting
    watch.analog | watch, wristwatch, wear watch, put on watch
    bell.fill | reminder, bell, remind, remember, dont forget, notification, alert
    """),
    ("Hobbies and fun", """
    music.note | music, song, listen to music, playlist, sing along, album, spotify
    guitars.fill | guitar, practice guitar, bass, play guitar, guitar lesson, band, ukulele, violin
    pianokeys | piano, practice piano, play piano, piano lesson, organ
    metronome.fill | metronome, rhythm, tempo, drums, practice drums, drum
    tuningfork | tune, tuning, tune guitar
    music.microphone | sing, singing, karaoke, choir, vocals, practice singing, rap
    microphone.fill | podcast, record podcast, microphone, record, voice memo, record audio, radio show
    headphones | headphones, audiobook, listen to podcast, noise cancelling, earphones
    radio.fill | radio, listen to radio
    opticaldisc.fill | vinyl, record player, cd, dvd, dj
    gamecontroller.fill | game, games, video games, gaming, play video games, playstation, xbox, nintendo, minecraft, roblox, fortnite, stream
    arcade.stick.console.fill | arcade, retro game, retro games
    dice.fill | board game, dice, game night, board games, monopoly, gamble, casino
    puzzlepiece.fill | puzzle, jigsaw, puzzles, sudoku, crossword, brain teaser, lego, wordle
    suit.spade.fill | poker, cards, card game, play cards, solitaire, blackjack
    checkerboard.rectangle | chess, checkers, play chess
    movieclapper.fill | movie, film, movies, cinema, watch movie, movie night, netflix
    film.fill | edit video, video editing, film roll, tiktok, reels
    tv.fill | tv, television, show episode, watch tv, series, watch show, episode, anime, binge, watch
    theatermasks.fill | theater, theatre, drama, play rehearsal, acting, rehearsal, opera, comedy, audition
    camera.fill | photo, camera, photos, take photos, photography, picture, take pictures, photoshoot, selfie
    photo.fill | gallery, sort photos, photo album, wallpaper, print photos, frame photo, instagram
    paintpalette.fill | art, hobby, hobbies, creative, paint, painting, palette, colour, color, coloring, art class, watercolor
    paintbrush.fill | paintbrush, brush, touch up paint, craft, crafts, model kit, pottery, ceramics
    pencil.and.scribble | draw, drawing, sketch, doodle, calligraphy, illustrate
    scissors | scissors, sew, sewing, cut paper, cut hair, knit, knitting, crochet, fabric, scrapbook, stitch, embroidery, tailor
    wand.and.stars | magic trick, magic wand, surprise, manifest, transform
    sparkle.magnifyingglass | telescope, astronomy, observe stars
    fireworks | fireworks, fourth of july, new year eve
    flag.checkered | finish line, finish race, checkered flag, formula one, go kart
    figure.play | playful, recess, play outside, play with kids, trampoline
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
    magnifyingglass | search, find, look for, research, look up, lost, investigate, google
    gearshape.fill | settings, set up, setup, configure, gear, adjust
    camera.viewfinder | screenshot, focus photo
    qrcode | qr code, menu code
    trash.slash.fill | no waste, keep, do not throw away
    shield.fill | shield, protect, protection, antivirus, defend
    exclamationmark.triangle.fill | warning, careful, danger, emergency, problem, issue
    questionmark.circle.fill | question, ask, help, faq, ask question, why
    info.circle.fill | info, information, details, instructions, read manual
    checkmark.circle.fill | done, complete, task, finish, to do, check, habit, routine
    checklist | tasks, tick off, to do, review list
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
    hand.raised.fill | say no, boundaries, stop sign, volunteer hand
    lifepreserver.fill | life jacket, rescue, support, lifeguard
    """)
]
