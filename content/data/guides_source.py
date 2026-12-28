"""Step-by-step guides (umrah, hajj, the two Eids, the last ten nights…), the only place they are edited.

Rules:
- No ayah, hadith or dua is written here. An ayah is a reference shown from the mushaf database;
  a dua is the id of an item in duas.json / adhkar.json (built from adhkar_source.py).
- Only what the schools agree on, or the view of the majority with the difference stated.
- Every text is in the app's seven languages, in this order: ar, en, ur, id, tr, bn, fa.
- Texts await a qualified human reviewer: see reviewStatus in build_guides.py.
"""
LANGS = ("ar", "en", "ur", "id", "tr", "bn", "fa")


def t(*texts):
    assert len(texts) == len(LANGS), texts
    return dict(zip(LANGS, texts))


def step(id, title, body=None, source=None, dua=None, quran=None, counter=None):
    out = {"id": id, "title": title}
    if body:
        out["body"] = body
    if source:
        out["source"] = source
    if dua:
        out["duas"] = [dua] if isinstance(dua, str) else dua
    if quran:
        out["quran"] = {"surah": quran[0], "from": quran[1], "to": quran[2]}
    if counter:
        out["counter"] = counter
    return out


def section(id, title, items):
    return {"id": id, "title": title, "items": items}


BUKHARI_MUSLIM = t("متفق عليه", "al-Bukhari and Muslim", "متفق علیہ", "Muttafaq ‘alaih", "Buhârî ve Müslim", "বুখারি ও মুসলিম", "متفق علیه")
BUKHARI = t("رواه البخاري", "al-Bukhari", "صحیح بخاری", "HR. al-Bukhari", "Buhârî", "বুখারি", "بخاری")
MUSLIM = t("رواه مسلم", "Muslim", "صحیح مسلم", "HR. Muslim", "Müslim", "মুসলিম", "مسلم")
TIRMIDHI = t("رواه الترمذي", "at-Tirmidhi", "جامع ترمذی", "HR. at-Tirmidzi", "Tirmizî", "তিরমিযি", "ترمذی")
SUNAN = t("رواه أبو داود والترمذي", "Abu Dawud and at-Tirmidhi", "ابو داود و ترمذی", "HR. Abu Dawud dan at-Tirmidzi", "Ebû Dâvûd ve Tirmizî", "আবু দাউদ ও তিরমিযি", "ابوداود و ترمذی")

ASK = t("هذا دليل عملي مختصر، وتختلف المذاهب في بعض التفاصيل. اسأل عالمًا أو مرشد الحملة فيما يشكل عليك.",
        "A short practical guide. The schools differ on some details; ask a scholar or your group’s guide about anything unclear.",
        "یہ مختصر عملی رہنما ہے، بعض تفصیلات میں مسالک کا اختلاف ہے۔ جو بات واضح نہ ہو کسی عالم یا گروپ کے رہنما سے پوچھیں۔",
        "Panduan praktis singkat. Mazhab berbeda dalam sebagian rincian; tanyakan kepada ulama atau pembimbing rombongan bila ada yang belum jelas.",
        "Kısa ve pratik bir rehberdir. Mezhepler bazı ayrıntılarda farklıdır; açık olmayan konuları bir âlime veya kafile görevlisine sorun.",
        "এটি সংক্ষিপ্ত ব্যবহারিক নির্দেশিকা। কিছু খুঁটিনাটিতে মাযহাবভেদে পার্থক্য আছে; অস্পষ্ট বিষয়ে আলেম বা কাফেলার গাইডকে জিজ্ঞেস করুন।",
        "این راهنمایی کوتاه و عملی است و مذاهب در برخی جزئیات اختلاف دارند. درباره آنچه روشن نیست از عالم یا راهنمای کاروان بپرسید.")

IHRAM_PROHIBITIONS = section("prohibitions", t("محظورات الإحرام", "Not allowed in ihram", "احرام کی ممنوعات", "Larangan ihram", "İhram yasakları", "ইহরামে নিষিদ্ধ", "محرمات احرام"), [
    step("hair", t("قص الشعر والأظافر والطيب", "Cutting hair or nails, and perfume", "بال یا ناخن کاٹنا اور خوشبو لگانا", "Memotong rambut atau kuku, dan memakai wewangian",
                   "Saç ve tırnak kesmek, koku sürmek", "চুল বা নখ কাটা ও সুগন্ধি ব্যবহার", "کوتاه کردن مو و ناخن و استفاده از عطر")),
    step("clothes", t("للرجل: المخيط وتغطية الرأس. للمرأة: النقاب والقفازان", "Men: fitted clothes and covering the head. Women: the face veil and gloves",
                      "مرد: سلے ہوئے کپڑے اور سر ڈھانپنا۔ عورت: نقاب اور دستانے", "Pria: pakaian berjahit dan menutup kepala. Wanita: cadar dan sarung tangan",
                      "Erkek: dikişli elbise ve başı örtmek. Kadın: peçe ve eldiven", "পুরুষ: সেলাই করা পোশাক ও মাথা ঢাকা। নারী: নিকাব ও দস্তানা",
                      "مرد: لباس دوخته و پوشاندن سر. زن: نقاب و دستکش")),
    step("marriage", t("عقد النكاح والجماع ومقدماته", "Marriage contracts, intimacy and what leads to it", "نکاح، ازدواجی تعلق اور اس کے مقدمات",
                       "Akad nikah, hubungan suami istri dan pendahuluannya", "Nikâh akdi, cinsel ilişki ve ona götürenler", "বিবাহের আকদ, সহবাস ও তার পূর্ববর্তী কাজ",
                       "عقد نکاح، نزدیکی و مقدمات آن")),
    step("hunting", t("صيد البر", "Hunting land animals", "خشکی کا شکار", "Berburu hewan darat", "Kara avı", "স্থলচর প্রাণী শিকার", "شکار حیوان خشکی")),
])

UMRAH = {
    "id": "umrah", "symbol": "building.columns", "checklist": "once",
    "title": t("العمرة خطوة بخطوة", "Umrah step by step", "عمرہ قدم بہ قدم", "Umrah langkah demi langkah", "Adım adım umre", "ধাপে ধাপে উমরাহ", "عمره گام‌به‌گام"),
    "intro": t("علّم كل خطوة بعد إتمامها، ويفتح لك العدّاد في الطواف والسعي.", "Tick each step as you finish it; the counter opens for tawaf and sa‘i.",
               "ہر مرحلہ مکمل کرکے نشان لگائیں؛ طواف اور سعی کے لیے شمار کنندہ موجود ہے۔", "Centang setiap langkah setelah selesai; penghitung tersedia untuk tawaf dan sa‘i.",
               "Her adımı bitirince işaretleyin; tavaf ve sa‘y için sayaç açılır.", "প্রতিটি ধাপ শেষে টিক দিন; তাওয়াফ ও সাঈর জন্য গণনাকারী আছে।",
               "هر مرحله را پس از انجام علامت بزنید؛ برای طواف و سعی شمارنده هست."),
    "notice": ASK,
    "sections": [
        section("ihram", t("الإحرام", "Ihram", "احرام", "Ihram", "İhram", "ইহরাম", "احرام"), [
            step("prepare", t("الاغتسال والتنظف، ولبس الإحرام", "Wash, and put on the ihram garments", "غسل اور صفائی، پھر احرام پہننا", "Mandi, bersih-bersih, lalu mengenakan pakaian ihram",
                              "Gusül, temizlik ve ihram giymek", "গোসল ও পরিচ্ছন্নতা, তারপর ইহরাম পরা", "غسل و نظافت و پوشیدن احرام"),
                 t("للرجل إزار ورداء، وتلبس المرأة ما شاءت من الثياب الساترة.", "Two unstitched sheets for men; women wear any modest clothing.",
                   "مرد کے لیے دو چادریں، عورت جو باپردہ لباس چاہے پہنے۔", "Dua lembar kain bagi pria; wanita memakai pakaian apa pun yang menutup aurat.",
                   "Erkek iki parça dikişsiz örtü; kadın istediği örtülü elbiseyi giyer.", "পুরুষের জন্য দুটি সেলাইবিহীন কাপড়; নারী যেকোনো শালীন পোশাক পরেন।",
                   "مرد دو پارچه نادوخته، و زن هر لباس پوشیده‌ای که بخواهد.")),
            step("intention", t("نية العمرة من الميقات، ثم التلبية", "Intend umrah at the miqat, then say the talbiyah", "میقات سے عمرہ کی نیت، پھر تلبیہ", "Berniat umrah dari miqat, lalu bertalbiyah",
                                "Mîkatta umreye niyet, sonra telbiye", "মিকাত থেকে উমরাহর নিয়ত, তারপর তালবিয়া", "نیت عمره از میقات و سپس تلبیه"),
                 t("لا يجوز تجاوز الميقات لمن أراد العمرة بلا إحرام. وفي الطائرة يُحرم عند محاذاته.", "Do not pass the miqat without ihram if you intend umrah. On a plane, enter ihram when level with it.",
                   "عمرہ کا ارادہ ہو تو احرام کے بغیر میقات سے آگے نہ جائیں۔ جہاز میں اس کے برابر آنے پر احرام باندھیں۔",
                   "Jangan melewati miqat tanpa ihram bila berniat umrah. Di pesawat, berihramlah saat sejajar dengannya.",
                   "Umreye niyetli kişi mîkatı ihramsız geçmez. Uçakta mîkat hizasında ihrama girilir.",
                   "উমরাহর ইচ্ছা থাকলে ইহরাম ছাড়া মিকাত অতিক্রম করবেন না। বিমানে মিকাত বরাবর এলে ইহরাম বাঁধুন।",
                   "کسی که قصد عمره دارد نباید بدون احرام از میقات بگذرد. در هواپیما هنگام محاذات آن احرام ببندید."),
                 source=BUKHARI_MUSLIM, dua="h-116-1"),
        ]),
        section("tawaf", t("الطواف", "Tawaf", "طواف", "Tawaf", "Tavaf", "তাওয়াফ", "طواف"), [
            step("enter", t("دخول المسجد الحرام بالرجل اليمنى مع الدعاء", "Enter the Sacred Mosque right foot first, with the dua", "دایاں پاؤں پہلے رکھ کر دعا کے ساتھ مسجد حرام میں داخل ہونا",
                            "Masuk Masjidil Haram dengan kaki kanan sambil berdoa", "Mescid-i Harâm’a sağ ayakla ve dua ile girmek", "ডান পা আগে দিয়ে দোয়াসহ মসজিদুল হারামে প্রবেশ", "ورود به مسجدالحرام با پای راست و دعا"),
                 dua="d-enter"),
            step("tawaf", t("سبعة أشواط تبدأ من الحجر الأسود", "Seven rounds, starting at the Black Stone", "حجر اسود سے شروع کرکے سات چکر", "Tujuh putaran dimulai dari Hajar Aswad",
                            "Hacerülesved’den başlayarak yedi şavt", "হাজরে আসওয়াদ থেকে শুরু করে সাত চক্কর", "هفت شوط از حجرالاسود"),
                 t("تكون الكعبة عن يسارك، على طهارة. تكبر كلما حاذيت الحجر الأسود، وتدعو بما شئت.", "Keep the Ka‘bah on your left, in a state of purity. Say takbir each time you pass the Black Stone and supplicate as you wish.",
                   "کعبہ بائیں طرف ہو اور باوضو ہوں۔ ہر بار حجر اسود کے سامنے تکبیر کہیں اور جو چاہیں دعا کریں۔",
                   "Ka‘bah di sebelah kiri, dalam keadaan suci. Bertakbir setiap melewati Hajar Aswad dan berdoa sesuka hati.",
                   "Kâbe solda, abdestli olarak. Her Hacerülesved hizasında tekbir getirin ve dilediğiniz duayı yapın.",
                   "কাবা বাম পাশে রেখে, পবিত্র অবস্থায়। প্রতিবার হাজরে আসওয়াদ বরাবর তাকবির বলুন ও ইচ্ছামতো দোয়া করুন।",
                   "کعبه در سمت چپ و با طهارت. هر بار مقابل حجرالاسود تکبیر بگویید و هر دعایی خواستید بخوانید."),
                 source=BUKHARI_MUSLIM, dua=["h-117-1", "h-118-1"], counter="tawaf"),
            step("maqam", t("ركعتان خلف مقام إبراهيم", "Two rak‘ahs behind Maqam Ibrahim", "مقام ابراہیم کے پیچھے دو رکعت", "Dua rakaat di belakang Maqam Ibrahim",
                            "Makām-ı İbrâhim arkasında iki rekât", "মাকামে ইবরাহিমের পেছনে দুই রাকাত", "دو رکعت پشت مقام ابراهیم"),
                 t("إن شق عليك الزحام ففي أي موضع من المسجد.", "If it is crowded, anywhere in the mosque.", "بھیڑ ہو تو مسجد میں کہیں بھی۔", "Bila ramai, di mana saja di dalam masjid.",
                   "Kalabalıksa mescidin herhangi bir yerinde.", "ভিড় হলে মসজিদের যেকোনো স্থানে।", "اگر شلوغ بود در هر جای مسجد."), quran=(2, 125, 125), source=MUSLIM),
        ]),
        section("sai", t("السعي", "Sa‘i", "سعی", "Sa‘i", "Sa‘y", "সাঈ", "سعی"), [
            step("sai", t("سبعة أشواط تبدأ بالصفا وتنتهي بالمروة", "Seven passes from Safa, ending at Marwah", "صفا سے شروع اور مروہ پر ختم، سات چکر", "Tujuh kali dari Shafa dan berakhir di Marwah",
                          "Safâ’dan başlayıp Merve’de biten yedi şavt", "সাফা থেকে শুরু করে মারওয়ায় শেষ, সাত চক্কর", "هفت شوط از صفا تا پایان در مروه"),
                 t("الذهاب شوط والرجوع شوط. ويسرع الرجل بين العلمين الأخضرين.", "Going is one pass and returning another. Men hurry between the two green markers.",
                   "جانا ایک چکر اور واپسی دوسرا۔ مرد دو سبز نشانوں کے درمیان تیز چلیں۔", "Pergi satu kali dan kembali satu kali. Pria mempercepat langkah di antara dua tanda hijau.",
                   "Gidiş bir, dönüş bir şavttır. Erkekler iki yeşil işaret arasında hızlanır.", "যাওয়া এক চক্কর, ফেরা আরেক চক্কর। পুরুষেরা দুই সবুজ চিহ্নের মাঝে দ্রুত হাঁটেন।",
                   "رفتن یک شوط و برگشتن شوطی دیگر است. مردان میان دو نشانه سبز تندتر می‌روند."),
                 source=MUSLIM, dua="h-119-1", counter="sai"),
        ]),
        section("release", t("التحلل", "Leaving ihram", "احرام کھولنا", "Tahallul", "İhramdan çıkış", "ইহরাম থেকে মুক্তি", "خروج از احرام"), [
            step("shave", t("حلق الرأس أو تقصيره", "Shave the head or shorten the hair", "سر منڈوانا یا بال کتروانا", "Mencukur atau memendekkan rambut", "Saçı tıraş etmek veya kısaltmak", "মাথা মুণ্ডানো বা চুল ছোট করা", "تراشیدن یا کوتاه کردن مو"),
                 t("الحلق أفضل للرجل، وتأخذ المرأة من شعرها قدر أنملة. وبه تتم العمرة.", "Shaving is better for men; women trim a fingertip’s length. Umrah is then complete.",
                   "مرد کے لیے منڈوانا افضل ہے، عورت انگلی کے پور برابر بال کاٹے۔ یوں عمرہ مکمل ہوا۔", "Mencukur lebih utama bagi pria; wanita memotong seujung jari. Umrah pun selesai.",
                   "Erkek için tıraş daha faziletlidir; kadın parmak ucu kadar keser. Umre böylece tamamlanır.", "পুরুষের জন্য মুণ্ডানো উত্তম; নারী আঙুলের ডগা পরিমাণ কাটবেন। এতে উমরাহ সম্পন্ন।",
                   "برای مرد تراشیدن بهتر است و زن به اندازه سر انگشت کوتاه می‌کند. عمره کامل شد."), source=BUKHARI_MUSLIM),
        ]),
        IHRAM_PROHIBITIONS,
    ],
}

HAJJ = {
    "id": "hajj", "symbol": "tent", "checklist": "once",
    "title": t("الحج يومًا بيوم", "Hajj day by day", "حج دن بہ دن", "Haji hari demi hari", "Gün gün hac", "দিন ধরে ধরে হজ", "حج روز به روز"),
    "intro": t("على صفة التمتع: عمرة أولًا، ثم الحج. من أفرد أو قرن فليتبع مرشد حملته.", "For hajj at-tamattu‘: umrah first, then hajj. If you do ifrad or qiran, follow your group’s guide.",
               "حج تمتع کے مطابق: پہلے عمرہ پھر حج۔ افراد یا قران والے اپنے رہنما کی پیروی کریں۔", "Untuk haji tamattu‘: umrah dahulu, lalu haji. Bila ifrad atau qiran, ikuti pembimbing rombongan.",
               "Temettu‘ haccına göre: önce umre, sonra hac. İfrad veya kıran yapan, kafile görevlisine uysun.", "তামাত্তু হজ অনুযায়ী: আগে উমরাহ, পরে হজ। ইফরাদ বা কিরান হলে কাফেলার গাইডকে অনুসরণ করুন।",
               "بر اساس حج تمتع: نخست عمره، سپس حج. در افراد یا قران از راهنمای کاروان پیروی کنید."),
    "notice": ASK,
    "sections": [
        section("day8", t("الثامن: يوم التروية", "8th: Day of Tarwiyah", "آٹھ: یوم ترویہ", "Tanggal 8: Hari Tarwiyah", "8. gün: Terviye", "৮ তারিখ: তারবিয়ার দিন", "روز هشتم: ترویه"), [
            step("ihram", t("الإحرام بالحج ضحى من مكانك والتلبية", "Enter ihram for hajj where you are staying, with the talbiyah", "اپنی قیام گاہ سے حج کا احرام اور تلبیہ", "Berihram haji dari tempat tinggal dan bertalbiyah",
                            "Kaldığınız yerden hac ihramına girmek ve telbiye", "অবস্থানস্থল থেকে হজের ইহরাম ও তালবিয়া", "احرام حج از محل اقامت و تلبیه"), dua="h-116-1"),
            step("mina", t("المبيت بمنى", "Stay the night in Mina", "منیٰ میں رات گزارنا", "Bermalam di Mina", "Mina’da gecelemek", "মিনায় রাত্রিযাপন", "شب‌مانی در منا"),
                 t("تصلى الظهر والعصر والعشاء ركعتين، كل صلاة في وقتها بلا جمع.", "Dhuhr, ‘Asr and ‘Isha are two rak‘ahs, each in its own time, not combined.",
                   "ظہر، عصر اور عشاء دو دو رکعت، ہر نماز اپنے وقت پر، جمع کیے بغیر۔", "Zuhur, Asar dan Isya dua rakaat, masing-masing pada waktunya tanpa dijamak.",
                   "Öğle, ikindi ve yatsı ikişer rekât, her biri vaktinde, cem edilmeden.", "যোহর, আসর ও এশা দুই রাকাত করে, প্রত্যেকটি নিজ সময়ে, একত্র না করে।",
                   "ظهر، عصر و عشا دو رکعت، هر کدام در وقت خود و بدون جمع."), source=MUSLIM),
        ]),
        section("day9", t("التاسع: يوم عرفة", "9th: Day of Arafah", "نو: یوم عرفہ", "Tanggal 9: Hari Arafah", "9. gün: Arefe", "৯ তারিখ: আরাফার দিন", "روز نهم: عرفه"), [
            step("go", t("التوجه إلى عرفة بعد طلوع الشمس", "Go to Arafah after sunrise", "طلوع آفتاب کے بعد عرفات جانا", "Berangkat ke Arafah setelah matahari terbit", "Güneş doğduktan sonra Arafat’a gitmek", "সূর্যোদয়ের পর আরাফায় যাওয়া", "رفتن به عرفه پس از طلوع آفتاب"),
                 t("تأكد أنك داخل حدود عرفة. تصلى الظهر والعصر جمعًا وقصرًا في وقت الظهر.", "Make sure you are inside its limits. Dhuhr and ‘Asr are shortened and combined at Dhuhr time.",
                   "یقین کریں کہ آپ حدودِ عرفات کے اندر ہیں۔ ظہر و عصر ظہر کے وقت جمع اور قصر ہوں گی۔", "Pastikan berada di dalam batas Arafah. Zuhur dan Asar dijamak qashar pada waktu Zuhur.",
                   "Arafat sınırları içinde olduğunuzdan emin olun. Öğle ve ikindi, öğle vaktinde cem ve kasr ile kılınır.", "আরাফার সীমার ভেতরে আছেন কি না নিশ্চিত হোন। যোহর ও আসর যোহরের সময়ে কসর ও একত্রে পড়া হয়।",
                   "مطمئن شوید داخل محدوده عرفه هستید. ظهر و عصر در وقت ظهر جمع و قصر خوانده می‌شود."), source=MUSLIM),
            step("dua", t("الدعاء والذكر إلى غروب الشمس", "Dua and dhikr until sunset", "غروب آفتاب تک دعا اور ذکر", "Berdoa dan berzikir hingga matahari terbenam", "Güneş batana kadar dua ve zikir", "সূর্যাস্ত পর্যন্ত দোয়া ও যিকির", "دعا و ذکر تا غروب آفتاب"),
                 t("الوقوف بعرفة ركن الحج الأعظم؛ من فاته فاته الحج.", "Standing at Arafah is the greatest pillar of hajj; whoever misses it has missed hajj.",
                   "وقوفِ عرفہ حج کا سب سے بڑا رکن ہے؛ جس سے رہ گیا اس کا حج رہ گیا۔", "Wukuf di Arafah adalah rukun haji terbesar; siapa melewatkannya, hajinya tidak sah.",
                   "Arafat vakfesi haccın en büyük rüknüdür; kaçıran haccı kaçırmış olur.", "আরাফায় অবস্থান হজের প্রধান রুকন; যে তা হারাল সে হজ হারাল।",
                   "وقوف در عرفه بزرگ‌ترین رکن حج است؛ هر که از دست دهد حج را از دست داده."), source=SUNAN, dua="h-120-1"),
            step("muzdalifah", t("المبيت بمزدلفة", "Stay the night in Muzdalifah", "مزدلفہ میں رات گزارنا", "Bermalam di Muzdalifah", "Müzdelife’de gecelemek", "মুযদালিফায় রাত্রিযাপন", "شب‌مانی در مزدلفه"),
                 t("بعد الغروب بسكينة. تصلى المغرب والعشاء جمعًا مع قصر العشاء، ثم الفجر في أول وقتها.", "After sunset, calmly. Maghrib and ‘Isha are combined, ‘Isha shortened; then Fajr at its earliest time.",
                   "غروب کے بعد سکون سے۔ مغرب و عشاء جمع، عشاء قصر؛ پھر فجر اول وقت میں۔", "Setelah terbenam, dengan tenang. Magrib dan Isya dijamak, Isya diqashar; lalu Subuh di awal waktu.",
                   "Güneş battıktan sonra sükûnetle. Akşam ve yatsı cem edilir, yatsı kısaltılır; sabah ilk vaktinde kılınır.", "সূর্যাস্তের পর ধীরস্থিরভাবে। মাগরিব ও এশা একত্রে, এশা কসর; তারপর ফজর প্রথম ওয়াক্তে।",
                   "پس از غروب با آرامش. مغرب و عشا جمع و عشا قصر؛ سپس فجر در اول وقت."), quran=(2, 198, 198), source=MUSLIM),
        ]),
        section("day10", t("العاشر: يوم النحر", "10th: Day of Sacrifice", "دس: یوم نحر", "Tanggal 10: Hari Nahar", "10. gün: Kurban", "১০ তারিখ: কুরবানির দিন", "روز دهم: عید قربان"), [
            step("jamrah", t("رمي جمرة العقبة بسبع حصيات", "Throw seven pebbles at Jamrat al-‘Aqabah", "جمرہ عقبہ کو سات کنکریاں", "Melempar Jamrah Aqabah dengan tujuh kerikil", "Akabe cemresine yedi taş atmak", "জামরাতুল আকাবায় সাতটি কঙ্কর", "رمی جمره عقبه با هفت سنگ‌ریزه"),
                 t("تكبر مع كل حصاة، وتنقطع التلبية عند البدء بالرمي.", "Say takbir with each pebble; the talbiyah ends when you begin.", "ہر کنکری پر تکبیر؛ رمی شروع ہوتے ہی تلبیہ ختم۔", "Bertakbir pada setiap kerikil; talbiyah berhenti saat mulai melempar.",
                   "Her taşta tekbir getirilir; taşlamaya başlayınca telbiye biter.", "প্রতি কঙ্করে তাকবির; নিক্ষেপ শুরু হলে তালবিয়া শেষ।", "با هر سنگ‌ریزه تکبیر؛ با آغاز رمی، تلبیه پایان می‌یابد."),
                 source=BUKHARI_MUSLIM, dua="h-122-1"),
            step("sacrifice", t("ذبح الهدي", "Offer the sacrifice (hady)", "ہدی کی قربانی", "Menyembelih hadyu", "Hedy kurbanı kesmek", "হাদি কুরবানি", "ذبح هدی"),
                 t("واجب على المتمتع والقارن، ومن لم يجد صام ثلاثة أيام في الحج وسبعة إذا رجع.", "Required for tamattu‘ and qiran; one who cannot find it fasts three days during hajj and seven after returning.",
                   "متمتع اور قارن پر واجب؛ جو نہ پائے تین روزے حج میں اور سات واپسی پر رکھے۔", "Wajib bagi tamattu‘ dan qiran; yang tidak mampu berpuasa tiga hari saat haji dan tujuh hari setelah pulang.",
                   "Temettu‘ ve kıran yapana vaciptir; bulamayan üç gün hacda, yedi gün dönünce oruç tutar.", "তামাত্তু ও কিরানকারীর ওপর ওয়াজিব; না পেলে হজে তিন দিন ও ফিরে সাত দিন রোজা।",
                   "بر متمتع و قارن واجب است؛ هر که نیافت سه روز در حج و هفت روز پس از بازگشت روزه می‌گیرد."), quran=(2, 196, 196), dua="h-128-1"),
            step("shave", t("الحلق أو التقصير", "Shave or shorten the hair", "بال منڈوانا یا کتروانا", "Mencukur atau memendekkan rambut", "Tıraş olmak veya kısaltmak", "চুল মুণ্ডানো বা ছোট করা", "تراشیدن یا کوتاه کردن مو"),
                 t("وبعد الرمي والحلق يحل كل شيء إلا النساء.", "After the pebbles and the shaving everything is allowed except intimacy.", "رمی اور حلق کے بعد ازدواجی تعلق کے سوا سب حلال۔", "Setelah melempar dan mencukur, semua halal kecuali hubungan suami istri.",
                   "Taşlama ve tıraştan sonra eşler arası ilişki dışında her şey helal olur.", "কঙ্কর ও মুণ্ডনের পর সহবাস ছাড়া সব হালাল।", "پس از رمی و حلق همه‌چیز جز نزدیکی حلال می‌شود.")),
            step("ifadah", t("طواف الإفاضة ثم السعي", "Tawaf al-ifadah, then sa‘i", "طواف افاضہ پھر سعی", "Tawaf ifadhah lalu sa‘i", "Ziyaret tavafı, sonra sa‘y", "তাওয়াফে ইফাদা, তারপর সাঈ", "طواف افاضه و سپس سعی"),
                 t("ركن لا يتم الحج إلا به، ويجوز تأخيره عن هذا اليوم. وبه يتم التحلل كله.", "A pillar without which hajj is not complete; it may be done after this day. Everything is then allowed.",
                   "یہ رکن ہے جس کے بغیر حج مکمل نہیں؛ مؤخر کرنا جائز ہے۔ اس کے بعد سب حلال۔", "Rukun yang tanpanya haji tidak sempurna; boleh ditunda setelah hari ini. Setelah itu semua halal.",
                   "Haccın onsuz tamamlanmadığı rükündür; bu günden sonraya bırakılabilir. Bununla ihram tamamen biter.", "এটি রুকন, এ ছাড়া হজ পূর্ণ হয় না; এই দিনের পরেও করা যায়। এরপর সবকিছু হালাল।",
                   "رکنی است که حج بدون آن کامل نیست؛ تأخیر آن جایز است. با آن همه‌چیز حلال می‌شود."), quran=(22, 29, 29), counter="tawaf"),
            step("saiHajj", t("سعي الحج", "Sa‘i of hajj", "حج کی سعی", "Sa‘i haji", "Hac sa‘yi", "হজের সাঈ", "سعی حج"), dua="h-119-1", counter="sai"),
        ]),
        section("tashreeq", t("أيام التشريق", "Days of Tashriq", "ایام تشریق", "Hari-hari Tasyrik", "Teşrik günleri", "আইয়ামে তাশরিক", "ایام تشریق"), [
            step("stones11", t("الحادي عشر: رمي الجمرات الثلاث بعد الزوال", "11th: the three jamarat after noon", "گیارہ: زوال کے بعد تینوں جمرات", "Tanggal 11: melempar tiga jamrah setelah zawal", "11. gün: zevalden sonra üç cemre", "১১ তারিখ: যাওয়ালের পর তিন জামরা", "روز یازدهم: رمی سه جمره پس از زوال"),
                 t("الصغرى ثم الوسطى ثم العقبة، كل واحدة بسبع، وتدعو بعد الأولى والثانية. والمبيت بمنى.", "The small, the middle, then al-‘Aqabah, seven pebbles each, with dua after the first two. Nights are spent in Mina.",
                   "چھوٹا، درمیانہ، پھر عقبہ، ہر ایک کو سات؛ پہلے دو کے بعد دعا۔ رات منیٰ میں۔", "Ula, wustha, lalu aqabah, tujuh kerikil masing-masing, berdoa setelah dua yang pertama. Bermalam di Mina.",
                   "Küçük, orta, sonra Akabe; her birine yedi taş, ilk ikisinden sonra dua. Geceler Mina’da geçirilir.", "ছোট, মধ্যম, তারপর আকাবা, প্রতিটিতে সাতটি; প্রথম দুটির পর দোয়া। রাত মিনায়।",
                   "کوچک، میانی، سپس عقبه، هر کدام هفت؛ پس از دو تای نخست دعا. شب‌ها در منا."), source=BUKHARI, dua="h-122-1"),
            step("stones12", t("الثاني عشر: كذلك، ويجوز التعجل", "12th: the same; you may leave early", "بارہ: اسی طرح، جلدی جانا جائز", "Tanggal 12: sama, boleh nafar awal", "12. gün: aynı şekilde; erken ayrılmak caizdir", "১২ তারিখ: একইভাবে; তাড়াতাড়ি চলে যাওয়া জায়েজ", "روز دوازدهم: همان‌گونه؛ تعجیل جایز است"),
                 t("من تعجل خرج من منى قبل غروب الشمس.", "Whoever leaves early departs Mina before sunset.", "جلدی کرنے والا غروب سے پہلے منیٰ سے نکلے۔", "Yang nafar awal meninggalkan Mina sebelum matahari terbenam.",
                   "Erken ayrılan güneş batmadan Mina’dan çıkar.", "তাড়াতাড়ি গেলে সূর্যাস্তের আগে মিনা ছাড়তে হবে।", "هر که تعجیل کند پیش از غروب از منا خارج شود."), quran=(2, 203, 203)),
            step("stones13", t("الثالث عشر لمن تأخر", "13th, for those who stay", "تیرہ: جو ٹھہرے رہیں", "Tanggal 13 bagi yang nafar tsani", "13. gün: kalanlar için", "১৩ তারিখ: যারা থেকে যান", "روز سیزدهم: برای کسی که بماند")),
            step("farewell", t("طواف الوداع آخر شيء قبل السفر", "Farewell tawaf, the last thing before travelling", "طواف وداع، سفر سے پہلے آخری عمل", "Tawaf wada‘, amalan terakhir sebelum pulang", "Veda tavafı, yolculuktan önceki son iş", "বিদায়ী তাওয়াফ, সফরের আগে শেষ কাজ", "طواف وداع، آخرین کار پیش از سفر"),
                 t("يسقط عن الحائض والنفساء.", "Women in menses or postnatal bleeding are excused.", "حائضہ اور نفاس والی سے ساقط ہے۔", "Gugur bagi wanita haid dan nifas.", "Hayızlı ve nifaslı kadından düşer.", "হায়েয ও নিফাসগ্রস্ত নারীর জন্য মাফ।", "از زن حائض و نفساء ساقط است."),
                 source=BUKHARI_MUSLIM, counter="tawaf"),
        ]),
        IHRAM_PROHIBITIONS,
    ],
}

LAST_TEN = {
    "id": "lastTen", "symbol": "moon.stars", "checklist": "nightly",
    "title": t("برنامج الليلة", "Tonight’s programme", "آج رات کا پروگرام", "Program malam ini", "Bu gecenin programı", "আজ রাতের কর্মসূচি", "برنامه امشب"),
    "intro": t("خذ منه ما تطيق، فأحب العمل أدومه وإن قل.", "Take what you can manage; the best deeds are the steady ones, even if small.", "جتنی استطاعت ہو لیں؛ پسندیدہ عمل وہ ہے جو ہمیشہ ہو چاہے تھوڑا ہو۔",
               "Ambil yang mampu; amal terbaik adalah yang terus-menerus meski sedikit.", "Gücünüz yettiği kadarını yapın; amellerin en sevimlisi az da olsa devamlı olanıdır.",
               "সাধ্যমতো নিন; নিয়মিত আমলই উত্তম, যদিও কম হয়।", "به اندازه توان بردارید؛ بهترین عمل پیوسته‌ترین آن است، هرچند کم."),
    "sections": [
        section("night", t("من المغرب إلى الفجر", "From Maghrib to Fajr", "مغرب سے فجر تک", "Dari Magrib hingga Subuh", "Akşamdan sabaha", "মাগরিব থেকে ফজর", "از مغرب تا فجر"), [
            step("isha", t("العشاء والفجر في جماعة", "‘Isha and Fajr in congregation", "عشاء اور فجر باجماعت", "Isya dan Subuh berjamaah", "Yatsı ve sabahı cemaatle", "এশা ও ফজর জামাতে", "عشا و فجر به جماعت"), source=MUSLIM),
            step("qiyam", t("التراويح والقيام", "Tarawih and night prayer", "تراویح اور قیام اللیل", "Tarawih dan qiyamul lail", "Teravih ve gece namazı", "তারাবি ও কিয়ামুল লাইল", "تراویح و قیام"), source=BUKHARI_MUSLIM),
            step("quran", t("ورد من القرآن", "A portion of the Qur’an", "قرآن کا ایک حصہ", "Membaca Al-Qur’an", "Kur’an’dan bir bölüm", "কুরআনের কিছু অংশ", "بخشی از قرآن"), quran=(97, 1, 5)),
            step("dua", t("دعاء ليلة القدر والإكثار من الدعاء", "The dua of Laylat al-Qadr, and much supplication", "شب قدر کی دعا اور کثرت سے دعا", "Doa Lailatul Qadar dan memperbanyak doa", "Kadir Gecesi duası ve çokça dua", "লাইলাতুল কদরের দোয়া ও বেশি দোয়া", "دعای شب قدر و دعای بسیار"), source=TIRMIDHI, dua="d-qadr"),
            step("istighfar", t("الاستغفار في السحر", "Seeking forgiveness before dawn", "سحر کے وقت استغفار", "Istigfar di waktu sahur", "Seher vaktinde istiğfar", "সাহরির সময় ইস্তিগফার", "استغفار در سحر"), quran=(51, 18, 18)),
            step("sadaqah", t("صدقة ولو قليلة", "Charity, even a little", "صدقہ چاہے تھوڑا", "Sedekah meski sedikit", "Az da olsa sadaka", "অল্প হলেও সদকা", "صدقه هرچند اندک")),
            step("family", t("إيقاظ الأهل للصلاة", "Waking the family to pray", "گھر والوں کو نماز کے لیے جگانا", "Membangunkan keluarga untuk salat", "Aileyi namaza uyandırmak", "পরিবারকে নামাজের জন্য জাগানো", "بیدار کردن خانواده برای نماز"), source=BUKHARI_MUSLIM),
        ]),
        section("itikaf", t("الاعتكاف", "I‘tikaf", "اعتکاف", "I‘tikaf", "İtikâf", "ইতিকাফ", "اعتکاف"), [
            step("itikaf", t("ملازمة المسجد للعبادة لمن تيسر له", "Staying in the mosque for worship, for those who can", "جس کے لیے ممکن ہو مسجد میں عبادت کے لیے ٹھہرنا", "Berdiam di masjid untuk ibadah bagi yang mampu",
                             "İmkânı olanın ibadet için mescitte kalması", "সম্ভব হলে ইবাদতের জন্য মসজিদে অবস্থান", "ماندن در مسجد برای عبادت، برای کسی که می‌تواند"), source=BUKHARI_MUSLIM),
        ]),
    ],
}

TEN_DAYS = {
    "id": "tenDays", "symbol": "calendar", "checklist": "daily",
    "title": t("عشر ذي الحجة", "The ten days of Dhul-Hijjah", "عشرہ ذوالحجہ", "Sepuluh hari Dzulhijjah", "Zilhicce’nin on günü", "যিলহজের দশ দিন", "ده روز ذی‌الحجه"),
    "intro": t("العمل الصالح فيها أحب إلى الله من غيرها من الأيام.", "Good deeds in these days are more beloved to Allah than in any other days.", "ان دنوں میں نیک عمل اللہ کو باقی دنوں سے زیادہ محبوب ہے۔",
               "Amal saleh pada hari-hari ini lebih dicintai Allah daripada hari lainnya.", "Bu günlerdeki salih amel Allah’a diğer günlerdekinden daha sevimlidir.", "এ দিনগুলোর নেক আমল আল্লাহর কাছে অন্য দিনের চেয়ে প্রিয়।",
               "عمل صالح در این روزها نزد خدا از روزهای دیگر محبوب‌تر است."),
    "sections": [
        section("today", t("أعمال اليوم", "Today’s deeds", "آج کے اعمال", "Amalan hari ini", "Bugünün amelleri", "আজকের আমল", "اعمال امروز"), [
            step("fast", t("الصيام، وآكده يوم عرفة لغير الحاج", "Fasting; above all the Day of Arafah for those not on hajj", "روزہ، خصوصاً غیر حاجی کے لیے یوم عرفہ", "Puasa, terutama Hari Arafah bagi yang tidak berhaji",
                           "Oruç; özellikle hacda olmayan için Arefe günü", "রোজা, বিশেষত হাজি নন এমনদের জন্য আরাফার দিন", "روزه، به‌ویژه روز عرفه برای غیر حاجی"),
                 t("يحرم صوم يوم العيد وأيام التشريق.", "Fasting on Eid day and the days of Tashriq is forbidden.", "عید اور ایام تشریق کا روزہ حرام ہے۔", "Haram berpuasa pada hari raya dan hari Tasyrik.",
                   "Bayram günü ve teşrik günlerinde oruç haramdır.", "ঈদের দিন ও তাশরিকের দিনে রোজা হারাম।", "روزه روز عید و ایام تشریق حرام است."), source=MUSLIM),
            step("takbir", t("التكبير والتهليل والتحميد", "Takbir, tahlil and tahmid", "تکبیر، تہلیل اور تحمید", "Takbir, tahlil dan tahmid", "Tekbir, tehlil ve tahmid", "তাকবির, তাহলিল ও তাহমিদ", "تکبیر، تهلیل و تحمید"), source=BUKHARI, dua="eid-takbir"),
            step("quran", t("قراءة القرآن", "Reading the Qur’an", "تلاوت قرآن", "Membaca Al-Qur’an", "Kur’an okumak", "কুরআন তিলাওয়াত", "خواندن قرآن")),
            step("charity", t("الصدقة وصلة الرحم", "Charity and keeping family ties", "صدقہ اور صلہ رحمی", "Sedekah dan silaturahmi", "Sadaka ve sıla-i rahim", "সদকা ও আত্মীয়তার সম্পর্ক", "صدقه و صله رحم")),
            step("night", t("صلاة الليل", "Night prayer", "نماز شب", "Salat malam", "Gece namazı", "রাতের নামাজ", "نماز شب")),
        ]),
        section("sacrificer", t("لمن أراد أن يضحي", "If you intend to offer a sacrifice", "جو قربانی کا ارادہ رکھتا ہو", "Bagi yang hendak berkurban", "Kurban kesecek olan için", "যিনি কুরবানি দিতে চান", "برای کسی که قصد قربانی دارد"), [
            step("hair", t("الإمساك عن قص الشعر والأظافر من أول الشهر حتى يضحي", "Leave the hair and nails uncut from the first of the month until the sacrifice", "یکم سے قربانی تک بال اور ناخن نہ کاٹے",
                           "Tidak memotong rambut dan kuku sejak awal bulan hingga berkurban", "Ayın başından kurbana kadar saç ve tırnak kesmemek", "মাসের শুরু থেকে কুরবানি পর্যন্ত চুল-নখ না কাটা", "کوتاه نکردن مو و ناخن از اول ماه تا قربانی"), source=MUSLIM),
        ]),
    ],
}

UDHIYAH = {
    "id": "udhiyah", "symbol": "leaf", "checklist": "once",
    "title": t("الأضحية", "The Eid sacrifice (udhiyah)", "قربانی", "Kurban (udhiyah)", "Kurban", "কুরবানি", "قربانی عید"),
    "intro": t("سنة مؤكدة عند جمهور العلماء، وواجبة على القادر عند الحنفية.", "A confirmed sunnah according to most scholars, and obligatory for those able according to the Hanafis.",
               "جمہور کے نزدیک سنت مؤکدہ، احناف کے نزدیک صاحبِ استطاعت پر واجب۔", "Sunah muakkadah menurut jumhur ulama, dan wajib bagi yang mampu menurut Hanafiyah.",
               "Âlimlerin çoğuna göre müekked sünnet, Hanefîlere göre gücü yetene vaciptir.", "অধিকাংশ আলেমের মতে সুন্নতে মুয়াক্কাদা, হানাফি মতে সামর্থ্যবানের ওপর ওয়াজিব।",
               "نزد جمهور سنت مؤکد و نزد حنفیان بر توانمند واجب است."),
    "notice": ASK,
    "sections": [
        section("choose", t("الاختيار", "Choosing the animal", "جانور کا انتخاب", "Memilih hewan", "Hayvan seçimi", "পশু নির্বাচন", "انتخاب حیوان"), [
            step("age", t("السن المجزئة", "The minimum age", "کم از کم عمر", "Usia minimal", "Asgari yaş", "ন্যূনতম বয়স", "کمترین سن"),
                 t("الضأن ستة أشهر، والمعز سنة، والبقر سنتان، والإبل خمس سنين.", "Sheep six months, goats one year, cattle two years, camels five years.",
                   "بھیڑ چھ ماہ، بکری ایک سال، گائے دو سال، اونٹ پانچ سال۔", "Domba enam bulan, kambing satu tahun, sapi dua tahun, unta lima tahun.",
                   "Koyun altı ay, keçi bir yıl, sığır iki yıl, deve beş yıl.", "ভেড়া ছয় মাস, ছাগল এক বছর, গরু দুই বছর, উট পাঁচ বছর।", "گوسفند شش ماه، بز یک سال، گاو دو سال، شتر پنج سال."), source=MUSLIM),
            step("defects", t("السلامة من العيوب البينة", "Free of clear defects", "واضح عیوب سے پاک", "Bebas dari cacat yang jelas", "Belirgin kusurlardan uzak", "স্পষ্ট ত্রুটিমুক্ত", "سالم از عیب‌های آشکار"),
                 t("لا تجزئ العوراء البين عورها، ولا المريضة، ولا العرجاء، ولا الهزيلة التي لا مخ فيها.", "Not one plainly blind in an eye, plainly sick, plainly lame, or emaciated.",
                   "صاف کانا، صاف بیمار، صاف لنگڑا یا انتہائی لاغر جائز نہیں۔", "Tidak sah yang jelas buta sebelah, jelas sakit, jelas pincang, atau sangat kurus.",
                   "Açıkça tek gözü kör, hasta, topal veya aşırı zayıf olan geçerli değildir.", "স্পষ্ট একচোখ কানা, অসুস্থ, খোঁড়া বা অতি শীর্ণ পশু চলবে না।", "حیوانی که آشکارا یک‌چشم، بیمار، لنگ یا بسیار لاغر است کفایت نمی‌کند."), source=SUNAN),
            step("share", t("شاة عن الرجل وأهل بيته، والبقرة أو البدنة عن سبعة", "One sheep for a person and their household; a cow or camel for seven", "ایک بکری آدمی اور اس کے گھر والوں کی طرف سے، گائے یا اونٹ سات کی طرف سے",
                            "Satu kambing untuk seseorang dan keluarganya; sapi atau unta untuk tujuh orang", "Bir koyun kişi ve ailesi için; sığır veya deve yedi kişi için", "একটি ছাগল ব্যক্তি ও তার পরিবারের পক্ষে; গরু বা উট সাতজনের পক্ষে",
                            "یک گوسفند برای شخص و خانواده‌اش؛ گاو یا شتر برای هفت نفر"), source=t("رواه مسلم والترمذي", "Muslim and at-Tirmidhi", "مسلم و ترمذی", "HR. Muslim dan at-Tirmidzi", "Müslim ve Tirmizî", "মুসলিম ও তিরমিযি", "مسلم و ترمذی")),
        ]),
        section("do", t("الذبح", "The sacrifice", "ذبح", "Penyembelihan", "Kesim", "জবাই", "ذبح"), [
            step("time", t("بعد صلاة العيد", "After the Eid prayer", "نماز عید کے بعد", "Setelah salat Id", "Bayram namazından sonra", "ঈদের নামাজের পর", "پس از نماز عید"),
                 t("ومن ذبح قبلها فليست أضحية. وآخر وقتها غروب شمس الثاني عشر عند الجمهور، والثالث عشر عند الشافعية وغيرهم.", "Before it, it is not an udhiyah. It ends at sunset on the 12th for the majority, and on the 13th for the Shafi‘is and others.",
                   "اس سے پہلے ذبح قربانی نہیں۔ آخری وقت جمہور کے نزدیک بارہ کا غروب، شافعیہ وغیرہ کے نزدیک تیرہ کا۔",
                   "Sebelumnya bukan kurban. Berakhir saat matahari terbenam tanggal 12 menurut jumhur, dan tanggal 13 menurut Syafi‘iyah dan lainnya.",
                   "Öncesinde kesilen kurban sayılmaz. Çoğunluğa göre 12’nci günün, Şâfiîler ve başkalarına göre 13’üncü günün gün batımında biter.",
                   "এর আগে জবাই করলে কুরবানি নয়। অধিকাংশের মতে ১২ তারিখ সূর্যাস্তে, শাফেয়ি প্রমুখের মতে ১৩ তারিখে শেষ।",
                   "پیش از آن قربانی محسوب نیست. پایان آن نزد جمهور غروب دوازدهم و نزد شافعیان و دیگران سیزدهم است."), source=BUKHARI_MUSLIM),
            step("name", t("التسمية والتكبير والدعاء", "Name Allah, say takbir and the dua", "بسم اللہ، تکبیر اور دعا", "Menyebut nama Allah, bertakbir dan berdoa", "Besmele, tekbir ve dua", "বিসমিল্লাহ, তাকবির ও দোয়া", "نام خدا، تکبیر و دعا"), dua="h-128-1"),
            step("divide", t("الأكل منها والإهداء والصدقة", "Eat of it, give as gifts and in charity", "خود کھائیں، ہدیہ دیں اور صدقہ کریں", "Memakan sebagian, menghadiahkan dan menyedekahkan", "Ondan yemek, hediye etmek ve sadaka vermek", "নিজে খাওয়া, হাদিয়া ও সদকা", "خوردن، هدیه دادن و صدقه"),
                 t("ولا يعطى الجزار منها أجرته.", "The butcher’s wage is not paid from it.", "قصاب کی اجرت اس میں سے نہ دی جائے۔", "Upah tukang jagal tidak diambil darinya.", "Kasabın ücreti ondan verilmez.", "কসাইয়ের মজুরি এ থেকে দেওয়া যাবে না।", "مزد قصاب از آن داده نمی‌شود."),
                 quran=(22, 36, 36), source=BUKHARI_MUSLIM),
        ]),
    ],
}

EID_FITR = {
    "id": "eidFitr", "symbol": "sparkles", "checklist": "once",
    "title": t("عيد الفطر", "Eid al-Fitr", "عید الفطر", "Idulfitri", "Ramazan Bayramı", "ঈদুল ফিতর", "عید فطر"),
    "intro": t("ما يستحب ليلة العيد ويومه.", "What is recommended on the night and day of Eid.", "عید کی رات اور دن کے مستحبات۔", "Yang dianjurkan pada malam dan hari Id.", "Bayram gecesi ve gününde müstehap olanlar.", "ঈদের রাত ও দিনে যা মুস্তাহাব।", "آنچه در شب و روز عید مستحب است."),
    "sections": [
        section("night", t("ليلة العيد", "The night of Eid", "چاند رات", "Malam Id", "Bayram gecesi", "ঈদের রাত", "شب عید"), [
            step("zakat", t("إخراج زكاة الفطر قبل الصلاة", "Give zakat al-fitr before the prayer", "نماز سے پہلے صدقہ فطر", "Menunaikan zakat fitrah sebelum salat", "Fıtır sadakasını namazdan önce vermek", "নামাজের আগে সদকাতুল ফিতর", "پرداخت زکات فطر پیش از نماز"),
                 t("ويجوز قبل العيد بيوم أو يومين. حاسبتها في صفحة رمضان.", "A day or two before Eid is also allowed. Its calculator is on the Ramadan page.", "عید سے ایک دو دن پہلے بھی جائز ہے۔ حساب رمضان کے صفحے میں ہے۔",
                   "Boleh satu atau dua hari sebelumnya. Kalkulatornya ada di halaman Ramadan.", "Bir iki gün önce de caizdir. Hesaplayıcısı Ramazan sayfasındadır.", "এক-দুই দিন আগেও দেওয়া যায়। হিসাব রমজান পাতায়।",
                   "یک یا دو روز پیش هم جایز است. محاسبه‌گر آن در صفحه رمضان است."), source=BUKHARI_MUSLIM),
            step("takbir", t("التكبير من غروب شمس آخر رمضان حتى صلاة العيد", "Takbir from sunset on the last day of Ramadan until the Eid prayer", "رمضان کے آخری دن کے غروب سے نماز عید تک تکبیر", "Takbir sejak matahari terbenam akhir Ramadan hingga salat Id",
                             "Ramazan’ın son günü gün batımından bayram namazına kadar tekbir", "রমজানের শেষ দিনের সূর্যাস্ত থেকে ঈদের নামাজ পর্যন্ত তাকবির", "تکبیر از غروب آخرین روز رمضان تا نماز عید"), quran=(2, 185, 185), dua="eid-takbir"),
        ]),
        section("morning", t("صباح العيد", "Eid morning", "عید کی صبح", "Pagi Id", "Bayram sabahı", "ঈদের সকাল", "صبح عید"), [
            step("wash", t("الاغتسال ولبس أحسن الثياب", "Wash and wear your best clothes", "غسل اور بہترین لباس", "Mandi dan memakai pakaian terbaik", "Gusül ve en güzel elbiseyi giymek", "গোসল ও উত্তম পোশাক", "غسل و پوشیدن بهترین لباس")),
            step("dates", t("أكل تمرات وترًا قبل الخروج", "Eat an odd number of dates before leaving", "نکلنے سے پہلے طاق کھجوریں", "Makan kurma berjumlah ganjil sebelum berangkat", "Çıkmadan önce tek sayıda hurma yemek", "বের হওয়ার আগে বিজোড় খেজুর", "خوردن چند خرما به تعداد فرد پیش از رفتن"), source=BUKHARI),
            step("prayer", t("صلاة العيد ركعتان مع الجماعة", "The Eid prayer, two rak‘ahs in congregation", "نماز عید دو رکعت باجماعت", "Salat Id dua rakaat berjamaah", "Cemaatle iki rekât bayram namazı", "জামাতে দুই রাকাত ঈদের নামাজ", "نماز عید دو رکعت به جماعت"),
                 t("بلا أذان ولا إقامة، والخطبة بعدها.", "Without adhan or iqamah; the sermon comes after it.", "اذان و اقامت کے بغیر، خطبہ بعد میں۔", "Tanpa azan dan ikamah; khotbah sesudahnya.", "Ezansız ve kametsiz; hutbe sonradır.", "আযান ও ইকামত ছাড়া; খুতবা পরে।", "بدون اذان و اقامه؛ خطبه پس از آن است."), source=MUSLIM),
            step("route", t("الذهاب من طريق والعودة من آخر", "Go by one road and return by another", "ایک راستے سے جانا، دوسرے سے واپسی", "Pergi lewat satu jalan dan pulang lewat jalan lain", "Bir yoldan gidip başka yoldan dönmek", "এক পথে যাওয়া, অন্য পথে ফেরা", "رفتن از یک راه و بازگشت از راهی دیگر"), source=BUKHARI),
            step("greet", t("التهنئة وصلة الأرحام وإدخال السرور على الأطفال", "Greet people, visit relatives and gladden the children", "مبارکباد، صلہ رحمی اور بچوں کی خوشی", "Mengucapkan selamat, bersilaturahmi dan menggembirakan anak-anak",
                            "Bayramlaşmak, akraba ziyareti ve çocukları sevindirmek", "শুভেচ্ছা, আত্মীয়তা ও শিশুদের আনন্দ দেওয়া", "تبریک، صله رحم و شاد کردن کودکان")),
        ]),
    ],
}

EID_ADHA = {
    "id": "eidAdha", "symbol": "sparkles", "checklist": "once",
    "title": t("عيد الأضحى", "Eid al-Adha", "عید الاضحیٰ", "Iduladha", "Kurban Bayramı", "ঈদুল আযহা", "عید قربان"),
    "intro": t("ما يستحب يوم العيد وأيام التشريق.", "What is recommended on Eid day and the days of Tashriq.", "عید اور ایام تشریق کے مستحبات۔", "Yang dianjurkan pada hari Id dan hari Tasyrik.", "Bayram günü ve teşrik günlerinde müstehap olanlar.", "ঈদের দিন ও তাশরিকের দিনে যা মুস্তাহাব।", "آنچه در روز عید و ایام تشریق مستحب است."),
    "sections": [
        section("takbir", t("التكبير", "Takbir", "تکبیر", "Takbir", "Tekbir", "তাকবির", "تکبیر"), [
            step("takbir", t("بعد الصلوات المفروضة من فجر عرفة إلى عصر آخر أيام التشريق", "After each obligatory prayer from Fajr of Arafah to ‘Asr of the last day of Tashriq", "عرفہ کی فجر سے آخری یوم تشریق کی عصر تک ہر فرض نماز کے بعد",
                             "Setelah salat wajib sejak Subuh Arafah hingga Asar hari Tasyrik terakhir", "Arefe sabahından teşrik günlerinin son ikindisine kadar farz namazlardan sonra", "আরাফার ফজর থেকে তাশরিকের শেষ দিনের আসর পর্যন্ত প্রতি ফরজ নামাজের পর",
                             "پس از نمازهای واجب از فجر عرفه تا عصر آخرین روز تشریق"), quran=(2, 203, 203), dua="eid-takbir"),
        ]),
        section("day", t("يوم العيد", "Eid day", "عید کا دن", "Hari Id", "Bayram günü", "ঈদের দিন", "روز عید"), [
            step("prayer", t("الاغتسال ثم صلاة العيد", "Wash, then the Eid prayer", "غسل پھر نماز عید", "Mandi lalu salat Id", "Gusül, sonra bayram namazı", "গোসল, তারপর ঈদের নামাজ", "غسل و سپس نماز عید"), source=MUSLIM),
            step("eat", t("تأخير الأكل حتى يأكل من أضحيته", "Delay eating until you eat from the sacrifice", "قربانی کا گوشت کھانے تک کھانا مؤخر کرنا", "Menunda makan hingga memakan dari kurbannya", "Kurban etinden yiyinceye kadar yemeği ertelemek", "কুরবানির গোশত খাওয়া পর্যন্ত খাওয়া বিলম্ব করা", "به تأخیر انداختن خوردن تا خوردن از قربانی"), source=TIRMIDHI),
            step("route", t("مخالفة الطريق", "Return by a different road", "واپسی دوسرے راستے سے", "Pulang lewat jalan lain", "Dönüşte yolu değiştirmek", "ভিন্ন পথে ফেরা", "بازگشت از راهی دیگر"), source=BUKHARI),
        ]),
    ],
}

TRAVEL = {
    "id": "travel", "symbol": "airplane", "checklist": "none",
    "title": t("أحكام صلاة المسافر", "The traveller’s prayer", "مسافر کی نماز", "Salat musafir", "Yolcunun namazı", "মুসাফিরের নামাজ", "نماز مسافر"),
    "notice": ASK,
    "sections": [
        section("shorten", t("القصر", "Shortening (qasr)", "قصر", "Qashar", "Kısaltma (kasr)", "কসর", "قصر"), [
            step("which", t("الظهر والعصر والعشاء ركعتان", "Dhuhr, ‘Asr and ‘Isha become two rak‘ahs", "ظہر، عصر اور عشاء دو رکعت", "Zuhur, Asar dan Isya menjadi dua rakaat", "Öğle, ikindi ve yatsı iki rekât", "যোহর, আসর ও এশা দুই রাকাত", "ظهر، عصر و عشا دو رکعت"),
                 t("ولا تقصر الفجر ولا المغرب.", "Fajr and Maghrib are not shortened.", "فجر اور مغرب میں قصر نہیں۔", "Subuh dan Magrib tidak diqashar.", "Sabah ve akşam kısaltılmaz.", "ফজর ও মাগরিবে কসর নেই।", "فجر و مغرب قصر نمی‌شود."), quran=(4, 101, 101), source=BUKHARI_MUSLIM),
            step("distance", t("المسافة نحو ثمانين كيلومترًا", "A distance of about 80 km", "تقریباً اسی کلومیٹر کا فاصلہ", "Jarak sekitar 80 km", "Yaklaşık 80 km mesafe", "প্রায় ৮০ কিলোমিটার দূরত্ব", "مسافتی حدود ۸۰ کیلومتر"),
                 t("على قول الجمهور، ويبدأ القصر بعد مفارقة عمران بلدك. ومن العلماء من يرجعه إلى العرف.", "According to the majority; shortening begins once you leave your town. Some scholars leave it to custom.",
                   "جمہور کے نزدیک؛ قصر بستی سے نکلنے پر شروع۔ بعض علماء عرف پر چھوڑتے ہیں۔", "Menurut jumhur; qashar dimulai setelah meninggalkan batas kota. Sebagian ulama mengembalikannya pada kebiasaan.",
                   "Çoğunluğa göre; kısaltma şehirden çıkınca başlar. Bazı âlimler örfe bırakır. Hanefîlerde mesafe yaklaşık 90 km’dir.", "অধিকাংশের মতে; শহর ছাড়ার পর কসর শুরু। কোনো কোনো আলেম প্রচলনের ওপর ছেড়ে দেন।",
                   "نزد جمهور؛ قصر پس از خروج از آبادی آغاز می‌شود. برخی عالمان آن را به عرف وا می‌گذارند.")),
            step("stay", t("مدة الإقامة", "Length of stay", "قیام کی مدت", "Lama tinggal", "Kalış süresi", "অবস্থানের মেয়াদ", "مدت اقامت"),
                 t("من نوى إقامة أكثر من أربعة أيام أتم عند الجمهور، وعند الحنفية خمسة عشر يومًا.", "Whoever intends to stay more than four days prays in full according to the majority; for the Hanafis it is fifteen days.",
                   "چار دن سے زیادہ قیام کی نیت ہو تو جمہور کے نزدیک پوری نماز؛ احناف کے نزدیک پندرہ دن۔", "Yang berniat tinggal lebih dari empat hari salat sempurna menurut jumhur; menurut Hanafiyah lima belas hari.",
                   "Dört günden fazla kalmaya niyet eden çoğunluğa göre tam kılar; Hanefîlerde on beş gündür.", "চার দিনের বেশি থাকার নিয়ত করলে অধিকাংশের মতে পূর্ণ নামাজ; হানাফি মতে পনেরো দিন।",
                   "هر که قصد اقامت بیش از چهار روز کند نزد جمهور کامل می‌خواند؛ نزد حنفیان پانزده روز.")),
        ]),
        section("combine", t("الجمع", "Combining (jam‘)", "جمع", "Jamak", "Birleştirme (cem)", "একত্রীকরণ", "جمع"), [
            step("pairs", t("الظهر مع العصر، والمغرب مع العشاء", "Dhuhr with ‘Asr, and Maghrib with ‘Isha", "ظہر عصر کے ساتھ، مغرب عشاء کے ساتھ", "Zuhur dengan Asar, Magrib dengan Isya", "Öğle ile ikindi, akşam ile yatsı", "যোহর-আসর, মাগরিব-এশা", "ظهر با عصر و مغرب با عشا"),
                 t("تقديمًا في وقت الأولى أو تأخيرًا إلى وقت الثانية عند الجمهور. والحنفية لا يرون الجمع إلا في عرفة ومزدلفة.", "Early in the first’s time or late in the second’s, according to the majority. The Hanafis combine only at Arafah and Muzdalifah.",
                   "جمہور کے نزدیک پہلی کے وقت تقدیماً یا دوسری کے وقت تاخیراً۔ احناف صرف عرفات و مزدلفہ میں۔", "Taqdim di waktu pertama atau ta’khir di waktu kedua menurut jumhur. Hanafiyah hanya di Arafah dan Muzdalifah.",
                   "Çoğunluğa göre ilkinin vaktinde (takdim) veya ikincisinin vaktinde (tehir). Hanefîler yalnız Arafat ve Müzdelife’de cem eder.", "অধিকাংশের মতে প্রথমটির সময়ে বা দ্বিতীয়টির সময়ে। হানাফিরা শুধু আরাফা ও মুযদালিফায়।",
                   "نزد جمهور جمع تقدیم در وقت اول یا تأخیر در وقت دوم. حنفیان تنها در عرفه و مزدلفه جمع می‌کنند."), source=BUKHARI_MUSLIM),
        ]),
        section("duas", t("أدعية السفر", "Duas of travel", "سفر کی دعائیں", "Doa safar", "Yolculuk duaları", "সফরের দোয়া", "دعاهای سفر"), [
            step("travelDua", t("دعاء السفر", "The dua of travel", "دعائے سفر", "Doa bepergian", "Yolculuk duası", "সফরের দোয়া", "دعای سفر"), source=MUSLIM, dua="t-safar"),
        ]),
    ],
}

KIDS_WUDU = {
    "id": "kidsWudu", "symbol": "drop", "checklist": "once", "kids": True,
    "title": t("أتعلم الوضوء", "I learn wudu", "میں وضو سیکھتا ہوں", "Aku belajar wudu", "Abdest öğreniyorum", "আমি অজু শিখি", "وضو یاد می‌گیرم"),
    "intro": t("نتوضأ قبل الصلاة لنقف بين يدي الله ونحن أنقياء.", "We make wudu before prayer so we stand before Allah clean.", "نماز سے پہلے وضو کرتے ہیں تاکہ اللہ کے سامنے پاک کھڑے ہوں۔", "Kita berwudu sebelum salat agar menghadap Allah dalam keadaan suci.",
               "Allah’ın huzuruna tertemiz çıkmak için namazdan önce abdest alırız.", "নামাজের আগে অজু করি, যেন আল্লাহর সামনে পবিত্র হয়ে দাঁড়াই।", "پیش از نماز وضو می‌گیریم تا پاک در برابر خدا بایستیم."),
    "sections": [
        section("steps", t("الخطوات بالترتيب", "The steps in order", "ترتیب سے مراحل", "Langkah berurutan", "Sırayla adımlar", "ধারাবাহিক ধাপ", "مراحل به ترتیب"), [
            step("bismillah", t("أنوي وأقول: بسم الله", "I intend it and say: Bismillah", "نیت کرتا ہوں اور کہتا ہوں: بسم اللہ", "Aku berniat dan mengucap: Bismillah", "Niyet eder, “Bismillah” derim", "নিয়ত করি ও বলি: বিসমিল্লাহ", "نیت می‌کنم و می‌گویم: بسم الله")),
            step("hands", t("أغسل كفيّ ثلاث مرات", "I wash my hands three times", "ہاتھ تین بار دھوتا ہوں", "Aku membasuh kedua telapak tangan tiga kali", "Ellerimi üç kez yıkarım", "দুই হাতের কবজি তিনবার ধুই", "دست‌هایم را سه بار می‌شویم")),
            step("mouth", t("أتمضمض وأستنشق ثلاثًا", "I rinse my mouth and nose three times", "تین بار کلی اور ناک میں پانی", "Aku berkumur dan membersihkan hidung tiga kali", "Ağzıma ve burnuma üç kez su veririm", "তিনবার কুলি করি ও নাকে পানি দিই", "سه بار دهان و بینی را می‌شویم")),
            step("face", t("أغسل وجهي ثلاثًا", "I wash my face three times", "چہرہ تین بار دھوتا ہوں", "Aku membasuh wajah tiga kali", "Yüzümü üç kez yıkarım", "মুখ তিনবার ধুই", "صورتم را سه بار می‌شویم")),
            step("arms", t("أغسل يديّ إلى المرفقين: اليمنى ثم اليسرى", "I wash my arms to the elbows: right, then left", "کہنیوں تک ہاتھ: دایاں پھر بایاں", "Aku membasuh tangan sampai siku: kanan lalu kiri", "Kollarımı dirseklere kadar: önce sağ, sonra sol", "কনুই পর্যন্ত হাত: ডান, তারপর বাম", "دست‌ها تا آرنج: راست، سپس چپ")),
            step("head", t("أمسح رأسي وأذنيّ مرة", "I wipe my head and ears once", "سر اور کانوں کا ایک بار مسح", "Aku mengusap kepala dan telinga sekali", "Başımı ve kulaklarımı bir kez mesh ederim", "মাথা ও কান একবার মাসেহ করি", "سر و گوش‌هایم را یک بار مسح می‌کنم")),
            step("feet", t("أغسل قدميّ إلى الكعبين: اليمنى ثم اليسرى", "I wash my feet to the ankles: right, then left", "ٹخنوں تک پاؤں: دایاں پھر بایاں", "Aku membasuh kaki sampai mata kaki: kanan lalu kiri", "Ayaklarımı topuklara kadar: önce sağ, sonra sol", "গোড়ালি পর্যন্ত পা: ডান, তারপর বাম", "پاها تا قوزک: راست، سپس چپ")),
            step("after", t("أقول الذكر بعد الوضوء", "I say the dhikr after wudu", "وضو کے بعد کا ذکر پڑھتا ہوں", "Aku membaca doa setelah wudu", "Abdest sonrası duayı okurum", "অজুর পরের দোয়া পড়ি", "ذکر پس از وضو را می‌گویم"), dua=["h-10-1", "h-10-2"]),
        ]),
    ],
}

KIDS_PRAYER = {
    "id": "kidsPrayer", "symbol": "figure.stand", "checklist": "once", "kids": True,
    "title": t("أتعلم الصلاة", "I learn to pray", "میں نماز سیکھتا ہوں", "Aku belajar salat", "Namaz öğreniyorum", "আমি নামাজ শিখি", "نماز یاد می‌گیرم"),
    "intro": t("ركعة واحدة من أولها إلى آخرها. تعلّمها مع والديك أو معلمك.", "One rak‘ah from start to finish. Learn it with your parents or teacher.", "ایک رکعت شروع سے آخر تک۔ والدین یا استاد کے ساتھ سیکھیں۔", "Satu rakaat dari awal hingga akhir. Pelajari bersama orang tua atau guru.",
               "Baştan sona bir rekât. Annen, baban veya öğretmeninle öğren.", "শুরু থেকে শেষ এক রাকাত। বাবা-মা বা শিক্ষকের সঙ্গে শেখো।", "یک رکعت از آغاز تا پایان. با پدر و مادر یا معلم یاد بگیر."),
    "notice": t("تختلف المذاهب في بعض الهيئات، كموضع اليدين ورفعهما، وكلها ثابتة عن أهل العلم.", "The schools differ on some details, such as where to place and when to raise the hands.", "ہاتھ باندھنے اور اٹھانے جیسی بعض تفصیلات میں مسالک کا اختلاف ہے۔",
                "Mazhab berbeda dalam sebagian rincian, seperti letak dan mengangkat tangan.", "Ellerin yeri ve kaldırılması gibi bazı ayrıntılarda mezhepler farklıdır.", "হাত রাখা ও তোলার মতো কিছু খুঁটিনাটিতে মাযহাবভেদে পার্থক্য আছে।", "مذاهب در برخی جزئیات مانند جای دست‌ها و بلند کردن آن اختلاف دارند."),
    "sections": [
        section("rakah", t("الركعة الأولى", "The first rak‘ah", "پہلی رکعت", "Rakaat pertama", "Birinci rekât", "প্রথম রাকাত", "رکعت اول"), [
            step("stand", t("أقف باتجاه القبلة وأنوي", "I stand facing the qiblah and intend the prayer", "قبلہ رخ کھڑا ہو کر نیت کرتا ہوں", "Aku berdiri menghadap kiblat dan berniat", "Kıbleye dönüp niyet ederim", "কিবলামুখী হয়ে দাঁড়াই ও নিয়ত করি", "رو به قبله می‌ایستم و نیت می‌کنم")),
            step("takbir", t("أرفع يديّ وأقول: الله أكبر", "I raise my hands and say: Allahu akbar", "ہاتھ اٹھا کر کہتا ہوں: اللہ اکبر", "Aku mengangkat tangan dan mengucap: Allahu akbar", "Ellerimi kaldırır “Allahu ekber” derim", "হাত তুলে বলি: আল্লাহু আকবার", "دست‌ها را بالا می‌برم و می‌گویم: الله اکبر")),
            step("fatihah", t("أقرأ الفاتحة ثم سورة قصيرة", "I recite al-Fatihah, then a short surah", "سورہ فاتحہ پھر ایک چھوٹی سورت", "Aku membaca al-Fatihah lalu surah pendek", "Fâtiha’yı, sonra kısa bir sûre okurum", "সূরা ফাতিহা, তারপর একটি ছোট সূরা", "فاتحه و سپس سوره‌ای کوتاه می‌خوانم"), quran=(1, 1, 7)),
            step("ruku", t("أركع وأقول: سبحان ربي العظيم", "I bow and say: Subhana Rabbiyal-‘Azim", "رکوع میں کہتا ہوں: سبحان ربی العظیم", "Aku rukuk dan mengucap: Subhana Rabbiyal ‘Azhim", "Rükûda “Sübhâne Rabbiye’l-azîm” derim", "রুকুতে বলি: সুবহানা রাব্বিয়াল আযিম", "رکوع می‌کنم و می‌گویم: سبحان ربی العظیم"), dua="h-18-1"),
            step("rise", t("أرفع وأقول: سمع الله لمن حمده، ربنا ولك الحمد", "I rise and say: Sami‘a-llahu liman hamidah, Rabbana wa lakal-hamd", "اٹھ کر کہتا ہوں: سمع اللہ لمن حمدہ، ربنا ولک الحمد", "Aku bangkit: Sami‘allahu liman hamidah, Rabbana wa lakal hamd",
                            "Doğrulur “Semiallahu limen hamideh, Rabbenâ ve leke’l-hamd” derim", "উঠে বলি: সামিআল্লাহু লিমান হামিদাহ, রাব্বানা ওয়া লাকাল হামদ", "برمی‌خیزم و می‌گویم: سمع الله لمن حمده، ربنا ولک الحمد"), dua=["h-19-1", "h-19-2"]),
            step("sujud", t("أسجد وأقول: سبحان ربي الأعلى", "I prostrate and say: Subhana Rabbiyal-A‘la", "سجدے میں کہتا ہوں: سبحان ربی الاعلیٰ", "Aku sujud dan mengucap: Subhana Rabbiyal A‘la", "Secdede “Sübhâne Rabbiye’l-a‘lâ” derim", "সিজদায় বলি: সুবহানা রাব্বিয়াল আলা", "سجده می‌کنم و می‌گویم: سبحان ربی الاعلی"), dua="h-20-1"),
            step("sit", t("أجلس وأقول: رب اغفر لي، ثم أسجد ثانية", "I sit and say: Rabbi-ghfir li, then prostrate again", "بیٹھ کر کہتا ہوں: رب اغفر لی، پھر دوسرا سجدہ", "Aku duduk: Rabbighfir li, lalu sujud lagi", "Oturur “Rabbiğfir lî” der, tekrar secde ederim", "বসে বলি: রাব্বিগফির লি, আবার সিজদা করি", "می‌نشینم و می‌گویم: رب اغفر لی، سپس دوباره سجده می‌کنم"), dua="h-21-1"),
            step("tashahhud", t("في آخر الصلاة: التشهد ثم السلام يمينًا ويسارًا", "At the end: the tashahhud, then salam to the right and left", "آخر میں تشہد پھر دائیں بائیں سلام", "Di akhir: tasyahud lalu salam ke kanan dan kiri", "Sonunda teşehhüd, sonra sağa ve sola selam", "শেষে তাশাহহুদ, তারপর ডানে-বামে সালাম", "در پایان: تشهد و سپس سلام به راست و چپ"), dua=["h-23-1", "h-24-1"]),
        ]),
    ],
}

GUIDES = [UMRAH, HAJJ, LAST_TEN, TEN_DAYS, UDHIYAH, EID_FITR, EID_ADHA, TRAVEL, KIDS_WUDU, KIDS_PRAYER]
