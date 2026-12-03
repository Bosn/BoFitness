import Foundation

struct ExerciseDefinition: Codable, Identifiable, Equatable {
    var id: String
    var names: [String: String]
    var primaryMuscle: Muscle
    var secondaryMuscles: [Muscle]
    var convention: WeightConvention
    var aliases: [String]
    var referenceWeights: [Double]

    func name(language: String) -> String {
        let prefix = language.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first
        let code = prefix == "zh" ? "zh-Hans" : String(prefix ?? "zh")
        return names[code] ?? names["zh-Hans"] ?? names["en"] ?? id
    }

    func matches(query: String) -> Bool {
        let terms = Self.normalized(query)
        guard !terms.isEmpty else { return true }
        return (Array(names.values) + aliases + [id]).contains {
            Self.normalized($0).contains(terms)
        }
    }

    private static func normalized(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                  locale: Locale(identifier: "en_US_POSIX"))
        return folded.unicodeScalars.filter(CharacterSet.alphanumerics.contains).map(String.init).joined()
    }

    fileprivate init(_ id: String, _ primary: Muscle, _ secondary: [Muscle], _ convention: WeightConvention,
                     _ refs: [Double], _ en: String, _ zh: String, _ ja: String, _ ko: String, _ aliases: [String]) {
        self.id = id
        self.primaryMuscle = primary
        self.secondaryMuscles = secondary
        self.convention = convention
        self.referenceWeights = refs
        self.names = ["en": en, "zh-Hans": zh, "ja": ja, "ko": ko]
        self.aliases = aliases
    }

    init(customName: String, primaryMuscle: Muscle, convention: WeightConvention) {
        id = "custom-" + UUID().uuidString.lowercased()
        names = ["en": customName, "zh-Hans": customName, "ja": customName, "ko": customName]
        self.primaryMuscle = primaryMuscle
        self.convention = convention
        secondaryMuscles = []
        aliases = []
        referenceWeights = []
    }
}

enum ExerciseCatalog {
    static let bundled: [ExerciseDefinition] = [
        .init("barbell-bench-press", .chest, [.triceps, .shoulders], .includingBar, [10, 15, 20],
              "Barbell Bench Press", "杠铃卧推", "バーベルベンチプレス", "바벨 벤치 프레스", ["平板卧推", "BB bench press", "flat bench"]),
        .init("dumbbell-bench-press", .chest, [.triceps], .perDumbbell, [2, 4, 5],
              "Dumbbell Bench Press", "哑铃卧推", "ダンベルベンチプレス", "덤벨 벤치 프레스", ["DB bench", "平板哑铃卧推"]),
        .init("incline-dumbbell-press", .chest, [.triceps, .shoulders], .perDumbbell, [2, 4, 5],
              "Incline Dumbbell Press", "上斜哑铃卧推", "インクラインダンベルプレス", "인클라인 덤벨 프레스", ["incline DB bench", "上胸卧推"]),
        .init("machine-chest-press", .chest, [.triceps], .machineDisplay, [5, 7.5, 10],
              "Machine Chest Press", "器械推胸", "チェストプレスマシン", "머신 체스트 프레스", ["chest press", "seated press", "坐姿推胸"]),
        .init("pec-deck", .chest, [], .machineDisplay, [5, 7.5, 10],
              "Pec Deck Fly", "蝴蝶机夹胸", "ペックデックフライ", "펙 덱 플라이", ["pec fly", "pectoral machine", "pec deck", "器械飞鸟", "butterfly"]),
        .init("cable-fly", .chest, [], .machineDisplay, [2.5, 5],
              "Cable Fly", "绳索夹胸", "ケーブルフライ", "케이블 플라이", ["cable crossover", "龙门架夹胸"]),
        .init("push-up", .chest, [.triceps, .shoulders], .bodyweight, [],
              "Push-up", "俯卧撑", "腕立て伏せ", "푸시업", ["pushup", "伏地挺身"]),
        .init("triceps-pushdown", .triceps, [], .machineDisplay, [2.5, 5, 7.5],
              "Cable Triceps Pushdown", "绳索下压", "トライセプスプレスダウン", "케이블 트라이셉스 푸시다운", ["rope pushdown", "tricep pressdown", "肱三头肌下压", "三头下压"]),
        .init("overhead-triceps-extension", .triceps, [], .externalLoad, [2, 4, 5],
              "Overhead Triceps Extension", "过顶臂屈伸", "オーバーヘッドトライセプスエクステンション", "오버헤드 트라이셉스 익스텐션", ["颈后臂屈伸", "two-hand dumbbell extension"]),
        .init("dip", .triceps, [.chest], .bodyweight, [],
              "Parallel Bar Dip", "双杠臂屈伸", "ディップス", "딥스", ["dips", "双杠"]),
        .init("lat-pulldown", .back, [.biceps], .machineDisplay, [7.5, 10, 12.5],
              "Lat Pulldown", "高位下拉", "ラットプルダウン", "랫 풀다운", ["lat pull down", "lat machine", "背阔肌下拉"]),
        .init("seated-cable-row", .back, [.biceps], .machineDisplay, [5, 7.5, 10],
              "Seated Cable Row", "坐姿绳索划船", "シーテッドケーブルロー", "시티드 케이블 로우", ["low row", "pulley row", "seated row", "低位划船"]),
        .init("one-arm-dumbbell-row", .back, [.biceps], .perDumbbell, [2, 4, 5],
              "One-arm Dumbbell Row", "单臂哑铃划船", "ワンハンドダンベルロー", "원 암 덤벨 로우", ["DB row", "单手划船"]),
        .init("barbell-row", .back, [.biceps], .includingBar, [10, 15, 20],
              "Bent-over Barbell Row", "杠铃俯身划船", "ベントオーバーバーベルロー", "벤트 오버 바벨 로우", ["BB row", "杠铃划船"]),
        .init("pull-up", .back, [.biceps], .bodyweight, [],
              "Pull-up", "引体向上", "懸垂", "풀업", ["pullup", "正手引体"]),
        .init("dumbbell-curl", .biceps, [.forearms], .perDumbbell, [2, 3, 4],
              "Dumbbell Biceps Curl", "哑铃弯举", "ダンベルカール", "덤벨 컬", ["DB curl", "肱二头肌弯举"]),
        .init("hammer-curl", .biceps, [.forearms], .perDumbbell, [2, 3, 4],
              "Hammer Curl", "锤式弯举", "ハンマーカール", "해머 컬", ["锤举", "neutral grip curl"]),
        .init("ez-bar-wide-grip-curl", .biceps, [.forearms], .includingBar, [5, 10],
              "Fixed EZ-Bar Curl (Wide Grip)", "EZ 固定曲杆弯举（宽握）", "固定式EZバーカール（ワイドグリップ）", "고정형 EZ바 컬 (와이드 그립)",
              ["wide grip barbell curl", "wide grip ez bar curl", "fixed ez bar curl", "宽握杠铃二头弯举", "宽握曲杆弯举", "杠铃二头弯举", "杠铃弯举", "固定曲杆弯举"]),
        .init("ez-bar-close-grip-curl", .biceps, [.forearms], .includingBar, [5, 10],
              "Fixed EZ-Bar Curl (Close Grip)", "EZ 固定曲杆弯举（窄握）", "固定式EZバーカール（ナローグリップ）", "고정형 EZ바 컬 (클로즈 그립)",
              ["close grip barbell curl", "narrow grip ez bar curl", "fixed ez bar curl", "窄握杠铃二头弯举", "窄握曲杆弯举", "杠铃二头弯举", "杠铃弯举", "固定曲杆弯举"]),
        .init("preacher-curl", .biceps, [], .machineDisplay, [2.5, 5],
              "Machine Preacher Curl", "器械牧师凳弯举", "マシンプリーチャーカール", "머신 프리처 컬", ["biceps curl machine", "arm curl", "托臂弯举", "二头弯举机"]),
        .init("barbell-squat", .legs, [.glutes, .core], .includingBar, [10, 15, 20],
              "Barbell Back Squat", "杠铃深蹲", "バーベルバックスクワット", "바벨 백 스쿼트", ["back squat", "颈后深蹲"]),
        .init("goblet-squat", .legs, [.glutes], .externalLoad, [4, 6, 8],
              "Goblet Squat", "高脚杯深蹲", "ゴブレットスクワット", "고블릿 스쿼트", ["杯式深蹲"]),
        .init("leg-press", .legs, [.glutes], .machineDisplay, [10, 15, 20],
              "Leg Press", "腿举", "レッグプレス", "레그 프레스", ["seated leg press", "sled press", "倒蹬", "蹬腿"]),
        .init("leg-extension", .legs, [], .machineDisplay, [5, 7.5, 10],
              "Leg Extension", "坐姿腿屈伸", "レッグエクステンション", "레그 익스텐션", ["quadriceps extension", "伸膝", "腿伸展"]),
        .init("leg-curl", .legs, [], .machineDisplay, [5, 7.5, 10],
              "Machine Leg Curl", "器械腿弯举", "レッグカール", "레그 컬", ["hamstring curl", "seated leg curl", "lying leg curl", "腿后勾"]),
        .init("romanian-deadlift", .legs, [.glutes, .back], .includingBar, [10, 15, 20],
              "Romanian Deadlift", "罗马尼亚硬拉", "ルーマニアンデッドリフト", "루마니안 데드리프트", ["RDL", "罗马硬拉"]),
        .init("dumbbell-shoulder-press", .shoulders, [.triceps], .perDumbbell, [2, 3, 4],
              "Dumbbell Shoulder Press", "哑铃推肩", "ダンベルショルダープレス", "덤벨 숄더 프레스", ["DB shoulder press", "坐姿哑铃推举"]),
        .init("machine-shoulder-press", .shoulders, [.triceps], .machineDisplay, [5, 7.5, 10],
              "Machine Shoulder Press", "器械推肩", "ショルダープレスマシン", "머신 숄더 프레스", ["shoulder press machine", "肩部推举机"]),
        .init("lateral-raise", .shoulders, [], .perDumbbell, [1, 2, 3],
              "Dumbbell Lateral Raise", "哑铃侧平举", "ダンベルサイドレイズ", "덤벨 레터럴 레이즈", ["side raise", "飞肩"]),
        .init("reverse-pec-deck", .shoulders, [.back], .machineDisplay, [2.5, 5, 7.5],
              "Reverse Pec Deck", "反向蝴蝶机飞鸟", "リバースペックデック", "리버스 펙 덱", ["rear delt fly", "reverse fly", "后束飞鸟"]),
        .init("face-pull", .shoulders, [.back], .machineDisplay, [2.5, 5],
              "Face Pull", "绳索面拉", "フェイスプル", "페이스 풀", ["cable face pull", "面拉"]),
        .init("crunch", .core, [], .bodyweight, [],
              "Crunch", "卷腹", "クランチ", "크런치", ["abdominal crunch", "腹部卷曲"]),
        .init("hanging-knee-raise", .core, [], .bodyweight, [],
              "Hanging Knee Raise", "悬垂提膝", "ハンギングニーレイズ", "행잉 니 레이즈", ["knee raise", "悬垂举膝"]),
        .init("hip-thrust", .glutes, [.legs], .includingBar, [10, 15, 20],
              "Barbell Hip Thrust", "杠铃臀推", "バーベルヒップスラスト", "바벨 힙 쓰러스트", ["hip thrust", "臀冲"]),
        .init("glute-bridge", .glutes, [.legs], .bodyweight, [],
              "Glute Bridge", "臀桥", "グルートブリッジ", "글루트 브리지", ["floor bridge"]),
        .init("calf-raise", .calves, [], .machineDisplay, [5, 7.5, 10],
              "Machine Calf Raise", "器械提踵", "カーフレイズマシン", "머신 카프 레이즈", ["standing calf raise", "calf machine", "小腿提踵"]),
        .init("wrist-curl", .forearms, [], .perDumbbell, [1, 2, 3],
              "Dumbbell Wrist Curl", "哑铃腕弯举", "ダンベルリストカール", "덤벨 리스트 컬", ["forearm curl", "腕屈伸"])
    ]
}
