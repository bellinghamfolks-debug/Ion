#!/usr/bin/env python3
"""Writes the curated adhkar/duas/daily-ayah/reciter files bundled with the app.

Quranic entries are stored by reference only; the app shows them from the verified
Quran database, so no Quranic text is typed here. Hadith-based entries carry their
Arabic text and the collections that report them. All entries ship with
reviewStatus "pending" until a qualified reviewer approves them in the admin
dashboard (see docs/RELIGIOUS_REVIEW.md).
"""
import json, pathlib

OUT = pathlib.Path(__file__).resolve().parents[2] / "ios" / "Mihrab" / "Resources" / "Content"
OUT.mkdir(parents=True, exist_ok=True)

SURAH_NAMES = {2: "البقرة", 3: "آل عمران", 7: "الأعراف", 14: "إبراهيم", 18: "الكهف", 20: "طه", 21: "الأنبياء",
               25: "الفرقان", 28: "القصص", 43: "الزخرف", 59: "الحشر"}


def _ar(n):
    return "".join("٠١٢٣٤٥٦٧٨٩"[int(c)] for c in str(n))


def q(id, surah, frm, to=None, repeat=1, source="", en=""):
    to = to or frm
    if not source and surah in SURAH_NAMES:
        # Quranic items cite their place in the mushaf.
        source = f"سورة {SURAH_NAMES[surah]} {_ar(frm)}" + ("" if frm == to else f"–{_ar(to)}")
    return {"id": id, "type": "quran", "quran": {"surah": surah, "from": frm, "to": to},
            "repeat": repeat, "source": source, "meaning_en": en}

def h(id, text, repeat=1, source="", en=""):
    return {"id": id, "type": "hadith", "text": text, "repeat": repeat, "source": source, "meaning_en": en}

AYAT_KURSI_SRC = "النسائي في عمل اليوم والليلة، والحاكم"
MUAWWIDHAT_SRC = "أبو داود والترمذي"

morning = [
    q("m-kursi", 2, 255, source=AYAT_KURSI_SRC, en="Ayat al-Kursi."),
    q("m-ikhlas", 112, 1, 4, 3, MUAWWIDHAT_SRC, "Surat al-Ikhlas, three times."),
    q("m-falaq", 113, 1, 5, 3, MUAWWIDHAT_SRC, "Surat al-Falaq, three times."),
    q("m-nas", 114, 1, 6, 3, MUAWWIDHAT_SRC, "Surat an-Nas, three times."),
    h("m-asbahna", "أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذَا الْيَوْمِ وَخَيْرَ مَا بَعْدَهُ، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذَا الْيَوْمِ وَشَرِّ مَا بَعْدَهُ، رَبِّ أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ، رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ", 1, "صحيح مسلم",
      "We have entered the morning and the dominion belongs to Allah; praise is for Allah. I ask You for the good of this day and what follows it, and seek refuge in You from its evil and what follows it, from laziness, the misery of old age, and the punishment of the Fire and the grave."),
    h("m-bika", "اللَّهُمَّ بِكَ أَصْبَحْنَا، وَبِكَ أَمْسَيْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ النُّشُورُ", 1, "الترمذي وأبو داود",
      "O Allah, by You we enter the morning and the evening, by You we live and die, and to You is the resurrection."),
    h("m-sayyid", "اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ", 1, "صحيح البخاري",
      "The master supplication for forgiveness: O Allah, You are my Lord; You created me and I am Your servant. I acknowledge Your favour and my sin, so forgive me, for none forgives sins but You."),
    h("m-fitra", "أَصْبَحْنَا عَلَى فِطْرَةِ الْإِسْلَامِ، وَعَلَى كَلِمَةِ الْإِخْلَاصِ، وَعَلَى دِينِ نَبِيِّنَا مُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ، وَعَلَى مِلَّةِ أَبِينَا إِبْرَاهِيمَ، حَنِيفًا مُسْلِمًا، وَمَا كَانَ مِنَ الْمُشْرِكِينَ", 1, "مسند أحمد",
      "We have entered the morning upon the natural way of Islam, the word of sincerity, the religion of our Prophet Muhammad, and the way of our father Ibrahim."),
    h("m-afiya", "اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَافِيَةَ فِي الدُّنْيَا وَالْآخِرَةِ، اللَّهُمَّ إِنِّي أَسْأَلُكَ الْعَفْوَ وَالْعَافِيَةَ فِي دِينِي وَدُنْيَايَ وَأَهْلِي وَمَالِي، اللَّهُمَّ اسْتُرْ عَوْرَاتِي، وَآمِنْ رَوْعَاتِي، اللَّهُمَّ احْفَظْنِي مِنْ بَيْنِ يَدَيَّ، وَمِنْ خَلْفِي، وَعَنْ يَمِينِي، وَعَنْ شِمَالِي، وَمِنْ فَوْقِي، وَأَعُوذُ بِعَظَمَتِكَ أَنْ أُغْتَالَ مِنْ تَحْتِي", 1, "أبو داود وابن ماجه",
      "O Allah, I ask You for well-being in this world and the next, for pardon and well-being in my religion, worldly life, family and wealth; conceal my faults, calm my fears, and guard me from every side."),
    h("m-alim", "اللَّهُمَّ عَالِمَ الْغَيْبِ وَالشَّهَادَةِ، فَاطِرَ السَّمَاوَاتِ وَالْأَرْضِ، رَبَّ كُلِّ شَيْءٍ وَمَلِيكَهُ، أَشْهَدُ أَنْ لَا إِلَهَ إِلَّا أَنْتَ، أَعُوذُ بِكَ مِنْ شَرِّ نَفْسِي، وَمِنْ شَرِّ الشَّيْطَانِ وَشِرْكِهِ، وَأَنْ أَقْتَرِفَ عَلَى نَفْسِي سُوءًا، أَوْ أَجُرَّهُ إِلَى مُسْلِمٍ", 1, "الترمذي وأبو داود",
      "O Allah, Knower of the unseen and the seen, Creator of the heavens and the earth, I seek refuge in You from the evil of my soul and of Satan, and from harming myself or another Muslim."),
    h("m-bismillah", "بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ", 3, "أبو داود والترمذي",
      "In the name of Allah, with whose name nothing on earth or in heaven can cause harm, and He is the All-Hearing, the All-Knowing."),
    h("m-radeet", "رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ صَلَّى اللَّهُ عَلَيْهِ وَسَلَّمَ نَبِيًّا", 3, "أبو داود والترمذي",
      "I am pleased with Allah as my Lord, Islam as my religion and Muhammad as my Prophet."),
    h("m-hayy", "يَا حَيُّ يَا قَيُّومُ بِرَحْمَتِكَ أَسْتَغِيثُ، أَصْلِحْ لِي شَأْنِي كُلَّهُ، وَلَا تَكِلْنِي إِلَى نَفْسِي طَرْفَةَ عَيْنٍ", 1, "النسائي في عمل اليوم والليلة، والحاكم",
      "O Ever-Living, O Sustainer, by Your mercy I seek help: set right all my affairs and do not leave me to myself for the blink of an eye."),
    h("m-subhan", "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", 100, "صحيح مسلم", "Glory be to Allah and praise be to Him."),
    h("m-tahlil", "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", 10, "النسائي في عمل اليوم والليلة",
      "None has the right to be worshipped but Allah alone, without partner; His is the dominion and the praise, and He has power over all things."),
    h("m-istighfar", "أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ", 100, "صحيح البخاري وصحيح مسلم", "I seek Allah's forgiveness and turn to Him in repentance."),
    # From Hisn al-Muslim (chapter: morning and evening adhkar), with the references it gives.
    h("m-ashhaduk", "اللهم إني أصبحت أشهدك، وأشهد حملة عرشك، وملائكتك، وجميع خلقك، أنك أنت الله لا إله إلا أنت وحدك لا شريك لك، وأن محمداً عبدك ورسولك", 4,
      "أبو داود 4/317، والبخاري في الأدب المفرد 1201، والنسائي في عمل اليوم والليلة 9",
      "O Allah, this morning I call You, the bearers of Your Throne, Your angels and all Your creation to witness that You are Allah, none has the right to be worshipped but You alone, and that Muhammad is Your servant and Messenger."),
    h("m-nima", "اللهم ما أصبح بي من نعمة أو بأحد من خلقك فمنك وحدك لا شريك لك، فلك الحمد ولك الشكر", 1,
      "أبو داود 4/318، والنسائي في عمل اليوم والليلة 7، وابن حبان",
      "O Allah, whatever blessing I or any of Your creation have this morning is from You alone, without partner; Yours is the praise and the thanks."),
    h("m-afini", "اللهم عافني في بدني، اللهم عافني في سمعي، اللهم عافني في بصري، لا إله إلا أنت. اللهم إني أعوذ بك من الكفر والفقر، اللهم إني أعوذ بك من عذاب القبر، لا إله إلا أنت", 3,
      "أبو داود 4/324، وأحمد 5/42، والنسائي في عمل اليوم والليلة 22",
      "O Allah, grant me well-being in my body, my hearing and my sight. I seek refuge in You from disbelief, poverty and the punishment of the grave."),
    h("m-hasbi", "حسبي الله لا إله إلا هو، عليه توكلت، وهو رب العرش العظيم", 7, "ابن السني 71، وأبو داود 4/321",
      "Allah is sufficient for me; none has the right to be worshipped but Him. In Him I trust, and He is Lord of the mighty Throne."),
    h("m-fathahu", "أصبحنا وأصبح الملك لله رب العالمين، اللهم إني أسألك خير هذا اليوم: فتحه، ونصره، ونوره، وبركته، وهداه، وأعوذ بك من شر ما فيه وشر ما بعده", 1,
      "أبو داود 4/322",
      "We have entered the morning and the dominion belongs to Allah, Lord of the worlds. O Allah, I ask You for the good of this day: its opening, victory, light, blessing and guidance."),
    h("m-tahlil100", "لا إله إلا الله وحده لا شريك له، له الملك وله الحمد، وهو على كل شيء قدير", 100, "البخاري 4/95، ومسلم 4/2071",
      "One hundred times in the day: none has the right to be worshipped but Allah alone, without partner."),
    h("m-adada", "سبحان الله وبحمده عدد خلقه، ورضا نفسه، وزنة عرشه، ومداد كلماته", 3, "مسلم 4/2090",
      "Glory and praise be to Allah, as many as His creation, as much as pleases Him, as weighty as His Throne and as abundant as His words."),
    h("m-ilman", "اللهم إني أسألك علماً نافعاً، ورزقاً طيباً، وعملاً متقبلاً", 1, "ابن ماجه 925، وابن السني 54",
      "O Allah, I ask You for beneficial knowledge, good provision and accepted deeds."),
    h("m-salat", "اللهم صل وسلم على نبينا محمد", 10, "الطبراني بإسنادين أحدهما جيد (صحيح الترغيب والترهيب 1/273)",
      "O Allah, send blessings and peace upon our Prophet Muhammad."),
]

evening = [
    q("e-kursi", 2, 255, source=AYAT_KURSI_SRC, en="Ayat al-Kursi."),
    q("e-baqarah-end", 2, 285, 286, 1, "صحيح البخاري وصحيح مسلم", "The last two verses of al-Baqarah, recited at night."),
    q("e-ikhlas", 112, 1, 4, 3, MUAWWIDHAT_SRC, "Surat al-Ikhlas, three times."),
    q("e-falaq", 113, 1, 5, 3, MUAWWIDHAT_SRC, "Surat al-Falaq, three times."),
    q("e-nas", 114, 1, 6, 3, MUAWWIDHAT_SRC, "Surat an-Nas, three times."),
    h("e-amsayna", "أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، رَبِّ أَسْأَلُكَ خَيْرَ مَا فِي هَذِهِ اللَّيْلَةِ وَخَيْرَ مَا بَعْدَهَا، وَأَعُوذُ بِكَ مِنْ شَرِّ مَا فِي هَذِهِ اللَّيْلَةِ وَشَرِّ مَا بَعْدَهَا، رَبِّ أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ، رَبِّ أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ", 1, "صحيح مسلم",
      "We have entered the evening and the dominion belongs to Allah. I ask You for the good of this night and what follows it, and seek refuge in You from its evil and what follows it."),
    h("e-bika", "اللَّهُمَّ بِكَ أَمْسَيْنَا، وَبِكَ أَصْبَحْنَا، وَبِكَ نَحْيَا، وَبِكَ نَمُوتُ، وَإِلَيْكَ الْمَصِيرُ", 1, "الترمذي وأبو داود",
      "O Allah, by You we enter the evening and the morning, by You we live and die, and to You is the return."),
    h("e-sayyid", morning[6]["text"], 1, "صحيح البخاري", morning[6]["meaning_en"]),
    h("e-afiya", morning[8]["text"], 1, "أبو داود وابن ماجه", morning[8]["meaning_en"]),
    h("e-alim", morning[9]["text"], 1, "الترمذي وأبو داود", morning[9]["meaning_en"]),
    h("e-bismillah", morning[10]["text"], 3, "أبو داود والترمذي", morning[10]["meaning_en"]),
    h("e-radeet", morning[11]["text"], 3, "أبو داود والترمذي", morning[11]["meaning_en"]),
    h("e-hayy", morning[12]["text"], 1, "النسائي في عمل اليوم والليلة، والحاكم", morning[12]["meaning_en"]),
    h("e-kalimat", "أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ", 3, "صحيح مسلم",
      "I seek refuge in the perfect words of Allah from the evil of what He has created."),
    h("e-subhan", "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", 100, "صحيح مسلم", "Glory be to Allah and praise be to Him."),
    h("e-ashhaduk", "اللهم إني أمسيت أشهدك، وأشهد حملة عرشك، وملائكتك، وجميع خلقك، أنك أنت الله لا إله إلا أنت وحدك لا شريك لك، وأن محمداً عبدك ورسولك", 4,
      "أبو داود 4/317، والبخاري في الأدب المفرد 1201، والنسائي في عمل اليوم والليلة 9", "The evening form of the testimony, four times."),
    h("e-nima", "اللهم ما أمسى بي من نعمة أو بأحد من خلقك فمنك وحدك لا شريك لك، فلك الحمد ولك الشكر", 1,
      "أبو داود 4/318، والنسائي في عمل اليوم والليلة 7، وابن حبان", "Whatever blessing I or any of Your creation have this evening is from You alone."),
    h("e-afini", "اللهم عافني في بدني، اللهم عافني في سمعي، اللهم عافني في بصري، لا إله إلا أنت. اللهم إني أعوذ بك من الكفر والفقر، اللهم إني أعوذ بك من عذاب القبر، لا إله إلا أنت", 3,
      "أبو داود 4/324، وأحمد 5/42، والنسائي في عمل اليوم والليلة 22", "Well-being in body, hearing and sight; refuge from disbelief, poverty and the punishment of the grave."),
    h("e-hasbi", "حسبي الله لا إله إلا هو، عليه توكلت، وهو رب العرش العظيم", 7, "ابن السني 71، وأبو داود 4/321",
      "Allah is sufficient for me; in Him I trust, and He is Lord of the mighty Throne."),
    h("e-fathaha", "أمسينا وأمسى الملك لله رب العالمين، اللهم إني أسألك خير هذه الليلة: فتحها، ونصرها، ونورها، وبركتها، وهداها، وأعوذ بك من شر ما فيها وشر ما بعدها", 1,
      "أبو داود 4/322", "The good of this night: its opening, victory, light, blessing and guidance."),
    h("e-fitra", "أمسينا على فطرة الإسلام، وعلى كلمة الإخلاص، وعلى دين نبينا محمد صلى الله عليه وسلم، وعلى ملة أبينا إبراهيم، حنيفاً مسلماً، وما كان من المشركين", 1,
      "أحمد 3/406، وابن السني 34", "We have entered the evening upon the natural way of Islam and the religion of our Prophet Muhammad."),
    h("e-tahlil", "لا إله إلا الله وحده لا شريك له، له الملك وله الحمد، وهو على كل شيء قدير", 10, "النسائي في عمل اليوم والليلة 24",
      "None has the right to be worshipped but Allah alone, without partner, ten times."),
    h("e-salat", "اللهم صل وسلم على نبينا محمد", 10, "الطبراني بإسنادين أحدهما جيد (صحيح الترغيب والترهيب 1/273)",
      "O Allah, send blessings and peace upon our Prophet Muhammad."),
]

after_prayer = [
    h("p-istighfar", "أَسْتَغْفِرُ اللَّهَ", 3, "صحيح مسلم", "I seek Allah's forgiveness."),
    h("p-salam", "اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ، تَبَارَكْتَ يَا ذَا الْجَلَالِ وَالْإِكْرَامِ", 1, "صحيح مسلم",
      "O Allah, You are Peace and from You is peace. Blessed are You, Possessor of majesty and honour."),
    h("p-tahlil", "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، اللَّهُمَّ لَا مَانِعَ لِمَا أَعْطَيْتَ، وَلَا مُعْطِيَ لِمَا مَنَعْتَ، وَلَا يَنْفَعُ ذَا الْجَدِّ مِنْكَ الْجَدُّ", 1, "صحيح البخاري وصحيح مسلم",
      "None withholds what You give, none gives what You withhold, and the wealth of the wealthy avails nothing against You."),
    h("p-subhanallah", "سُبْحَانَ اللَّهِ", 33, "صحيح مسلم", "Glory be to Allah."),
    h("p-alhamdulillah", "الْحَمْدُ لِلَّهِ", 33, "صحيح مسلم", "Praise be to Allah."),
    h("p-allahuakbar", "اللَّهُ أَكْبَرُ", 33, "صحيح مسلم", "Allah is the Greatest."),
    h("p-tamam", "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ", 1, "صحيح مسلم",
      "Completing the hundred: none has the right to be worshipped but Allah alone."),
    q("p-kursi", 2, 255, source="النسائي في عمل اليوم والليلة", en="Ayat al-Kursi after each prayer."),
    q("p-ikhlas", 112, 1, 4, 1, "أبو داود والترمذي", "Surat al-Ikhlas."),
    q("p-falaq", 113, 1, 5, 1, "أبو داود والترمذي", "Surat al-Falaq."),
    q("p-nas", 114, 1, 6, 1, "أبو داود والترمذي", "Surat an-Nas."),
    h("p-aini", "اللَّهُمَّ أَعِنِّي عَلَى ذِكْرِكَ، وَشُكْرِكَ، وَحُسْنِ عِبَادَتِكَ", 1, "أبو داود والنسائي",
      "O Allah, help me to remember You, thank You and worship You well."),
]

sleep = [
    h("s-bismika", "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا", 1, "صحيح البخاري", "In Your name, O Allah, I die and I live."),
    q("s-kursi", 2, 255, source="صحيح البخاري", en="Ayat al-Kursi before sleeping."),
    q("s-baqarah-end", 2, 285, 286, 1, "صحيح البخاري وصحيح مسلم", "The last two verses of al-Baqarah."),
    q("s-ikhlas", 112, 1, 4, 3, "صحيح البخاري", "Surat al-Ikhlas into cupped hands, three times."),
    q("s-falaq", 113, 1, 5, 3, "صحيح البخاري", "Surat al-Falaq, three times."),
    q("s-nas", 114, 1, 6, 3, "صحيح البخاري", "Surat an-Nas, three times."),
    h("s-janbi", "بِاسْمِكَ رَبِّي وَضَعْتُ جَنْبِي، وَبِكَ أَرْفَعُهُ، فَإِنْ أَمْسَكْتَ نَفْسِي فَارْحَمْهَا، وَإِنْ أَرْسَلْتَهَا فَاحْفَظْهَا بِمَا تَحْفَظُ بِهِ عِبَادَكَ الصَّالِحِينَ", 1, "صحيح البخاري وصحيح مسلم",
      "In Your name, my Lord, I lie down and by You I rise. If You take my soul, have mercy on it; if You release it, protect it as You protect Your righteous servants."),
    h("s-qini", "اللَّهُمَّ قِنِي عَذَابَكَ يَوْمَ تَبْعَثُ عِبَادَكَ", 3, "أبو داود والترمذي",
      "O Allah, protect me from Your punishment on the day You resurrect Your servants."),
    h("s-subhanallah", "سُبْحَانَ اللَّهِ", 33, "صحيح البخاري وصحيح مسلم", "Glory be to Allah."),
    h("s-alhamdulillah", "الْحَمْدُ لِلَّهِ", 33, "صحيح البخاري وصحيح مسلم", "Praise be to Allah."),
    h("s-allahuakbar", "اللَّهُ أَكْبَرُ", 34, "صحيح البخاري وصحيح مسلم", "Allah is the Greatest."),
    h("s-khalaqta", "اللهم خلقت نفسي وأنت توفاها، لك مماتها ومحياها، إن أحييتها فاحفظها، وإن أمتها فاغفر لها، اللهم إني أسألك العافية", 1,
      "مسلم 4/2083، وأحمد 2/79", "O Allah, You created my soul and You take it; its death and life are Yours. If You keep it alive, protect it; if You take it, forgive it."),
    h("s-rabbas", "اللهم رب السموات السبع ورب العرش العظيم، ربنا ورب كل شيء، فالق الحب والنوى، ومنزل التوراة والإنجيل والفرقان، أعوذ بك من شر كل شيء أنت آخذ بناصيته، اللهم أنت الأول فليس قبلك شيء، وأنت الآخر فليس بعدك شيء، وأنت الظاهر فليس فوقك شيء، وأنت الباطن فليس دونك شيء، اقض عنا الدين وأغننا من الفقر", 1,
      "مسلم 4/2084", "Lord of the seven heavens and the mighty Throne, You are the First and the Last; settle our debts and free us from poverty."),
    h("s-atamana", "الحمد لله الذي أطعمنا وسقانا، وكفانا وآوانا، فكم ممن لا كافي له ولا مؤوي", 1, "مسلم 4/2085",
      "Praise be to Allah who fed us, gave us drink, sufficed us and sheltered us; how many have none to suffice or shelter them."),
    h("s-alim", "اللهم عالم الغيب والشهادة، فاطر السموات والأرض، رب كل شيء ومليكه، أشهد أن لا إله إلا أنت، أعوذ بك من شر نفسي ومن شر الشيطان وشركه، وأن أقترف على نفسي سوءاً أو أجره إلى مسلم", 1,
      "أبو داود 4/317", "Knower of the unseen and the seen, I seek refuge in You from the evil of my soul and of Satan."),
    q("s-sajdah", 32, 1, 30, 1, "الترمذي والنسائي (صحيح الجامع 4/255)", "Surat as-Sajdah before sleeping."),
    q("s-mulk", 67, 1, 30, 1, "الترمذي والنسائي (صحيح الجامع 4/255)", "Surat al-Mulk before sleeping."),
    h("s-aslamtu", "اللهم أسلمت نفسي إليك، وفوضت أمري إليك، ووجهت وجهي إليك، وألجأت ظهري إليك، رغبة ورهبة إليك، لا ملجأ ولا منجا منك إلا إليك، آمنت بكتابك الذي أنزلت، وبنبيك الذي أرسلت", 1,
      "البخاري 11/113، ومسلم 4/2081", "The last words before sleep: I submit myself to You and entrust my affairs to You; I believe in Your Book and Your Prophet."),
]

waking = [
    h("w-ahyana", "الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ", 1, "صحيح البخاري",
      "Praise be to Allah who gave us life after causing us to die, and to Him is the resurrection."),
    h("w-afani", "الحمد لله الذي عافاني في جسدي، ورد علي روحي، وأذن لي بذكره", 1, "الترمذي 5/473",
      "Praise be to Allah who gave me well-being in my body, returned my soul to me and allowed me to remember Him."),
    h("w-taar", "لا إله إلا الله وحده لا شريك له، له الملك وله الحمد، وهو على كل شيء قدير، سبحان الله، والحمد لله، ولا إله إلا الله، والله أكبر، ولا حول ولا قوة إلا بالله العلي العظيم، رب اغفر لي", 1,
      "البخاري مع الفتح 3/144، واللفظ لابن ماجه (صحيح ابن ماجه 2/335)", "For one who wakes in the night: then he asks forgiveness, and his supplication is answered."),
]

adhkar = {
    "version": 1,
    "reviewStatus": "pending",
    "categories": [
        {"id": "morning", "titleKey": "adhkar.morning", "symbol": "sunrise", "items": morning},
        {"id": "evening", "titleKey": "adhkar.evening", "symbol": "sunset", "items": evening},
        {"id": "afterPrayer", "titleKey": "adhkar.afterPrayer", "symbol": "hands.sparkles", "items": after_prayer},
        {"id": "sleep", "titleKey": "adhkar.sleep", "symbol": "bed.double", "items": sleep},
        {"id": "waking", "titleKey": "adhkar.waking", "symbol": "alarm", "items": waking},
    ],
}

duas = {
    "version": 1,
    "reviewStatus": "pending",
    "categories": [
        {"id": "quranic", "titleKey": "duas.quranic", "symbol": "book", "items": [
            q("d-q-1", 2, 201, en="Our Lord, give us good in this world and in the Hereafter, and protect us from the punishment of the Fire."),
            q("d-q-2", 2, 286, en="The closing supplication of al-Baqarah."),
            q("d-q-3", 3, 8, en="Our Lord, do not let our hearts deviate after You have guided us."),
            q("d-q-4", 7, 23, en="The supplication of Adam and Hawwa for forgiveness."),
            q("d-q-5", 14, 40, 41, en="The supplication of Ibrahim for prayer and forgiveness."),
            q("d-q-6", 18, 10, en="The supplication of the youths of the cave for mercy and guidance."),
            q("d-q-7", 20, 25, 28, en="The supplication of Musa for ease and eloquence."),
            q("d-q-8", 20, 114, en="My Lord, increase me in knowledge."),
            q("d-q-9", 21, 87, en="The supplication of Yunus in distress."),
            q("d-q-10", 25, 74, en="Our Lord, grant us comfort in our spouses and children."),
            q("d-q-11", 28, 24, en="The supplication of Musa: My Lord, I am in need of whatever good You send me."),
            q("d-q-12", 59, 10, en="Forgiveness for ourselves and the believers before us."),
        ]},
        {"id": "distress", "titleKey": "duas.distress", "symbol": "cloud.rain", "items": [
            h("d-karb", "لَا إِلَهَ إِلَّا اللَّهُ الْعَظِيمُ الْحَلِيمُ، لَا إِلَهَ إِلَّا اللَّهُ رَبُّ الْعَرْشِ الْعَظِيمِ، لَا إِلَهَ إِلَّا اللَّهُ رَبُّ السَّمَاوَاتِ وَرَبُّ الْأَرْضِ وَرَبُّ الْعَرْشِ الْكَرِيمِ", 1, "صحيح البخاري وصحيح مسلم",
              "None has the right to be worshipped but Allah, the Mighty, the Forbearing; Lord of the mighty Throne; Lord of the heavens, the earth and the noble Throne."),
            h("d-hamm", "اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْهَمِّ وَالْحَزَنِ، وَالْعَجْزِ وَالْكَسَلِ، وَالْبُخْلِ وَالْجُبْنِ، وَضَلَعِ الدَّيْنِ، وَغَلَبَةِ الرِّجَالِ", 1, "صحيح البخاري",
              "O Allah, I seek refuge in You from worry and grief, helplessness and laziness, miserliness and cowardice, the burden of debt and being overpowered by men."),
        ]},
        {"id": "guidance", "titleKey": "duas.guidance", "symbol": "signpost.right", "items": [
            h("d-istikhara", "اللَّهُمَّ إِنِّي أَسْتَخِيرُكَ بِعِلْمِكَ، وَأَسْتَقْدِرُكَ بِقُدْرَتِكَ، وَأَسْأَلُكَ مِنْ فَضْلِكَ الْعَظِيمِ، فَإِنَّكَ تَقْدِرُ وَلَا أَقْدِرُ، وَتَعْلَمُ وَلَا أَعْلَمُ، وَأَنْتَ عَلَّامُ الْغُيُوبِ، اللَّهُمَّ إِنْ كُنْتَ تَعْلَمُ أَنَّ هَذَا الْأَمْرَ خَيْرٌ لِي فِي دِينِي وَمَعَاشِي وَعَاقِبَةِ أَمْرِي فَاقْدُرْهُ لِي وَيَسِّرْهُ لِي ثُمَّ بَارِكْ لِي فِيهِ، وَإِنْ كُنْتَ تَعْلَمُ أَنَّ هَذَا الْأَمْرَ شَرٌّ لِي فِي دِينِي وَمَعَاشِي وَعَاقِبَةِ أَمْرِي فَاصْرِفْهُ عَنِّي وَاصْرِفْنِي عَنْهُ، وَاقْدُرْ لِيَ الْخَيْرَ حَيْثُ كَانَ ثُمَّ أَرْضِنِي بِهِ", 1, "صحيح البخاري",
              "The prayer for seeking guidance (istikhara), said after two voluntary rak'ahs, naming the matter in place of 'this matter'."),
        ]},
        {"id": "mosque", "titleKey": "duas.mosque", "symbol": "building.columns", "items": [
            h("d-enter", "اللَّهُمَّ افْتَحْ لِي أَبْوَابَ رَحْمَتِكَ", 1, "صحيح مسلم", "On entering the mosque: O Allah, open for me the gates of Your mercy."),
            h("d-leave", "اللَّهُمَّ إِنِّي أَسْأَلُكَ مِنْ فَضْلِكَ", 1, "صحيح مسلم", "On leaving the mosque: O Allah, I ask You of Your bounty."),
        ]},
        {"id": "travel", "titleKey": "duas.travel", "symbol": "car", "items": [
            q("d-travel", 43, 13, 14, en="Glory be to Him who has subjected this to us, and we could not have done it ourselves; to our Lord we will return."),
        ]},
        {"id": "fasting", "titleKey": "duas.fasting", "symbol": "moon", "items": [
            h("d-iftar", "ذَهَبَ الظَّمَأُ، وَابْتَلَّتِ الْعُرُوقُ، وَثَبَتَ الْأَجْرُ إِنْ شَاءَ اللَّهُ", 1, "أبو داود",
              "On breaking the fast: the thirst is gone, the veins are moistened and the reward is assured, if Allah wills."),
            h("d-qadr", "اللَّهُمَّ إِنَّكَ عَفُوٌّ تُحِبُّ الْعَفْوَ فَاعْفُ عَنِّي", 1, "الترمذي وابن ماجه",
              "For Laylat al-Qadr: O Allah, You are Pardoning and love to pardon, so pardon me."),
        ]},
        {"id": "nature", "titleKey": "duas.nature", "symbol": "cloud.sun.rain", "items": [
            h("d-rain", "اللَّهُمَّ صَيِّبًا نَافِعًا", 1, "صحيح البخاري", "When it rains: O Allah, let it be a beneficial rain."),
        ]},
    ],
}


# Short references: the collections only, in a fixed order (the book's page numbers, grading
# notes, commentary and the secondary "Sahih ..." checks are left out).
_ORDER = ["البخاري", "مسلم", "أبو داود", "الترمذي", "النسائي", "ابن ماجه", "أحمد", "مالك", "الدارمي",
          "ابن حبان", "الحاكم", "ابن السني", "البيهقي", "الدارقطني", "الطبراني", "البغوي", "عبد الرزاق",
          "ابن أبي شيبة", "ابن أبي عاصم"]
_ALIASES = {"أبي داود": "أبو داود", "ابن ماجة": "ابن ماجه", "الموطأ": "مالك", "الدار قطني": "الدارقطني",
            "ابن أبي شيبه": "ابن أبي شيبة"}
_SUNAN = {"أبو داود", "الترمذي", "النسائي", "ابن ماجه"}


def short_ref(src: str) -> str:
    import re as _re
    s = src
    # Secondary references (al-Albani's checks and indexes) are not the narrators.
    s = _re.sub(r"صحيح\s*(سنن\s*)?(الترمذي|ابن ماجه|ابن ماجة|أبي داود|أبو داود|النسائي|الجامع|الترغيب والترهيب|الأدب المفرد|الأذكار)", " ", s)
    s = _re.sub(r"(إرواء الغليل|الإرواء|تحفة الأخيار|زاد المعاد|مجمع الزوائد|جامع الأصول|فتح الباري|الفتح|شرح الأذكار|تخريج الأذكار|تخريجه|الأحاديث الصحيحة)", " ", s)
    if "الأدب المفرد" in s:
        return "البخاري في الأدب المفرد"
    if "الأذكار للنووي" in src or "تخريج الأذكار" in src and not _re.search("|".join(_ORDER), s):
        return "الأذكار للنووي"
    if "المغني لابن قدامة" in src:
        return "المغني لابن قدامة"
    for a, b in _ALIASES.items():
        s = s.replace(a, b)
    found = [name for name in _ORDER if (_re.search(r"(^|[\s،,و(.:])" + name, s) if name == "مسلم" else name in s)]
    if "مسلم" in found and "البخاري" not in found and "صحيح مسلم" in src:
        pass
    if _re.search("أصحاب السنن|أهل السنن", s):
        found = [f for f in found if f not in _SUNAN]
        found.insert(min(len(found), 2 if found[:2] == ["البخاري", "مسلم"] else 0), "أصحاب السنن")
    if not found:
        return src if len(src) <= 60 else src[:60].rsplit(" ", 1)[0] + "…"
    shown = found[:3]
    text = "رواه " + (shown[0] if len(shown) == 1 else "، ".join(shown[:-1]) + " و" + shown[-1])
    if len(found) > 3:
        text += " وغيرهم"
    if "موقوف" in src:
        text += " (موقوف)"
    return text


# Duas from Hisn al-Muslim (Sa'id ibn Ali ibn Wahf al-Qahtani), chosen and checked by hand from the
# book's text with the references it gives (content/data/hisn_selected.json). Entries quoting the
# Quran in their text are left out: the app shows Quranic text only from the verified mushaf.
HISN = json.loads((pathlib.Path(__file__).parent / "hisn_selected.json").read_text(encoding="utf-8"))
_by_id = {c["id"]: c for c in duas["categories"]}
for cid, cat in HISN.items():
    items = [{k: v for k, v in h(it["id"], it["text"], it["repeat"], short_ref(it["source"])).items() if k != "meaning_en"}
             for it in cat["items"]]
    if cid in _by_id:
        _by_id[cid]["items"].extend(items)
    else:
        duas["categories"].append({"id": cid, "titleKey": f"duas.{cid}", "symbol": cat["symbol"], "items": items})
# Any reference still carrying page numbers is shortened the same way.
for _col in (adhkar, duas):
    for _cat in _col["categories"]:
        for _it in _cat["items"]:
            if any(ch.isdigit() for ch in _it.get("source", "")):
                _it["source"] = short_ref(_it["source"])
duas["version"] = 2
adhkar["version"] = 2

daily_ayat = {
    "version": 1,
    "refs": ["2:152", "2:153", "2:186", "2:216", "2:286", "3:8", "3:26", "3:139", "3:159", "3:173", "3:190",
             "6:162", "7:56", "9:51", "11:88", "12:87", "13:11", "13:28", "14:7", "16:97", "16:128", "17:80",
             "18:10", "20:25", "20:114", "21:87", "24:35", "25:63", "28:24", "29:69", "33:41", "35:15", "39:10",
             "39:53", "40:60", "41:30", "42:30", "49:13", "50:16", "51:56", "55:13", "57:4", "59:22", "64:11",
             "65:2", "65:3", "67:2", "73:20", "76:9", "87:14", "93:5", "94:5", "94:6", "96:1", "99:7", "103:1",
             "112:1", "2:201", "4:28", "2:45"],
}

# The reciter catalogue (reciters.json) is no longer generated here. It is the same file the
# Basir server publishes at /mihrab/v1/reciters (basir/data/mihrab/reciters.json there), and every
# host in it is checked by content/check_reciters.py in CI. Edit it there and copy it here.

# adhkar.json and duas.json are built by content/data/build_adhkar.py from adhkar_source.py, the reviewed
# source checked word for word against Hisn al-Muslim. The lists above are kept only as history.
for name, obj in [("daily_ayat.json", daily_ayat)]:
    (OUT / name).write_text(json.dumps(obj, ensure_ascii=False, indent=1), encoding="utf-8")
    print("wrote", OUT / name)
