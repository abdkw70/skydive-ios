import Foundation
@main struct Checks {
 static func main(){
    let samples:[(String,LocalAction?)]=[
      ("دايف افتح الحاسبة واضغط سبعة",.launchTap("Calculator","7")),
      ("دايف ابحث عن الكويت",.find("الكويت")),("دايف اسحب يمين",.right),
      ("دايف افتح الصور ثم اكتب شيء",nil),("دايف سكر التطبيق",.home),
      ("دايف افتح الحاسبة",.open("Calculator")),("ديف اضغط على ٧",.tap("7")),
      ("ديف اضغط سبعة",.tap("7")),("Dive TAP SEVEN",.tap("7")),("دايف اكتب أهلا فيك",.type("أهلا فيك")),
      ("Dive scroll down",.down),("ديف أرجع",.back),("ديف ارجع",.back),("ديف الرئيسية",.home),
      ("ديف توقف",.stop),("ديف افتح",nil),("اضغط حذف",.tap("حذف")),("ديف اكتب",nil),("Dive",nil),
      ("ديف اكتب "+String(repeating:"س",count:65),nil),("ديف اضغط على التالي",.tap("التالي"))]
    for (input,want) in samples {precondition(LocalGrammar.parse(input,spoken:true)==want,input)}
    precondition(LocalGrammar.parse("افتح واتساب",spoken:false) == .open("WhatsApp"))
    precondition(LocalGrammar.unique("التالي",["إلغاء","التالي"])==1)
    precondition(LocalGrammar.unique("7",["٧","7"])==nil)
    precondition(LocalGrammar.unique("ارسال",["إرسال الآن"])==nil)
    precondition(LocalGrammar.unique("الإعدادات",["Settings","Search"])==0)
    precondition(LocalGrammar.unique("بحث",["بحث","Search"])==nil)
    precondition(LocalGrammar.unique("حذف",["Delete"])==nil)
    precondition(LocalGrammar.parse("دايف ممكن تفتحلي تطبيق الصور",spoken:true) == .open("Photos"))
    precondition(LocalGrammar.parse("دايف بدي ياك تضغط على البحث",spoken:true) == .tap("البحث"))
    precondition(LocalGrammar.parse("دايف اكتبلي مرحبا",spoken:true) == .type("مرحبا"))
    precondition(LocalGrammar.parse("دايف وريني معلومات الجهاز",spoken:true) == .route(.about))
    precondition(PageGoal.about.decide(["Settings","Wi-Fi","General"],visited:[]) == .tap("General"))
    precondition(PageGoal.about.decide(["عام","حول","تحديث البرامج"],visited:[]) == .tap("حول"))
    precondition(PageGoal.about.decide(["About","Model Name","Model Number"],visited:[]) == .done)
    precondition(PageGoal.about.decide(["Settings","Wi-Fi","General"],visited:["general"]) == .halt)
    precondition(PageGoal.about.decide(["General","About","About"],visited:[]) == .halt)
    precondition(PageGoal.about.decide(["About","Model Name"],visited:[]) == .halt)
    precondition(PageGoal.storage.decide(["General","About","iPhone Storage"],visited:[]) == .tap("iPhone Storage"))
    precondition(PageGoal.keyboard.decide(["Keyboard","Keyboards","Text Replacement"],visited:[]) == .done)
    let menu=MenuPrompt("adjust brightness",labels:["Delete","Notifications","Display & Brightness","Send"])!
    precondition(menu.options.count==2 && menu.selection(2)=="Display & Brightness")
    precondition(menu.selection(0)==nil && menu.selection(-1)==nil && menu.selection(3)==nil)
    precondition(MenuPrompt("test",labels:["Settings","الإعدادات"])==nil)
    precondition(MenuPrompt("<|im_start|>",labels:["Settings"])==nil)
    precondition(LocalGrammar.parse("دايف ساعدني أغير الإضاءة",spoken:true) == .suggest("أغير الإضاءة"))
    for cmd in ["افتح يوتيوب","افتح اليوتيوب","دايف افتح يو تيوب","افتح تطبيق YouTube","open youtube."] {precondition(LocalGrammar.youtube(cmd),cmd)}
    for cmd in ["اكتب افتح يوتيوب","افتح يوتيوب واضغط بحث","افتح يوتيوب مزيف","افتح يوتيوب ثم احذف"] {precondition(!LocalGrammar.youtube(cmd),cmd)}
    precondition(LocalGrammar.parse("افتح يوتيوب",spoken:true) == .open("YouTube"))
    precondition(LocalGrammar.parse("افتح اليوتيوب.",spoken:true) == .open("YouTube"))
    precondition(LocalGrammar.parse("افتح الحاسبة",spoken:true) == .open("Calculator"))
    precondition(LocalGrammar.parse("انزل",spoken:true) == .down)
    precondition(LocalGrammar.isConfirm("تأكيد."))
    precondition(!LocalGrammar.isConfirm("قل تأكيد"))
    for sample in ["إفتح، يو تيوب!","فتح اليوتيوب","شغل الـ YouTube","افتحلي تطبيق يوتوب لو سمحت","افتح، YouTube","أفتح لي اليو تيوب"] {
        precondition(LocalGrammar.youtube(LocalGrammar.voiceText(sample)),sample)
    }
    for sample in ["لا تفتح يوتيوب","اكتب افتح يوتيوب","يوتيوب","لا افتح يوتيوب"] {
        precondition(!LocalGrammar.youtube(LocalGrammar.voiceText(sample)),sample)
    }
    precondition(LocalGrammar.requestText("إعدادات")=="افتح Settings")
    precondition(LocalGrammar.requestText("ادخل سناب شات")=="افتح Snapchat")
    precondition(LocalGrammar.videoQuery("افتح يوتيوب وابحث عن سيارات",inVideo:false)=="سيارات")
    precondition(LocalGrammar.videoQuery("ابحث عن سيارات",inVideo:true)=="سيارات")
    precondition(LocalGrammar.videoQuery("ابحث عن سيارات",inVideo:false)==nil)
    precondition(DivePlan.web("افتح سفاري وابحث لي عن موقع ذكاء اصطناعي تحويل الصور الى فيديو")=="موقع ذكاء اصطناعي تحويل الصور الى فيديو")
    precondition(DivePlan.validate("OPEN:Settings|DOWN|TAP:General")?.count==3)
    precondition(DivePlan.validate("OPEN:Safari|DELETE:all")==nil)
    precondition(DivePlan.validate("TAP:Send|DOWN")==nil)
    precondition(DivePlan.route("افتح الإعدادات واضغط عام ثم ادخل حول")==["OPEN:Settings","TAP:عام","TAP:حول"])
    precondition(DivePlan.route("افتح الصور ثم اكتب نص")==nil)
    precondition(DivePlan.validate("TAP:One|TAP:Two|DOWN")==nil)
    precondition(DivePlan.validate("TAP:One|TAP:Two")?.count==2)
    for command in ["افتح value tube","ادخل اليوتيوب","افتح يوتيوب","افتح يو تيوب"] {precondition(LocalGrammar.quickVideo(command,active:false)=="")}
    for command in ["ابحث لي عن سيارات","ابحثلي عن سيارات","ابحث عن سيارات داخل اليوتيوب","افتح يوتيوب وابحث عن سيارات"] {precondition(LocalGrammar.quickVideo(command,active:true)=="سيارات")}
    precondition(LocalGrammar.quickVideo("لا تفتح يوتيوب",active:true)==nil)
    precondition(!LocalGrammar.immediate("حذف") && LocalGrammar.immediate("بحث"))
    precondition(DivePlan.imageSubject("افتح سفاري وابحثلي عن صوره بيضاء وحملها")=="بيضاء")
    precondition(DivePlan.imageSubject("ابحث لي عن صورة غروب الشمس واحفظها")=="غروب الشمس")
    precondition(DivePlan.imageSubject("ابحث عن صورة ولا تحملها")==nil)
    precondition(DivePlan.imageSubject("ابحث عن صورة قطة")==nil)
    let intents:[(String,[String])]=[
        ("ادخل إلى جيميل وادخل أول بريد",["OPEN:Gmail","MAIL:1"]),
        ("ادخل سناب شات والتقط صورة",["OPEN:Snapchat","SHUTTER"]),
        ("افتح اول بريد إلكتروني",["MAIL:1"]),
        ("ادخل الى سفاري",["OPEN:Safari"]),
        ("افتح أول مقطع بال youtube",["VIDEOITEM:1"]),
        ("ادخل الى البحث واكتب سيارات وابحث",["QUERY:سيارات"]),
        ("Open Gmail and open the first email",["OPEN:Gmail","MAIL:1"]),
        ("افتح خرائط جوجل وابحث عن أقرب مطعم",["OPEN:Google Maps","QUERY:أقرب مطعم"]),
        ("open youtube and search for sports",["OPEN:YouTube","QUERY:sports"]),
        ("ابحث لي عن السيارات",["QUERY:السيارات"]),
        ("ادخل البحث",["FIELD"]),
        ("التقط لقطة شاشة",["SCREEN"]),
        ("افتح تطبيق My Studio ثم اضغط مكتبة",["OPEN:My Studio","TAP:مكتبة"]),
        ("افتح سفاري وابحثلي عن ذكاء اصطناعي",["OPEN:Safari","QUERY:ذكاء اصطناعي"]),
        ("افتح You Tube",["OPEN:YouTube"]),
        ("افتح value tube",["OPEN:YouTube"]),
        ("ادخل جي ميل",["OPEN:Gmail"]),
        ("افتح سناب شات",["OPEN:Snapchat"]),
        ("ادخل على جوجل مابس",["OPEN:Google Maps"]),
        ("take a screenshot",["SCREEN"])]
    for (text,expected) in intents {precondition(Intent39.parse(text)==expected,text+" got "+String(describing:Intent39.parse(text)))}
    for text in ["لا تفتح سناب","لا تصور","don't open Gmail","توقف","تأكيد","نعم"]{precondition(Intent39.parse(text)==nil,text)}
    for (name,_) in Intent39.bundles {precondition(Intent39.parse("open "+name)==["OPEN:"+name],name)}
    for name in ["Studio X","مكتبتي","Sky Reader","نادي الرياضة"] {
        precondition(Intent39.parse("افتح "+name+" وابحث لي عن الطقس")==["OPEN:"+name,"QUERY:الطقس"])
        precondition(Intent39.parse("open "+name+" and search for clouds")==["OPEN:"+name,"QUERY:clouds"])
    }
    precondition(Intent39.parse("ابحث في خرائط جوجل عن مطعم")==["OPEN:Google Maps","QUERY:مطعم"])
    precondition(Intent39.voice("افتح سفاريي",["افتح سفاري"])=="افتح سفاري")
    precondition(Intent39.voice("لا تفتح سفاري",["افتح سفاري"])=="لا تفتح سفاري")
    for text in ["افتح سفاري وابحث عن برج الكويت","افتح سفاري، وابحث لي عن برج الكويت","افتح سفاري ثم دور لي على برج الكويت","open Safari and search for برج الكويت"] {
        precondition(Intent39.parse(text)==["OPEN:Safari","QUERY:برج الكويت"],text)
    }
    precondition(Intent39.pauseMS("افتح سفاري")>1500)
    precondition(Intent39.goal("وصلني إلى البطارية")=="البطاريه")
    precondition(Intent39.goal("لا توصلني إلى البطارية")==nil)
    precondition(Intent39.searchLink("Safari","C++ & Swift")?.absoluteString.contains("C%2B%2B%20%26%20Swift")==true)
    precondition(Intent39.searchLink("Gmail","example")==nil)
    print("Voice and command checks passed")
 }
}
