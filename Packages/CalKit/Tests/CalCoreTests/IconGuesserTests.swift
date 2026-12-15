import Foundation
import Testing
@testable import CalCore

@Suite struct IconGuesserTests {
    @Test(arguments: [
        ("Team sync", "people"),
        ("Design review", "people"),
        ("Deep work", "laptop"),
        ("Morning routine", "cup"),
        ("Coffee with Sam", "cup"),
        ("Lunch break", "fork"),
        ("Farmers market", "leaf"),
        ("Yoga with Priya", "yoga"),
        ("Evening walk", "run"),
        ("Product launch", "flag"),
        ("Flight to Lisbon", "plane"),
        ("Dentist", "tooth"),
        ("Mom’s birthday", "cake"),
        ("Wrap Idris’s present", "gift"),
        ("Call Grandma", "phone"),
        ("Pay rent", "money"),
    ])
    func english(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    @Test(arguments: [
        ("팀 회의", "people"),
        ("점심 약속", "fork"),
        ("요가 수업", "yoga"),
        ("치과", "tooth"),
        ("엄마 생일", "cake"),
        ("공항 가기", "plane"),
        ("장보기", "cart"),
        ("동물병원", "paw"),
    ])
    func korean(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    @Test(arguments: [
        ("歯医者", "tooth"),
        ("歯医者を予約", "tooth"),
        ("ランチ", "fork"),
        ("田中さんと夕食", "fork"),
        ("週次定例ミーティング", "people"),
        ("打ち合わせ", "people"),
        ("ジム", "dumbbell"),
        ("美咲とカフェ", "cup"),
        ("忘年会", "drink"),
        ("母の誕生日", "cake"),
        ("大輝のプレゼントを包む", "gift"),
        ("新製品のプレゼン", "present"),
        ("羽田空港", "plane"),
        ("新幹線で大阪へ", "train"),
        ("美容院", "scissors"),
        ("動物病院", "paw"),
        ("病院", "cross"),
        ("英語の授業", "book"),
        ("ベランダの電気を直す", "wrench"),
        ("ＭＴＧ", "people"),
    ])
    func japanese(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    @Test(arguments: [
        // Simplified
        ("健身房", "dumbbell"),
        ("和小杨喝咖啡", "cup"),
        ("团队例会", "people"),
        ("周五晚餐", "fork"),
        ("妈妈生日", "cake"),
        ("预约牙医", "tooth"),
        ("去医院体检", "cross"),
        ("宠物医院", "paw"),
        ("订去里斯本的机票", "plane"),
        ("坐高铁回家", "train"),
        ("去超市买菜", "cart"),
        ("修阳台灯", "wrench"),
        ("理发", "scissors"),
        // Traditional
        ("健身房會員續約", "dumbbell"),
        ("團隊週會", "people"),
        ("預約看牙醫", "tooth"),
        ("打電話給阿嬤", "phone"),
        ("看電影", "film"),
        ("上瑜伽課", "yoga"),
    ])
    func chinese(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    @Test(arguments: [
        ("Abendessen mit Anna", "fork"),
        ("Zahnarzttermin", "tooth"),
        ("Hausarzt", "cross"),
        ("Tierarzt mit Bello", "paw"),
        ("Geburtstagsfeier bei Tom", "cake"),
        ("Fußballtraining", "ball"),
        ("FUSSBALL", "ball"),
        ("Krafttraining", "dumbbell"),
        ("Fitnessstudio", "dumbbell"),
        ("Friseurtermin", "scissors"),
        ("Flug nach Berlin", "plane"),
        ("Zug nach München", "train"),
        ("Besprechung mit dem Team", "people"),
        ("Kaffee mit Sam", "cup"),
        ("Feierabendbier", "drink"),
        ("Wocheneinkauf", "cart"),
        ("Oma anrufen", "phone"),
        ("Steuererklärung", "money"),
        ("Abendspaziergang", "run"),
        ("Dienstreise nach Köln", "suitcase"),
    ])
    func german(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    @Test(arguments: [
        ("Dîner avec Léa", "fork"),
        ("Déjeuner d’équipe", "people"),
        ("Petit-déj avec Paul", "fork"),
        ("Réunion d’équipe", "people"),
        ("Anniversaire de maman", "cake"),
        ("Apéro avec les copains", "drink"),
        ("Dentiste", "tooth"),
        ("RDV médecin", "cross"),
        ("Coiffeur", "scissors"),
        ("Vol pour Lisbonne", "plane"),
        ("Faire les courses", "cart"),
        ("Salle de sport", "dumbbell"),
        ("Piscine", "wave"),
        ("Cours de piano", "book"),
        ("Emballer le cadeau d’Idris", "gift"),
        ("Visio avec le client", "video"),
    ])
    func french(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    @Test(arguments: [
        // Spain
        ("Cena con Marco", "fork"),
        ("Comida con mis padres", "fork"),
        ("Reunión de equipo", "people"),
        ("Cumpleaños de mamá", "cake"),
        ("Cita con el dentista", "tooth"),
        ("Médico de cabecera", "cross"),
        ("Peluquería", "scissors"),
        ("Gimnasio", "dumbbell"),
        ("Vuelo a Lisboa", "plane"),
        ("Hacer la compra", "cart"),
        ("Cañas con Lucía", "drink"),
        // Mexico
        ("Junta con el cliente", "people"),
        ("Tacos con los primos", "fork"),
        ("Unas chelas", "drink"),
        ("Ir al súper", "cart"),
        ("Alberca", "wave"),
        ("Manejar a Puebla", "car"),
        ("Pagar la renta", "money"),
    ])
    func spanish(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: nil) == icon)
    }

    @Test(arguments: [
        ("Cena con Marco", "fork"),
        ("Pranzo con Giulia", "fork"),
        ("Riunione del team", "people"),
        ("Compleanno della mamma", "cake"),
        ("Dentista", "tooth"),
        ("Visita medica", "cross"),
        ("Visita alla nonna", "pin"),
        ("Palestra", "dumbbell"),
        ("Parrucchiere", "scissors"),
        ("Volo per Roma", "plane"),
        ("Treno per Milano", "train"),
        ("Fare la spesa", "cart"),
        ("Aperitivo con Sara", "drink"),
        ("Caffè con Sara", "cup"),
        ("Partita di calcetto", "ball"),
    ])
    func italian(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    @Test(arguments: [
        ("Corte de cabelo", "scissors"),
        ("Almoço com a Bia", "fork"),
        ("Jantar de família", "fork"),
        ("Reunião do time", "people"),
        ("Aniversário da mãe", "cake"),
        ("Dentista", "tooth"),
        ("Consulta médica", "cross"),
        ("Academia", "dumbbell"),
        ("Pelada com a galera", "ball"),
        ("Voo para Lisboa", "plane"),
        ("Happy hour", "drink"),
        ("Ioga com a Carol", "yoga"),
        ("Pagar o boleto", "money"),
        ("Feira", "leaf"),
    ])
    func portuguese(title: String, icon: String) {
        #expect(IconGuesser.guess(title: title, category: CalCategory.personalID) == icon)
    }

    /// Words that look like keywords of some language but aren't meant so in the title.
    @Test(arguments: [
        ("The plan", "cup"),             // French "thé" isn't a keyword: it'd be English "the"
        ("Chat with Sam", "paw"),        // French "chat" (cat) isn't either
        ("Super Bowl", "cart"),          // Spanish "súper"
        ("Unas horas libres", "scissors"), // Spanish "uñas"/"unas"
        ("Preise vergleichen", "suitcase"), // German "-reise"
        ("Tisch buchen", "book"),        // German "Buch" + "en"
        ("Laufende Projekte", "run"),    // German "Lauf-"
        ("Hundert Jahre", "paw"),        // German "Hund"
        ("Ausflug", "plane"),            // German "Flug" inside a word
        ("Revisión del coche", "book"),  // Spanish "revisión" isn't French "révision"
        ("修改方案", "wrench"),            // Chinese 修改 is editing, not repair
        ("海外出張", "wave"),              // Japanese 海外 (abroad) isn't the sea
        ("パーティー", "cup"),             // Japanese ティー inside パーティー
        ("飯田さん", "fork"),              // Japanese surname 飯田
        ("酒店入住", "drink"),             // Chinese 酒店 is a hotel
    ])
    func noFalseFriend(title: String, wrong: String) {
        #expect(IconGuesser.guess(title: title, category: nil) != wrong)
    }

    @Test func otherLanguagesMatchWhateverTheDeviceLanguage() {
        // Nothing depends on the device language: the same title gets the same icon.
        #expect(IconGuesser.guess(title: "Abendessen mit Anna", category: nil) == "fork")
        #expect(IconGuesser.guess(title: "점심 Abendessen", category: nil) == "fork")
    }

    @Test func normalizeFoldsLatinAccentsOnly() {
        #expect(IconGuesser.normalize("Dîner ÇA Cumpleaños Fußball") == "diner ca cumpleanos fussball")
        #expect(IconGuesser.normalize("ＭＴＧ") == "mtg")
        #expect(IconGuesser.normalize("Mom’s") == "mom's")
        // Kana voicing marks and Hangul stay as typed.
        #expect(IconGuesser.normalize("ジム パーティー") == "ジム パーティー")
        #expect(IconGuesser.normalize("생일 파티") == "생일 파티")
    }

    /// Every table names icons of the rule order, and the order covers each rule icon once.
    @Test func tablesUseKnownIcons() {
        #expect(Set(IconGuesser.order).count == IconGuesser.order.count)
        #expect(Set(IconGuesser.order).isSubset(of: Set(IconGuesser.pickable)))
        for table in IconKeywords.wordTables {
            let unknown = Set(table.words.keys).subtracting(IconGuesser.order)
            #expect(unknown.isEmpty, "\(table.language): \(unknown)")
        }
        for table in IconKeywords.textTables {
            let unknown = Set(table.patterns.keys).subtracting(IconGuesser.order)
            #expect(unknown.isEmpty, "\(table.language): \(unknown)")
        }
        for rule in IconGuesser.rules {
            #expect((try? NSRegularExpression(pattern: rule.pattern)) != nil, "\(rule.icon)")
        }
    }

    /// The sample titles in each shipped language get the icon their English title gets (where
    /// the English title has one), except the translations that drop the keyword.
    @Test(arguments: ["de", "fr", "es", "it", "pt-BR", "ja", "zh-Hans", "zh-Hant", "ko"])
    func sampleTitlesMatchTheirEnglishIcon(language: String) {
        let locale = Locale(identifier: language)
        // English verbs the English table reads as nouns: "Book the dentist" is book and "Return
        // library books" shopping, where the translations get the dentist and the library.
        let englishMisses: Set<String> = ["Book the dentist", "Return library books"]
        let skipped: Set<String> = [
            "de|Reply to Mateo’s email",         // "zurückschreiben": no "mail"
            "fr|Renew gym membership",           // "la salle": too vague alone
            "fr|Farmers market",                 // "Marché": a market
            "es|Farmers market",                 // "Mercado local": a market
            "pt-BR|Pick up dry cleaning", "ja|Pick up dry cleaning",
            "zh-Hans|Pick up dry cleaning", "zh-Hant|Pick up dry cleaning", "ko|Pick up dry cleaning",
            // "revisión"/"revisione"/"revisão" also mean a check-up or a car service
            "es|Design review", "it|Design review", "pt-BR|Design review",
        ]
        var mismatches: [String] = []
        for title in SampleData.titles {
            let english = IconGuesser.guess(title: title, category: nil)
            guard english != IconGuesser.fallbackIcon, !englishMisses.contains(title),
                  !skipped.contains("\(language)|\(title)") else { continue }
            let translated = SampleData.translate(title, locale)
            let icon = IconGuesser.guess(title: translated, category: nil)
            if icon != english { mismatches.append("\(translated): \(icon), want \(english)") }
        }
        #expect(mismatches.isEmpty, "\(mismatches)")
    }

    @Test func caseInsensitive() {
        #expect(IconGuesser.guess(title: "GYM", category: nil) == "dumbbell")
    }

    @Test func wordBoundaries() {
        #expect(IconGuesser.guess(title: "Run club", category: nil) == "run")
        #expect(IconGuesser.guess(title: "Brunch", category: nil) == "fork") // "run" needs a word start
    }

    @Test func fallsBackToCategory() {
        #expect(IconGuesser.guess(title: "Zxqv", category: CalCategory.workID) == "laptop")
        #expect(IconGuesser.guess(title: "", category: CalCategory.healthID) == "leaf")
        #expect(IconGuesser.guess(title: "Zxqv", category: "custom") == "cal")
        #expect(IconGuesser.guess(title: "Zxqv", category: nil) == "cal")
    }

    @Test func autoIconOnEvents() {
        var e = CalEvent(title: "Team sync", start: .now, end: .now, categoryID: CalCategory.workID)
        #expect(e.resolvedIconName == "people")
        e.iconName = "star"; e.iconIsAuto = false
        #expect(e.resolvedIconName == "star")
    }

    /// The guess runs on every keystroke: 1,000 guesses of a long title with no keyword (every
    /// rule runs) stay well under a frame budget per guess.
    @Test func guessIsFast() {
        let clock = ContinuousClock()
        _ = IconGuesser.guess(title: "warm-up", category: nil)
        let elapsed = clock.measure {
            for _ in 0..<1000 { _ = IconGuesser.guess(title: "Zxqv qwerty with Ana near the old harbour", category: nil) }
        }
        #expect(elapsed < .milliseconds(1000), "\(elapsed)")
    }
}
