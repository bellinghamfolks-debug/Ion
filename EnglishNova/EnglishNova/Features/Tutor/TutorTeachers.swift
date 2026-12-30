import SwiftUI

/// The teachers a learner can call. Ids match the server; each keeps one voice, accent and way of teaching.
enum CallTeacher: String, CaseIterable, Identifiable {
    case emma, daniel, sophie, james, olivia, ryan
    var id: String { rawValue }

    var name: String { rawValue.capitalized }

    var accent: String {
        switch self {
        case .emma, .daniel, .ryan: return LE("لكنة أمريكية", "American accent")
        case .sophie, .james: return LE("لكنة بريطانية", "British accent")
        case .olivia: return LE("لكنة أسترالية", "Australian accent")
        }
    }

    var about: String {
        switch self {
        case .emma: return LE("هادئة وصبورة، ومناسبة جدًا للمبتدئين", "Calm and patient; excellent for beginners")
        case .daniel: return LE("منظّم، يشرح القواعد بأمثلة بسيطة", "Organised; explains grammar with simple examples")
        case .sophie: return LE("مرحة وفضولية، تسألك كثيرًا وتحب السفر", "Cheerful and curious; asks a lot and loves travel")
        case .james: return LE("دقيق ومهني، للمقابلات والعمل والاختبارات", "Precise and professional; for interviews, work and exams")
        case .olivia: return LE("ودودة، تعلّمك الكلام كما يقوله الناس فعلًا", "Friendly; teaches the way people really talk")
        case .ryan: return LE("نشيط، يحوّل التدريب إلى ألعاب سريعة", "Energetic; turns practice into quick games")
        }
    }

    /// The closest recorded voice, for hearing the teacher before the call.
    var sampleVoice: String {
        switch self {
        case .emma: return "us-female"
        case .daniel: return "us-male"
        case .sophie: return "uk-female"
        case .james: return "uk-male"
        case .olivia: return "au-female"
        case .ryan: return "young-male"
        }
    }

    var greeting: String {
        switch self {
        case .emma: return "Hi, I'm Emma. Take your time, there's no hurry with me."
        case .daniel: return "Hello, I'm Daniel. Bring me your trickiest question."
        case .sophie: return "Hello, I'm Sophie! Tell me something about your day."
        case .james: return "Good to meet you. I'm James. Shall we get to work?"
        case .olivia: return "Hey, I'm Olivia. Let's just have a chat and see where it goes."
        case .ryan: return "Hey there, Ryan here. Ready for a quick game?"
        }
    }
}

enum CallMode: String, CaseIterable, Identifiable {
    case `class`, free, lesson, roleplay, debate, interview, pronunciation, review
    var id: String { rawValue }

    var title: String {
        switch self {
        case .class: return LE("حصة كاملة مخططة", "A full planned class")
        case .free: return LE("محادثة حرة", "Free conversation")
        case .lesson: return LE("تدريب على الدرس الحالي", "Practise the current lesson")
        case .roleplay: return LE("تمثيل موقف من الحياة", "Role-play a real situation")
        case .debate: return LE("نقاش ورأي مخالف", "Debate")
        case .interview: return LE("مقابلة كاملة", "A full interview")
        case .pronunciation: return LE("تدريب على النطق", "Pronunciation practice")
        case .review: return LE("مراجعة أخطائي وكلماتي", "Review my mistakes and words")
        }
    }

    var detail: String {
        switch self {
        case .class: return LE("تهيئة ثم هدف وشرح وتدريب ومحادثة وواجب، كحصة مع مدرّس خاص", "Warm-up, goal, teaching, practice, conversation and homework, like a private lesson")
        case .free: return LE("عن أي موضوع تحبه", "About anything you like")
        case .lesson: return LE("كلمات درسك وجملته حتى تستخدمها بنفسك", "Your lesson's words and sentence until you can use them yourself")
        case .roleplay: return LE("يمثّل المدرّس الطرف الآخر ثم يعطيك ملاحظاته", "The teacher plays the other person, then gives feedback")
        case .debate: return LE("يأخذ المدرّس الرأي المعاكس. من مستوى B1 فأعلى", "The teacher takes the other side. For B1 and above")
        case .interview: return LE("أسئلة متتابعة ثم تقييم مفصّل", "One question after another, then detailed feedback")
        case .pronunciation: return LE("صوت واحد في كل مرة: كيف يخرج، ثم كلمة، ثم جملة", "One sound at a time: how it is made, then a word, then a sentence")
        case .review: return LE("أخطاؤك السابقة تتحول إلى أسئلة كلام قصيرة", "Your old mistakes become short speaking tasks")
        }
    }
}

enum CallScenario: String, CaseIterable, Identifiable {
    case cafe, restaurant, airport, passport, hotel, doctor, pharmacy, shopping, returnItem, phone, directions, bank, taxi, neighbours, landlord, firstDay, meeting, university
    var id: String { rawValue }

    private var parts: (String, String, String) {
        switch self {
        case .cafe: return ("في المقهى", "At a café", "ordering at a busy café; the tutor is the barista")
        case .restaurant: return ("في المطعم والطلب فيه خطأ", "In a restaurant with a wrong order", "a restaurant where the wrong dish arrives; the tutor is the waiter")
        case .airport: return ("في المطار", "At the airport", "checking in at the airport; the tutor is the airline agent")
        case .passport: return ("مراقبة الجوازات", "Passport control", "answering questions at passport control; the tutor is the officer")
        case .hotel: return ("في الفندق", "At a hotel", "checking into a hotel where the room is not ready; the tutor is the receptionist")
        case .doctor: return ("عند الطبيب", "At the doctor's", "describing how you feel to a doctor; the tutor is the doctor")
        case .pharmacy: return ("في الصيدلية", "At the pharmacy", "asking a pharmacist how to take a medicine; the tutor is the pharmacist")
        case .shopping: return ("شراء ملابس", "Buying clothes", "buying clothes and asking about size and price; the tutor is the shop assistant")
        case .returnItem: return ("إرجاع سلعة تالفة", "Returning a faulty item", "returning a faulty phone without a receipt; the tutor is the shop manager")
        case .phone: return ("مكالمة خدمة عملاء", "A customer-service call", "calling customer service about a late order; the tutor is the agent")
        case .directions: return ("السؤال عن الطريق", "Asking for directions", "asking for directions by landmarks and sounds, not by pointing; the tutor is a local")
        case .bank: return ("في البنك", "At the bank", "opening a bank account; the tutor is the bank employee")
        case .taxi: return ("مع سائق الأجرة", "With a taxi driver", "a taxi ride with a route problem; the tutor is the driver")
        case .neighbours: return ("التعارف مع الجيران", "Meeting the neighbours", "meeting a new neighbour and making small talk; the tutor is the neighbour")
        case .landlord: return ("استئجار شقة", "Renting a flat", "asking about a flat to rent and negotiating; the tutor is the landlord")
        case .firstDay: return ("أول يوم عمل", "First day at work", "the first day in a new job; the tutor is a friendly colleague")
        case .meeting: return ("اجتماع واختلاف في الرأي", "A meeting with a disagreement", "a work meeting about a missed deadline; the tutor is a colleague who disagrees")
        case .university: return ("مكتب القبول في الجامعة", "The university admissions office", "asking about a course at the admissions office; the tutor is the adviser")
        }
    }
    var title: String { LE(parts.0, parts.1) }
    var english: String { parts.2 }
}

enum CallInterview: String, CaseIterable, Identifiable {
    case job, university, ielts
    var id: String { rawValue }
    var title: String {
        switch self {
        case .job: return LE("مقابلة عمل", "Job interview")
        case .university: return LE("مقابلة قبول جامعي", "University interview")
        case .ielts: return LE("اختبار محادثة IELTS", "IELTS Speaking test")
        }
    }
    var english: String {
        switch self {
        case .job: return "a job interview; ask first which job the learner wants"
        case .university: return "a university admission interview; ask first which subject the learner wants to study"
        case .ielts: return "a practice speaking test in three parts: questions about you, a two-minute talk from a spoken cue card, then a discussion"
        }
    }
}
