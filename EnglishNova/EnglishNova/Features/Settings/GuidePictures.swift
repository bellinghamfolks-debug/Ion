import SwiftUI
import UIKit

/// Screens of the app, photographed by GuideScreenshots in both languages. `Scripts/guide_pictures.py` puts new ones in the assets.
enum GuidePicture: String, CaseIterable, Identifiable {
    case start, today, step, week, progress, practice, lessons, question, grammar, review, speaking, writing, tests, skills, talk, call, coach, games, library, audio, sounds, careers, friends, privacy

    var id: String { rawValue }

    func asset(english: Bool = Localizer.shared.isEnglish) -> String { "guide-\(rawValue)-\(english ? "en" : "ar")" }

    /// What the picture shows, for anyone who doesn't see it.
    var summary: String {
        switch self {
        case .start: return LE("السؤال عن وقتك في أول استخدام: قائمة بعدد الدقائق في اليوم، وتحت كل اختيار ما يتسع له، وزر المتابعة في الأسفل.", "The question about your time, the first time you open the app: a list of minutes a day, what fits in each, and the button to continue at the bottom.")
        case .today: return LE("تبويب «اليوم»: زر «ابدأ يومي»، وخطوات اليوم بمدتها، وبطاقة «مدرّبك يقول لك».", "The Today tab: the Start my day button, the day's steps with their length, and the Your coach says card.")
        case .step: return LE("أول خطوة في اليوم مفتوحة، وفي أعلاها سبب اختيارها.", "The first step of the day, open, with the reason it was chosen at the top.")
        case .week: return LE("شاشة «يومي وأسبوعي»: دقائق اليوم، وأيام الدراسة، ويوم المراجعة.", "The My day and week screen: minutes a day, study days and the review day.")
        case .progress: return LE("شاشة «تقدّمي»: مهاراتك وتقاريرك ومدرّبك وشهاداتك، كل واحد في سطر.", "The My progress screen: your skills, reports, coach and certificates, one on each row.")
        case .practice: return LE("تبويب «تدرّب»: الأبواب الثمانية، وتحت اسم كل باب ما فيه.", "The Practice tab: the eight doors, with what is behind each one under its name.")
        case .lessons: return LE("تبويب «الدروس»: دروس الوحدة واحدًا بعد الآخر، وعلامة على ما اكتمل.", "The Lessons tab: the lessons of a unit one after another, with a mark on the finished ones.")
        case .question: return LE("سؤال داخل درس، وفي أعلاه رقم السؤال وعدد الأسئلة.", "A question inside a lesson, with its number and the total at the top.")
        case .grammar: return LE("قائمة دروس القواعد لمستواك.", "The list of grammar lessons for your level.")
        case .review: return LE("شاشة «مراجعتي»: راجع الآن، وتدرّب على أخطائك، ودفتر الأخطاء.", "The My review screen: Review now, Practise your mistakes, and the mistake notebook.")
        case .speaking: return LE("شاشة «قلّد النطق»: جملة تسمعها ثم تقولها.", "The Imitate the pronunciation screen: a sentence to hear and then say.")
        case .writing: return LE("شاشة «رتّب الجملة»: المعنى، وتحته كلمات تختارها بترتيبها.", "The Build the sentence screen: the meaning, and words to choose in order.")
        case .tests: return LE("باب الاختبارات: تحديد المستوى، وIELTS، وSTEP، والمقابلات.", "The tests door: the placement test, IELTS, STEP and interviews.")
        case .skills: return LE("شاشة «مهاراتي ومستواي»: المهارات الست ومستوى كل واحدة.", "The My skills and level screen: the six skills and the level of each.")
        case .talk: return LE("باب «تكلّم مع المدرّس»: المكالمة، والمحادثات، والمواقف.", "The Talk to the tutor door: the call, conversations and situations.")
        case .call: return LE("شاشة الاتصال بالمدرّس قبل بدء المكالمة: اختيار المدرّس ونوع المكالمة.", "The tutor call screen before the call starts: choosing the tutor and the kind of call.")
        case .coach: return LE("شاشة «مدرّبك»: رسالته، وسبب كل خطأ يتكرر، وكيف يُعالج.", "The Your coach screen: its message, the cause behind each repeated mistake, and how to fix it.")
        case .games: return LE("قائمة الألعاب الصوتية.", "The list of audio games.")
        case .library: return LE("مكتبة الاستماع: مجموعات المقاطع بحسب نوعها ومستواها.", "The listening library: groups of recordings by kind and level.")
        case .audio: return LE("شاشة الدروس الصوتية التي تعمل والهاتف مقفل.", "The audio lessons that play with the phone locked.")
        case .sounds: return LE("قائمة الأصوات التي يصعب نطقها.", "The list of sounds that are hard to say.")
        case .careers: return LE("شاشة «الإنجليزية لمهنتك»: المجالات ودروسها.", "The English for your job screen: the fields and their lessons.")
        case .friends: return LE("شاشة «الأصدقاء والدوري»: المجموعات والدوري والترتيب.", "The Friends and league screen: groups, the league and the ranking.")
        case .privacy: return LE("شاشة الخصوصية: ما يُحفظ عنك، ومفاتيح التحكم فيه، وحذفه.", "The privacy screen: what is kept about you, the switches that control it, and deleting it.")
        }
    }
}

/// One picture, or two side by side. Each opens large.
struct GuidePictureRow: View {
    let pictures: [GuidePicture]

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(pictures) { picture in
                NavigationLink { GuidePictureScreen(picture: picture) } label: { GuideImage(picture: picture) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(LfE("صورة: %@", "Picture: %@", picture.summary))
                    .accessibilityRemoveTraits(.isButton)
                    .accessibilityAddTraits(.isImage)
            }
        }
        .frame(maxWidth: pictures.count == 1 ? 240 : 420)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
    }
}

private struct GuidePictureScreen: View {
    let picture: GuidePicture

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(picture.summary)
                GuideImage(picture: picture).accessibilityHidden(true)
            }
            .padding(AppTheme.screenPadding)
        }
        .screenBackground()
        .navigationTitle(LE("صورة من التطبيق", "A picture of the app"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct GuideImage: View {
    let picture: GuidePicture

    var body: some View {
        Image(picture.asset())
            .resizable()
            .scaledToFit()
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.secondary.opacity(0.35), lineWidth: 1) }
    }
}
