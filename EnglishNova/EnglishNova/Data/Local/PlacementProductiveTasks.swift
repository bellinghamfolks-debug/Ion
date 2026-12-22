import Foundation

/// The optional speaking and writing parts of the placement test, chosen for
/// the level the multiple-choice part points to.
enum PlacementProductiveTasks {
    struct Speaking {
        let readAloud: String
        let questionEn: String
        let questionAr: String
    }

    struct Writing {
        let taskEn: String
        let taskAr: String
        let minimumWords: Int
    }

    static func speaking(for level: CEFRLevel) -> Speaking {
        switch level {
        case .a0:
            return .init(readAloud: "Hello. My name is Sara. I am from Riyadh.",
                         questionEn: "What is your name, and where are you from?",
                         questionAr: "ما اسمك، ومن أين أنت؟")
        case .a1:
            return .init(readAloud: "I get up at seven, have breakfast with my family and go to work by bus.",
                         questionEn: "Tell me about your normal day.",
                         questionAr: "حدّثني عن يومك المعتاد.")
        case .a2:
            return .init(readAloud: "Last weekend we visited my grandparents, and in the evening we had dinner at a new restaurant.",
                         questionEn: "What did you do last weekend?",
                         questionAr: "ماذا فعلت في عطلة نهاية الأسبوع الماضية؟")
        case .b1:
            return .init(readAloud: "Although I enjoy my job, I would like to find a position that gives me more time with my family.",
                         questionEn: "Describe a goal you have for the next year and how you plan to reach it.",
                         questionAr: "صف هدفًا لك للعام القادم وكيف تخطط لتحقيقه.")
        case .b2:
            return .init(readAloud: "Working from home offers flexibility, but it can blur the line between professional and personal life.",
                         questionEn: "Do you think technology has made people's lives better or worse? Explain why.",
                         questionAr: "هل جعلت التقنية حياة الناس أفضل أم أسوأ؟ اشرح السبب.")
        case .c1:
            return .init(readAloud: "While the findings are encouraging, they should be interpreted with caution until they are replicated on a larger scale.",
                         questionEn: "Some say cities should ban private cars from their centres. Discuss the arguments on both sides.",
                         questionAr: "يرى بعضهم أن على المدن منع السيارات الخاصة من وسطها. ناقش حجج الطرفين.")
        }
    }

    static func writing(for level: CEFRLevel) -> Writing {
        switch level {
        case .a0:
            return .init(taskEn: "Write two or three sentences about yourself: your name, your city and what you like.",
                         taskAr: "اكتب جملتين أو ثلاثًا عن نفسك: اسمك ومدينتك وما تحب.", minimumWords: 8)
        case .a1:
            return .init(taskEn: "Write a short message to a friend inviting them to your house this weekend.",
                         taskAr: "اكتب رسالة قصيرة لصديق تدعوه فيها إلى بيتك في نهاية الأسبوع.", minimumWords: 20)
        case .a2:
            return .init(taskEn: "Write about your last holiday: where you went, what you did and how you felt.",
                         taskAr: "اكتب عن آخر إجازة لك: أين ذهبت وماذا فعلت وكيف شعرت.", minimumWords: 35)
        case .b1:
            return .init(taskEn: "Write an email to a friend recommending a place in your city and explaining why they should visit it.",
                         taskAr: "اكتب بريدًا لصديق تنصحه فيه بمكان في مدينتك وتشرح لماذا يزوره.", minimumWords: 50)
        case .b2:
            return .init(taskEn: "Give your opinion: what are the advantages and disadvantages of working from home?",
                         taskAr: "أبدِ رأيك: ما مزايا العمل من المنزل وعيوبه؟", minimumWords: 70)
        case .c1:
            return .init(taskEn: "Should universities be free for everyone? Present a balanced argument and reach a conclusion.",
                         taskAr: "هل ينبغي أن تكون الجامعات مجانية للجميع؟ اعرض حجة متوازنة ثم خلاصة.", minimumWords: 90)
        }
    }

    /// Reading aloud on the device: how closely the recognised speech matches
    /// the sentence, and the speaking rate, turned into a level near the estimate.
    static func readAloudLevel(target: String, recognised: String, seconds: Double, estimated: CEFRLevel) -> (level: CEFRLevel, score: Double) {
        let accuracy = StringSimilarity.score(target, recognised)
        let words = Double(target.split(separator: " ").count)
        let perMinute = seconds > 0 ? words / seconds * 60 : 0
        // Natural reading is roughly 100–160 words a minute; very slow reading costs a little.
        let pace = perMinute >= 90 ? 1.0 : perMinute >= 60 ? 0.92 : 0.8
        let score = max(0, min(1, accuracy * pace))
        let steps = score >= 0.85 ? 0 : score >= 0.7 ? 1 : score >= 0.5 ? 2 : 3
        let index = max(0, (CEFRLevel.allCases.firstIndex(of: estimated) ?? 0) - steps)
        return (CEFRLevel.allCases[index], score)
    }
}
