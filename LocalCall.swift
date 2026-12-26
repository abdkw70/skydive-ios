// Dive Offline — independent Apache-2.0 addition to Mobile Dive.
// Only foreground-authorized, on-device speech and local Vision OCR.
import Foundation
import AVFoundation
import Speech
import Vision
import CoreGraphics

enum LocalVision {
    static func locate(_ label:String, image:CGImage) -> CGPoint? {scan(label,image:image).0}
    static func scan(_ label:String,image:CGImage)->(CGPoint?,Bool) {
        let matches=read(image)
        let hits=matches.filter{LocalGrammar.unique(label,[$0.0]) != nil}
        if hits.count==1,hits[0].2 >= 0.65 {return (hits[0].1,false)}
        return (nil,hits.isEmpty && matches.contains{$0.2>=0.65})
    }
    static func labels(_ image:CGImage)->[String]{read(image).filter{$0.2>=0.75}.map{$0.0}}
    static func read(_ image:CGImage)->[(String,CGPoint,Float)] {
        let req=VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection=false
        if let languages=try? req.supportedRecognitionLanguages() {
            let chosen=languages.filter { $0.hasPrefix("ar") || $0=="en-US" }
            if !chosen.isEmpty { req.recognitionLanguages=chosen }
        }
        do { try VNImageRequestHandler(cgImage:image,orientation:.up,options:[:]).perform([req]) }
        catch {return []}
        let matches=(req.results ?? []).compactMap { result -> (String,CGPoint,Float)? in
            guard let best=result.topCandidates(1).first else{return nil}
            return (best.string,CGPoint(x:result.boundingBox.midX,y:1-result.boundingBox.midY),best.confidence)
        }
        return matches
    }
}

@MainActor final class LocalCall: PhoneCall {
    private let mic=LiveVoice(rate:16000)
    var voice:any VoiceInput {mic}
    var valid:(()->Bool)?
    var clear:(()->Bool)?
    var perform:((Gesture) async throws -> Bool)?
    var onConnected:(() async throws -> Void)?
    var onAnswer:((String)->Void)?
    var onAsk:((OwnerAsk) async -> Bool)?
    var onAsked:((OwnerAsk)->Void)?
    var onStep:((SessionStep)->Void)?
    var onFrame:(()->Void)?
    var onError:((FlightFault?)->Void)?
    var onHangup:(()->Void)?
    var onTrouble:((String)->Void)?
    let mayRejoin=false
    private(set) var counters=[String:Int]()
    private(set) var errors=0
    private(set) var busyAt=0.0
    private var active=false, armed=false, moving=false
    private var revision:UInt64=0, generation=0, failures=0
    private weak var screen:PhoneCapture?
    private var lastPartial=""
    private var speech:SFSpeechRecognizer?
    private var recognition:SFSpeechRecognitionTask?
    private var request:SFSpeechAudioBufferRecognitionRequest?
    private var silence:Task<Void,Never>?
    private var retry:Task<Void,Never>?
    var foreground:((String)->Bool)?
    private var trail=[String]()
    func cancelTrail(){trail=[];confirmation=nil;proposalFrame=nil}
    func followLabels(_ targets:[String]){
        guard !moving,alive,clear?()==true,let first=targets.first else{onAnswer?("انتظر استقرار الشاشة وأعد الطلب.");return}
        submit(.seek(first))
        trail=Array(targets.dropFirst())
    }
    var assistant:((String)->Bool)?
    var feedback:((String)->Void)?
    var reason:String?
    private var action:Task<Void,Never>?
    private var proposalFrame:[UInt8]?
    private var route:(PageGoal,Set<String>,[UInt8])?
    private var confirmation:(String,UInt64,Double)?
    var alive:Bool { active && valid?()==true }
    private var clock:Double {ProcessInfo.processInfo.systemUptime}
    func connect(account:GlideAccount,capture:PhoneCapture,earlier:String?) async throws {
        screen=capture
        active=true
        defer {close()}
        try await onConnected?()
        var last = -1.0
        while active {
            try Task.checkCancellation()
            if capture.lastFrameAt != last { last=capture.lastFrameAt;onFrame?() }
            try await Task.sleep(for:.milliseconds(100))
        }
    }
    func close(){
        route=nil;pendingSearch=nil;active=false;armed=false;generation+=1
        silence?.cancel();retry?.cancel();action?.cancel();mic.stop()
        request?.endAudio();recognition?.cancel()
        speech=nil;request=nil;recognition=nil;screen=nil;confirmation=nil
    }
    func fence(){revision &+= 1;confirmation=nil;pendingSearch=nil;route=nil;trail=[]}
    func changeView(_ revision:UInt64,after time:Double){self.revision=revision;confirmation=nil;pendingSearch=nil;route=nil;trail=[]}
    func answer(_ id:UUID,_ yes:Bool){}
    func arm(){
        guard !armed, active else{return}
        armed=true
        mic.send={ [weak self] data in Task { @MainActor in self?.feed(data) } }
        mic.enabled=true
        listen()
    }
    private func feed(_ bytes:Data){
        guard let request, active, !bytes.isEmpty, bytes.count%2==0,
              let fmt=AVAudioFormat(commonFormat:.pcmFormatInt16,sampleRate:16000,channels:1,interleaved:false),
              let b=AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:AVAudioFrameCount(bytes.count/2)),
              let channel=b.int16ChannelData?[0] else{return}
        b.frameLength=b.frameCapacity
        bytes.copyBytes(to:UnsafeMutableRawBufferPointer(start:channel,count:bytes.count))
        request.append(b)
    }
    private func listen(){
        guard active,armed else{return}
        lastPartial=""
        let locale=UserDefaults.standard.string(forKey:"offline.locale") ?? "ar-SA"
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            feedback?("فعّل إذن التعرف على الكلام من إعدادات الخصوصية للآيفون.");return
        }
        let choices=locale.hasPrefix("ar") ? [locale,"ar-KW","ar-SA","ar-AE","ar-EG"] : [locale]
        guard let engine=choices.compactMap({SFSpeechRecognizer(locale:Locale(identifier:$0))}).first(where:{$0.supportsOnDeviceRecognition && $0.isAvailable}) else {
            feedback?("التعرف المحلي غير متاح لهذه اللغة. استخدم مايك لوحة المفاتيح ثم اضغط الإرسال أو اختر الإنجليزية.");return
        }
        if failures==0 && generation==0 {feedback?("الاستماع المحلي جاهز. تقدر تتكلم بدون كلمة دايف.")}
        let input=SFSpeechAudioBufferRecognitionRequest()
        input.requiresOnDeviceRecognition=true
        input.shouldReportPartialResults=true
        input.taskHint = .dictation
        input.contextualStrings=["افتح سفاري وابحث عن","دور لي على","وصلني إلى","open Safari and search for","Gmail","جي ميل","جيميل","أول بريد إلكتروني","افتح سفاري","Safari","سناب شات","Snapchat","Google Maps","خرائط جوجل","ابحث عن","التقط صورة","أول مقطع","search for","open","افتح يوتيوب","افتح اليوتيوب","ادخل اليوتيوب","ابحث لي عن","افتح YouTube","يو تيوب","انقر على","افتح الحاسبة","افتح الإعدادات","اضغط سبعة","الحاسبة","اضغط","افتح","يوتيوب","YouTube","الإعدادات","الصور","تأكيد"]
        speech=engine;request=input;generation+=1
        let tag=generation
        recognition=engine.recognitionTask(with:input){ [weak self] result,error in
            let words=result?.bestTranscription.formattedString ?? ""
            let variants=result?.transcriptions.prefix(4).map{$0.formattedString} ?? []
            let finished=result?.isFinal==true
            if !finished && error == nil {
                Task { @MainActor in
                    guard let self, self.active,self.generation==tag else{return}
                    guard !words.isEmpty,words != self.lastPartial else{return}
                    self.lastPartial=words
                    self.silence?.cancel()
                    self.silence=Task { [weak self] in
                        do {try await Task.sleep(for:.milliseconds(Intent39.pauseMS(words)))} catch {return}
                        guard let self,self.generation==tag else{return}
                        self.request?.endAudio();self.request=nil
                    }
                }
                return
            }
            Task { @MainActor in
                guard let self,self.active,self.generation==tag else{return}
                self.generation+=1;self.request?.endAudio();self.request=nil;self.recognition=nil
                if finished && !words.isEmpty {
                    self.failures=0
                    let rescue=["افتح","فتح","شغل","open"].contains(String(LocalGrammar.key(words).split(separator:" ").first ?? "")) && words.split(separator:" ").count<=3 && LocalGrammar.quickVideo(words,active:false)==nil && variants.contains{LocalGrammar.quickVideo($0,active:false)==""} && LocalGrammar.parse(words,spoken:true)==nil
                    self.spoken(rescue ? "افتح يوتيوب" : Intent39.voice(words,variants))
                } else if !self.lastPartial.isEmpty && self.request==nil && LocalGrammar.youtube(LocalGrammar.voiceText(self.lastPartial)) {
                    self.failures=0
                    self.spoken(self.lastPartial)
                } else {self.failures+=1}
                if self.failures==3 {self.feedback?("ما وصل كلام واضح. تأكد من المايك أو استخدم إملاء لوحة المفاتيح.")}
                if self.failures>12 {self.failures=2}
                self.retry=Task { [weak self] in
                    do {try await Task.sleep(for:.milliseconds(finished ? 90:((self?.failures ?? 0)>3 ? 1500:450)))}catch{return}
                    self?.listen()
                }
            }
        }
    }
    func spoken(_ raw:String) {
        if assistant?(raw)==true {return}
        let words=LocalGrammar.requestText(raw)
        guard active,!words.isEmpty else{return}
        if LocalGrammar.isConfirm(words) {confirm();return}
        guard let intent=LocalGrammar.parse(words,spoken:true) else {
            feedback?("سمعت «\(raw.prefix(65))». ما فهمت الأمر. جرّب افتح يوتيوب.");return
        }
        if intent == .stop {submit(intent);return}
        if foreground?(words)==true {return}
        if case .tap(let label)=intent,LocalGrammar.immediate(label),alive,clear?()==true,let frame=screen?.latestFrame {
            proposalFrame=ScreenPatch.outline(frame)
            submit(intent,confirmed:true);return
        }
        guard alive else {feedback?("ارجع للشاشة الرئيسية وخلي المايك ومشاركة الشاشة شغالين.");return}
        submit(intent)
    }
    func say(_ text:String)->Bool {
        let cmd=LocalGrammar.parse(text,spoken:false)
        let yes=LocalGrammar.isConfirm(text)
        guard active,cmd != nil || yes else{return false}
        Task { [weak self] in
            guard let self else{return}
            var stable:UInt64?
            for _ in 0..<80 {
                guard active else{return}
                if !alive || clear?() != true {stable=nil}
                if alive && clear?()==true {
                    if stable != revision {
                        stable=revision
                        try? await Task.sleep(for:.milliseconds(320))
                        continue
                    }
                    if yes {confirm()} else if let cmd {submit(cmd)}
                    return
                }
                try? await Task.sleep(for:.milliseconds(100))
            }
            if active {onAnswer?("ما صار الاتصال جاهز. اطلع للشاشة الرئيسية وخلي مشاركة الشاشة والمايك شغالين.")}
        }
        return true
    }
    private func inspect(_ goal:PageGoal,seen:Set<String>) async {
        let stamp=revision
        do {try await Task.sleep(for:.milliseconds(1300))}catch{return}
        guard alive,clear?()==true,revision==stamp,let image=screen?.latestFrame else{return}
        let labels=await Task.detached(priority:.userInitiated){LocalVision.labels(image)}.value
        guard alive,!Task.isCancelled,revision==stamp,clear?()==true,let fresh=screen?.latestFrame else{return}
        let outline=ScreenPatch.outline(image)
        guard !outline.isEmpty,!ScreenPatch.differs(outline,ScreenPatch.outline(fresh)) else{return}
        switch goal.decide(labels,visited:seen) {
        case .done:onAnswer?("ظهرت علامات الصفحة المطلوبة.")
        case .halt:onAnswer?("ما قدرت أتأكد من الصفحة. توقفت بدون نقرة إضافية.")
        case .tap(let name):
            route=(goal,seen,outline)
            confirmation=(name,stamp,clock)
            onAnswer?("الخطوة التالية «"+name+"». قل تأكيد للنقر.")
        }
    }
    private var pendingSearch:(String,UInt64,Double)?
    private func confirm(){
        if let (q,stamp,time)=pendingSearch {
            pendingSearch=nil
            if revision==stamp,clock-time<12 {submit(.type(q))}
            return
        }
        guard let (label,view,time)=confirmation,view==revision,clock-time<12 else{cancelTrail();onAnswer?("ما في نقرة جاهزة أو انتهت مهلة التأكيد.");return}
        confirmation=nil;submit(.tap(label),confirmed:true)
    }
    private func submit(_ cmd:LocalAction,confirmed:Bool=false){
        if !confirmed {trail=[]}
        if cmd == .stop {onHangup?();return}
        guard alive,!moving else{return}
        let expected=confirmed ? proposalFrame : nil
        proposalFrame=nil
        let continuation=confirmed ? route : nil
        route=nil
        reason=nil;busyAt=clock;confirmation=nil;pendingSearch=nil
        if case .tap(let label)=cmd,!confirmed {
            confirmation=(label,revision,clock)
            onAnswer?("للنقر على «\(label)» قل تأكيد خلال ١٢ ثانية أو اكتب تأكيد.")
            return
        }
        let view=revision
        moving=true
        action=Task { [weak self] in
            guard let self else{return}
            var transferred=false
            defer {if !transferred {self.moving=false}}
            let gesture:Gesture
            switch cmd {
            case .suggest(let goal):
                guard let image=screen?.latestFrame else{return}
                let labels=await Task.detached{LocalVision.labels(image)}.value
                guard alive,revision==view,!Task.isCancelled,let menu=MenuPrompt(goal,labels:labels) else{
                    onAnswer?("ما لقيت خيارات تنقّل واضحة.");return
                }
                let choice=await ModelChoice.shared.choose(menu.prompt,count:menu.options.count)
                guard alive,revision==view,!Task.isCancelled,clear?()==true,let latest=screen?.latestFrame else{return}
                let original=ScreenPatch.outline(image)
                guard !original.isEmpty,!ScreenPatch.differs(original,ScreenPatch.outline(latest)) else{
                    onAnswer?("تغيرت الشاشة. ألغيت الاقتراح.");return
                }
                guard let name=menu.selection(choice) else{
                    onAnswer?(choice<0 ? "تحقق من تنزيل النموذج في الإعدادات." : "ما لقيت خيار مناسب بثقة.");return
                }
                proposalFrame=original
                confirmation=(name,view,clock)
                onAnswer?("أقترح «"+name+"». إذا مناسب، قل تأكيد.")
                return
            case .route(let goal):
                guard let perform,alive,clear?()==true,(try? await perform(.open("Settings")))==true else{return}
                await inspect(goal,seen:[])
                return
            case .seek(let label):
                guard let perform else{return}
                for step in 0...4 {
                    guard alive,revision==view,!Task.isCancelled,clear?()==true,let image=screen?.latestFrame else{return}
                    let began=clock
                    let result=await Task.detached(priority:.userInitiated){LocalVision.scan(label,image:image)}.value
                    guard alive,revision==view,!Task.isCancelled,clear?()==true,clock-began<3,let fresh=screen?.latestFrame else{return}
                    let outline=ScreenPatch.outline(image)
                    guard !outline.isEmpty,!ScreenPatch.differs(outline,ScreenPatch.outline(fresh)) else{onAnswer?("تغيرت الشاشة فتوقفت.");return}
                    if result.0 != nil {
                        proposalFrame=outline
                        if LocalGrammar.immediate(label) {
                            transferred=true
                            moving=false
                            submit(.tap(label),confirmed:true)
                            return
                        }
                        confirmation=(label,revision,clock)
                        onAnswer?("لقيت «"+label+"». للنقر قل تأكيد.")
                        return
                    }
                    guard result.1,step<4 else{onAnswer?("توقفت بدون نقرة. ما لقيت هدف واضح وفريد.");return}
                    let time=screen?.lastFrameAt ?? 0
                    guard (try? await perform(.drag(0.5,0.70,0.5,0.31,0.40)))==true else{return}
                    counters["local",default:0]+=1
                    do {try await Task.sleep(for:.milliseconds(950))}catch{return}
                    guard alive,revision==view,!Task.isCancelled,let camera=screen,camera.lastFrameAt>time,
                          let after=camera.latestFrame,ScreenPatch.differs(outline,ScreenPatch.outline(after)) else{
                        onAnswer?("توقف البحث لأن الصفحة ما تحركت أو تغيّر التطبيق.");return
                    }
                }
                return
            case .left:gesture = .drag(0.8,0.5,0.2,0.5,0.3)
            case .right:gesture = .drag(0.2,0.5,0.8,0.5,0.3)
            case .erase:gesture = .erase
            case .enter:gesture = .enter
            case .find,.launchTap:
                let first:Gesture, next:LocalAction
                if case .find(let q)=cmd {first = .spotlight;next = .type(q)}
                else if case .launchTap(let name,let label)=cmd {first = .open(name);next = .tap(label)}
                else {return}
                guard first.valid,alive,clear?()==true,let perform,(try? await perform(first))==true else{
                    onAnswer?("تعذّر فتح الوجهة. توقفت.");return
                }
                counters["local",default:0]+=1
                do {try await Task.sleep(for:.milliseconds(1200))} catch {return}
                let stamp=revision
                do {try await Task.sleep(for:.milliseconds(350))} catch {return}
                guard alive,!Task.isCancelled,stamp==revision,clear?()==true else{return}
                if case .type(let q)=next {
                    confirmation=nil
                    pendingSearch=(q,stamp,clock)
                    onAnswer?("إذا ظهر بحث الآيفون قل تأكيد لكتابة «"+q+"».")
                } else {moving=false;submit(next)}
                return
            case .home:gesture = .home
            case .switcher:gesture = .switcher
            case .search:gesture = .spotlight
            case .down:gesture = .drag(0.5,0.73,0.5,0.26,0.26)
            case .up:gesture = .drag(0.5,0.26,0.5,0.73,0.26)
            case .back:gesture = .drag(0.005,0.5,0.75,0.5,0.24)
            case .type(let text):gesture = .text(text)
            case .open(let name):gesture = .open(name)
            case .stop:return
            case .tap(let label):
                guard let image=screen?.latestFrame else{return}
                if let expected,ScreenPatch.differs(expected,ScreenPatch.outline(image)){onAnswer?("تغيرت الشاشة.");return}
                if let plan=continuation,ScreenPatch.differs(plan.2,ScreenPatch.outline(image)){onAnswer?("الشاشة تغيّرت، أوقفت المسار.");return}
                let began=clock
                let point=await Task.detached(priority:.userInitiated){ LocalVision.locate(label,image:image) }.value
                guard alive,revision==view,!Task.isCancelled else{return}
                guard let p=point,clock-began<2.5,let current=screen?.latestFrame else{
                    onAnswer?("ما لقيت زر واحد واضح بهذا الاسم.");return
                }
                let stable=await Task.detached(priority:.userInitiated){
                    let original=ScreenPatch.outline(image)
                    return !original.isEmpty && !ScreenPatch.differs(original,ScreenPatch.outline(current))
                }.value
                guard stable else {onAnswer?("تغيرت الشاشة. أعد الأمر.");return}
                gesture = .tap(Double(p.x),Double(p.y))
            }
            guard alive,revision==view,!Task.isCancelled,gesture.valid,clear?()==true,let perform else{return}
            if (try? await perform(gesture))==true {counters["local",default:0]+=1;onStep?(.success)
                if case .tap=cmd,!trail.isEmpty,let expected {
                    let rest=trail
                    let time=screen?.lastFrameAt ?? 0
                    for _ in 0..<12 {
                        do{try await Task.sleep(for:.milliseconds(200))}catch{return}
                        guard alive,revision==view,trail==rest,clear?()==true else{return}
                        guard let camera=screen,camera.lastFrameAt>time,let fresh=camera.latestFrame else{continue}
                        let now=ScreenPatch.outline(fresh)
                        guard !now.isEmpty,ScreenPatch.differs(expected,now) else{continue}
                        do{try await Task.sleep(for:.milliseconds(400))}catch{return}
                        guard alive,revision==view,trail==rest,let latest=camera.latestFrame,!ScreenPatch.differs(now,ScreenPatch.outline(latest)) else{continue}
                        trail=[]
                        Task { [weak self] in
                            guard let self,self.revision==view,!self.moving else{return}
                            self.followLabels(rest)
                        }
                        return
                    }
                    trail=[];onAnswer?("توقفت لأن الصفحة ما تغيّرت بوضوح.");return
                }
                if let plan=continuation,case .tap(let name)=cmd,revision==view {
                    await inspect(plan.0,seen:plan.1.union([LocalGrammar.key(name)]))
                }
            }
            else if active {errors+=1;onAnswer?(reason ?? "تعذر التنفيذ. تأكد أن المشاركة شغالة والآيفون مفتوح واللوحة تدعم لغة الكتابة.")}
        }
    }
}
