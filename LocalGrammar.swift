// Apache-2.0. Local command grammar for Dive Offline.
import Foundation

enum LocalAction: Equatable {
    case seek(String),left,right,erase,enter,find(String),launchTap(String,String),home, switcher, search, down, up, back, stop, open(String), tap(String), type(String)
}
enum LocalGrammar {
    static func key(_ s:String) -> String {
        let chars = s.lowercased().unicodeScalars.filter { !((0x64b...0x65f).contains($0.value) || $0.value == 0x640) }
        return String(String.UnicodeScalarView(chars)).map { c -> String in
            if c.isNumber, let n=c.wholeNumberValue {return String(n)}
            return ["أ":"ا","إ":"ا","آ":"ا","ى":"ي","ة":"ه"][String(c)] ?? String(c)
        }.joined().split(whereSeparator:{$0.isWhitespace}).joined(separator:" ")
    }
    static func parse(_ input:String, spoken:Bool) -> LocalAction? {
        var parts=input.split(whereSeparator:{$0.isWhitespace}).map(String.init)
        if spoken {
            guard let first=parts.first, ["ديف","دايف","dive"].contains(key(first).trimmingCharacters(in:.punctuationCharacters)) else {return nil}
            parts.removeFirst()
        }
        guard !parts.isEmpty else {return nil}
        while let first=parts.first, ["ممكن","لو","سمحت","ابي","ابيك","بدي","ياك","please","لي"].contains(key(first)) {parts.removeFirst()}
        guard !parts.isEmpty else{return nil}
        var verb=key(parts.removeFirst())
        let forms=["افتحلي":"افتح","تفتح":"افتح","تفتحلي":"افتح","شغلي":"شغل","اضغطلي":"اضغط","تضغط":"اضغط","تكبس":"اكبس","اكتبلي":"اكتب","تكتب":"اكتب","ابحثلي":"ابحث","تبحث":"ابحث","دورلي":"دور"]
        verb=forms[verb] ?? verb
        if let first=parts.first, key(first)=="لي",verb != "اكتب" {parts.removeFirst()}
        if verb=="افتح",let first=parts.first,["تطبيق","برنامج"].contains(key(first)){parts.removeFirst()}
        let raw=parts.joined(separator:" ")
        let value=raw.trimmingCharacters(in: CharacterSet(charactersIn:"،.!؟?"))
        let normalized=key(value)
        if ["اكتب","type","write"].contains(verb) {
            guard (1...128).contains(raw.utf8.count) else{return nil}
            return .type(raw)
        }
        if ["انزل","نزل","scroll"].contains(verb),parts.count>1,["حتي","لين","لحد","to"].contains(key(parts[0])) {
            var target=Array(parts.dropFirst())
            if let first=target.first,["تلاقي","تشوف","تلقي"].contains(key(first)){target.removeFirst()}
            let label=target.joined(separator:" ").trimmingCharacters(in:.punctuationCharacters)
            guard !label.isEmpty,label.count<=60 else{return nil}
            return .seek(label)
        }
        if ["ابحث","دور","search","find"].contains(verb),!value.isEmpty {
            let q=["عن","علي","for"].contains(key(parts[0])) ? parts.dropFirst().joined(separator:" ") : value
            guard (1...128).contains(q.utf8.count) else{return nil}
            return .find(q)
        }
        switch key(([verb]+parts).joined(separator:" ")).trimmingCharacters(in:.punctuationCharacters) {
        case "اسحب يمين","swipe right":return .right
        case "اسحب يسار","swipe left":return .left
        case "امسح حرف","backspace":return .erase
        case "انتر","enter":return .enter
        case "اطلع من التطبيق","سكر التطبيق","exit app":return .home
        case "الرئيسيه","الشاشه الرئيسيه","هوم","home","go home":return .home
        case "انزل","نزل","scroll down":return .down
        case "اصعد","اطلع","scroll up":return .up
        case "ارجع","رجوع","back","go back":return .back
        case "التطبيقات","switcher":return .switcher
        case "بحث","search":return .search
        case "وقف","توقف","stop":return .stop
        default:break
        }
        guard !normalized.isEmpty, value.count<=60 else{return nil}
        if ["افتح","شغل","open","launch"].contains(verb) {
            if let i=parts.firstIndex(where:{["ثم","بعدين","وبعدين","then","واضغط"].contains(key($0))}) {
                guard i>0,i+1<parts.count else{return nil}
                let first=parts[..<i].joined(separator:" ").trimmingCharacters(in:.punctuationCharacters)
                let rest=(key(parts[i])=="واضغط" ? "اضغط " : "")+parts[(i+1)...].joined(separator:" ")
                guard case .open(let app)=parse("open "+first,spoken:false),
                      case .tap(let label)=parse(rest,spoken:false),!label.isEmpty else{return nil}
                return .launchTap(app,label)
            }
            let apps=["الحاسبه":"Calculator","الاله الحاسبه":"Calculator","حاسبه":"Calculator","الاعدادات":"Settings","اعدادات":"Settings","الصور":"Photos","الكاميرا":"Camera","يوتيوب":"YouTube","واتساب":"WhatsApp","واتس اب":"WhatsApp","سفاري":"Safari","الملاحظات":"Notes","الخرائط":"Maps","الساعه":"Clock"]
            return .open(apps[normalized] ?? value)
        }
        if ["اضغط","انقر","اكبس","tap","press"].contains(verb) {
            let label=normalized.hasPrefix("علي ") ? String(normalized.dropFirst(4)) : normalized
            let nums=["صفر","واحد","اثنين","ثلاثه","اربعه","خمسه","سته","سبعه","ثمانيه","تسعه"]
            let english=["zero","one","two","three","four","five","six","seven","eight","nine"]
            if let i=nums.firstIndex(of:label) ?? english.firstIndex(of:label){return .tap(String(i))}
            return .tap(label)
        }
        return nil
    }
    static func unique(_ label:String, _ items:[String]) -> Int? {
        let groups=[["الاعدادات","settings"],["بحث","البحث","search"],["الصور","photos"],["الكاميرا","camera"],["عام","general"],["الشاشه والسطوع","display & brightness"],["تسهيلات الاستخدام","accessibility"],["الملاحظات","notes"],["الخرائط","maps"],["المكتبه","library"],["الرئيسيه","home"],["الحاسبه","calculator"],["الاشعارات","notifications"],["الخصوصيه والامن","privacy & security"]]
        let target=key(label)
        guard !target.isEmpty else{return nil}
        let accepted=groups.first{$0.contains(target)} ?? [target]
        let indices=items.indices.filter{accepted.contains(key(items[$0]))}
        return indices.count==1 ? indices[0] : nil
    }
}
