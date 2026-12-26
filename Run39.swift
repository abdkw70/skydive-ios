
extension FlightLive {
    private func execute39(_ steps:[String]){
        let id=ticket, stamp=turn
        answerJob=Task { @MainActor [weak self] in
            guard let self else{return}
            @MainActor func live()->Bool {self.ticket==id && self.turn==stamp && self.phase == .live && !Task.isCancelled && self.app.isProtectedDataAvailable}
            @MainActor func fail(_ text:String){if live(){self.lastAnswer=text}}
            @MainActor func pause(_ ms:Int) async throws {try await Task.sleep(for:.milliseconds(ms));if !live(){throw CancellationError()}}
            @MainActor func send(_ action:Gesture) async throws {
                guard live(),action.valid,try await self.deliver(action,id:id) else{throw FlightFault.home}
            }
            @MainActor func openQuery(_ name:String,_ url:URL,_ q:String) async throws {
                guard live() else{return}
                if self.app.applicationState != .active {await self.comeForward();try await self.waitActive(id,limit:4)}
                guard live() else{return}
                var ok=false
                if name=="YouTube" || name=="Google Maps"{ok=await self.app.open(url,options:[.universalLinksOnly:true])}
                if !ok && live(){ok=await self.app.open(url,options:[:])}
                guard live() else{return}
                self.videoMode=name=="YouTube" && ok
                self.lastApp=ok ? Intent39.bundles[name]:nil
                fail(ok ? "أرسلت رابط البحث عن «"+q+"»":"تعذّر فتح رابط البحث.")
            }
            do {
                guard live() else{return}
                // A named URL search is not a gesture. Never go Home or wait for OCR first.
                if steps.count==2,steps[0].hasPrefix("OPEN:"),steps[1].hasPrefix("QUERY:") {
                    let name=String(steps[0].dropFirst(5)),q=String(steps[1].dropFirst(6))
                    if let url=Intent39.searchLink(name,q){
                        try await openQuery(name,url,q)
                        return
                    }
                }
                if self.app.applicationState == .active {self.goBack()}
                for _ in 0..<40 {
                    if self.ready(id) && !self.pending {break}
                    try await pause(125)
                }
                guard self.ready(id) else{fail("تحقق من مشاركة الشاشة والاتصال.");return}
                var target=Intent39.bundles.first(where:{$0.value==self.lastApp})?.key
                var opened=false
                for (index,step) in steps.enumerated(){
                    guard live(),self.ready(id) else{return}
                    if step.hasPrefix("OPEN:"){
                        let name=String(step.dropFirst(5))
                        if index+1<steps.count,steps[index+1].hasPrefix("QUERY:"),["Safari","YouTube","Google Maps","Maps","Chrome"].contains(name){
                            target=name
                            continue
                        }
                        guard let ok=try? await self.deliver(.open(name),id:id),ok else{
                            fail("تعذّر فتح «"+name+"». جرّب الاسم الظاهر تحت الأيقونة.");return
                        }
                        self.videoMode=name=="YouTube"
                        target=name;opened=true
                        if index+1<steps.count {try await pause(1150)}
                        continue
                    }
                    let view=self.revision
                    guard let frame=self.capture?.latestFrame,ScreenFrame.hasContrast(frame) else{fail("لا أستطيع قراءة الشاشة.");return}
                    if step=="SCREEN" {
                        var access=PHPhotoLibrary.authorizationStatus(for:.addOnly)
                        if access == .notDetermined {
                            await self.comeForward()
                            try? await self.waitActive(id,limit:3)
                            guard live() else{return}
                            access=await PHPhotoLibrary.requestAuthorization(for:.addOnly)
                        }
                        guard live(),access == .authorized || access == .limited else{fail("اسمح بإضافة الصور.");return}
                        let image=UIImage(cgImage:frame)
                        try await PHPhotoLibrary.shared().performChanges{_ = PHAssetChangeRequest.creationRequestForAsset(from:image)}
                        fail("حفظت لقطة الشاشة في الصور.");return
                    }
                    if step=="DOWN" || step=="UP" {
                        let y:Double=step=="DOWN" ? 0.72:0.28
                        try await send(.drag(0.5,y,0.5,1-y,0.32))
                        try await pause(650)
                        continue
                    }
                    if step.hasPrefix("TAP:"){
                        (self.session as? LocalCall)?.followLabels(steps.dropFirst(index).map{String($0.dropFirst(4))})
                        return
                    }
                    if step=="UNKNOWN" {fail("حدّد نوع العنصر أو اسمه الظاهر.");return}
                    let q=step.hasPrefix("QUERY:") ? String(step.dropFirst(6)):""
                    if !q.isEmpty || step.hasPrefix("VIDEOITEM:") || step.hasPrefix("MAIL:"){
                        let inferred=await Task.detached(priority:.userInitiated){Screen39.context(frame)}.value
                        guard live(),self.revision==view else{return}
                        if index==0 {target=inferred ?? target}
                        if step.hasPrefix("MAIL:") && !["Gmail","Mail"].contains(target ?? "") {fail("افتح قائمة البريد الوارد أولاً.");return}
                        if step.hasPrefix("VIDEOITEM:") && target != "YouTube" {fail("افتح قائمة مقاطع يوتيوب أولاً.");return}
                        if !q.isEmpty {
                            if let name=target,let url=Intent39.searchLink(name,q) {
                                try await openQuery(name,url,q)
                                return
                            }
                        }
                    }
                    if step=="SHUTTER" && !["Snapchat","Camera"].contains(target ?? ""){
                        guard Screen39.shutter(frame) != nil else{fail("ما ظهر زر التصوير.");return}
                    }
                    let kind=q.isEmpty ? step:"FIELD"
                    let point=await Task.detached(priority:.userInitiated){Screen39.point(kind,frame)}.value
                    guard live(),self.revision==view,let current=self.capture?.latestFrame else{return}
                    guard let p=point else{fail(kind=="FIELD" ? "ما ظهر حقل بحث واضح داخل التطبيق.":"ما ظهر هدف واضح. ما نقرت.");return}
                    if kind=="SHUTTER" {
                        guard let fresh=Screen39.shutter(current),abs(fresh.y-p.y)<0.01 else{fail("تغيّر زر التصوير.");return}
                    } else {
                        let before=ScreenPatch.outline(frame)
                        guard !before.isEmpty,!ScreenPatch.differs(before,ScreenPatch.outline(current)) else{fail("تغيّرت الشاشة. أعد الطلب.");return}
                    }
                    try await send(.tap(Double(p.x),Double(p.y)))
                    if !q.isEmpty {
                        var focused=false
                        for _ in 0..<10 {
                            try await pause(250)
                            guard self.revision==view,self.ready(id) else{return}
                            if let shot=self.capture?.latestFrame,Screen39.focusedSearch(shot){focused=true;break}
                        }
                        guard focused,live() else{fail("لم أتحقق من حقل البحث. ما كتبت شيئاً.");return}
                        try await send(.text(q))
                        try await pause(450)
                        guard self.revision==view else{return}
                        try await send(.enter)
                    }
                    if kind=="SHUTTER"{fail("ضغطت زر التصوير. ما أرسلت الصورة.");return}
                    if index+1<steps.count {try await pause(750)}
                }
                if !opened || steps.count>1 {fail("أرسلت الأمر. شنو بعد؟")}
            } catch {fail("توقف التنفيذ. تحقق من الشاشة والاتصال.")}
        }
    }
}
