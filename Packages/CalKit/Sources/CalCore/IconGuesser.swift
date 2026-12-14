import Foundation

/// Picks an icon for an event from its title (EN + KO keywords), as in the prototype's `KEYS` table.
/// Icon names match the CalDesign icon set (`CalIcon`).
public enum IconGuesser {
    /// Icons offered in the editor's icon picker, in display order.
    public static let pickable: [String] = [
        "people", "video", "laptop", "code", "briefcase", "pen", "mail", "chat", "phone", "money",
        "present", "mic", "flag", "fork", "cup", "drink", "cake", "gift", "heart", "star",
        "music", "film", "ticket", "camera", "dumbbell", "run", "pulse", "yoga", "ball", "bike",
        "wave", "leaf", "cross", "pill", "tooth", "scissors", "paw", "plane", "suitcase", "train",
        "car", "pin", "cart", "bag", "book", "cap", "home", "wrench", "bed", "moon", "cal",
    ]

    /// Fallback icon per built-in category when no keyword matches.
    public static let categoryIcons: [CalCategory.ID: String] = [
        CalCategory.workID: "laptop",
        CalCategory.personalID: "heart",
        CalCategory.homeID: "home",
        CalCategory.healthID: "leaf",
    ]

    /// Icon used when nothing else applies (custom categories, empty titles).
    public static let fallbackIcon = "cal"

    /// First keyword rule that matches the lower-cased title wins; else the category's icon.
    public static func guess(title: String, category: CalCategory.ID?) -> String {
        let text = title.lowercased()
        if !text.isEmpty {
            let range = NSRange(text.startIndex..., in: text)
            for (icon, regex) in compiled where regex.firstMatch(in: text, range: range) != nil {
                return icon
            }
        }
        return category.flatMap { categoryIcons[$0] } ?? fallbackIcon
    }

    /// Ordered keyword rules (icon, pattern). Order matters: earlier rules win.
    ///
    /// English words match whole words only ("eat" doesn't match "theater", "bar" not "barber"),
    /// with an optional plural; a trailing `*` in `english` makes a stem ("meditat*"), and `_`
    /// stands for an optional space or hyphen. Korean has no word breaks, so its patterns are
    /// plain, with look-arounds for common false friends (약속/예약/요약 aren't medicine, 기술
    /// isn't 술).
    public static let rules: [(icon: String, pattern: String)] = [
        rule("yoga", "yoga pilates meditat* stretch* breath*", "요가|필라테스|명상|스트레칭"),
        rule("leaf", "farmers_market garden* park hike hiking plant*", "정원|등산"),
        rule("run", "run running jog* marathon walk walking steps 5k 10k", "러닝|달리기|조깅|마라톤|산책"),
        rule("ball", "soccer football tennis padel basketball golf match", "축구|테니스|농구|골프"),
        rule("present", "presentation demo pitch keynote", "발표|데모"),
        rule("mic", "podcast recording karaoke speech", "노래방|녹음"),
        rule("flag", "deadline due launch release milestone ship", "마감|출시"),
        rule("video", "zoom webinar video facetime google_meet", "화상"),
        rule("people", "meet* sync stand_up 1:1 one_on_one review interview* retro kick_off check_in workshop team", "회의|미팅|면담|면접"),
        rule("code", "code coding deploy* bug sprint pr", "개발|배포"),
        rule("laptop", "deep_work focus work_block write_up", "작업|집중"),
        rule("fork", "lunch dinner brunch breakfast restaurant eat", "점심|저녁|아침|식사|브런치|맛집"),
        rule("cup", "coffee tea cafe café morning_routine break", "커피|카페|티타임"),
        rule("drink", "drinks bar wine beer cocktail* pub", "(?:^|\\s)술|회식|와인|맥주"),
        rule("cake", "birthday bday anniversary party", "생일|기념일|파티"),
        rule("gift", "gift present wrap", "선물"),
        rule("dumbbell", "gym workout lift training pt crossfit strength", "헬스|운동"),
        rule("pulse", "cardio race hiit spin_class", nil),
        rule("bike", "bike biking cycl* ride spin", "자전거|라이딩"),
        rule("wave", "swim* pool beach surf*", "수영|바다"),
        rule("plane", "flight fly airport boarding", "비행|공항"),
        rule("suitcase", "trip travel* vacation holiday hotel pack packing", "여행|휴가|호텔|짐"),
        rule("train", "train commute metro subway tram ktx srt", "기차|지하철"),
        rule("car", "drive driving car pick_up drop_off uber taxi", "운전|픽업|세차"),
        rule("cart", "grocer* supermarket market costco", "장보기|마트"),
        rule("bag", "shop shopping mall buy store return ikea", "쇼핑|구매|반품"),
        rule("pin", "visit viewing open_house tour", "방문|투어"),
        rule("book", "read reading study class lecture library homework book", "공부|독서|수업|도서관|강의"),
        rule("cap", "exam graduat* school course test", "시험|학교|졸업"),
        rule("tooth", "dentist dental", "치과"),
        rule("cross", "doctor hospital clinic checkup check_up appointment", "병원|진료|검진"),
        rule("pill", "meds medicine pharmacy vitamin*", "(?<![예요계절])약(?!속)"),
        rule("scissors", "haircut salon barber nails", "미용실|헤어"),
        rule("paw", "dog cat vet pet puppy", "강아지|고양이|산책시키"),
        rule("music", "concert music piano guitar band choir gig", "콘서트|공연|피아노|기타"),
        rule("film", "movie cinema film", "영화"),
        rule("ticket", "show theater theatre musical ticket", "연극|뮤지컬|티켓"),
        rule("camera", "photo* shoot", "사진|촬영"),
        rule("mail", "email mail newsletter invoice", "메일|이메일"),
        rule("chat", "chat message text dm reply", "연락|답장"),
        rule("phone", "call phone ring", "전화|통화"),
        rule("money", "pay rent bill tax bank budget salary", "결제|월세|세금|은행|가계부"),
        rule("wrench", "fix repair plumber maintenance install*", "수리|설치"),
        rule("home", "clean cleaning laundry chores move moving tidy vacuum", "청소|빨래|이사(?![님회])|정리"),
        rule("bed", "sleep nap rest bedtime", "낮잠|수면|휴식"),
        rule("pen", "write writing draft journal sign essay", "글쓰기|일기|작성"),
        rule("heart", "date love family mom dad grandma grandpa", "데이트|가족|엄마|아빠|할머니"),
        rule("briefcase", "office client conference business", "출근|고객|출장"),
    ]

    /// Builds one rule's pattern from English words (see `rules`) and a Korean pattern.
    static func rule(_ icon: String, _ english: String, _ korean: String?) -> (icon: String, pattern: String) {
        let words = english.split(separator: " ").map { token -> String in
            var word = String(token)
            let isStem = word.hasSuffix("*")
            if isStem { word.removeLast() }
            let escaped = NSRegularExpression.escapedPattern(for: word).replacingOccurrences(of: "_", with: "[ -]?")
            return isStem ? escaped + "\\w*" : escaped + "(?:s|es)?"
        }
        var pattern = "\\b(?:" + words.joined(separator: "|") + ")\\b"
        if let korean { pattern += "|" + korean }
        return (icon, pattern)
    }

    private static let compiled: [(String, NSRegularExpression)] = rules.map {
        ($0.icon, try! NSRegularExpression(pattern: $0.pattern))
    }
}
