// Local menu navigation. Screen text can only identify an allowed menu label.
extension FlightLive {
    private func navigate40(_ goal:String) {
        let id=ticket, stamp=turn
        answerJob=Task { @MainActor [weak self] in
            guard let self else{return}
            @MainActor func live()->Bool {
                !Task.isCancelled && self.ticket==id && self.turn==stamp &&
                self.phase == .live && self.app.isProtectedDataAvailable
            }
            @MainActor func note(_ text:String){if live(){self.lastAnswer=text}}
            if self.app.applicationState == .active {self.goBack()}
            var seen=Set<String>()
            var previous:[UInt8]?
            for round in 1...4 {
                var snapshot:CGImage?
                var last=[UInt8]()
                for _ in 0..<18 {
                    do {try await Task.sleep(for:.milliseconds(200))}catch{return}
                    guard live() else{return}
                    guard self.ready(id),!self.pending,let image=self.capture?.latestFrame,ScreenFrame.hasContrast(image) else{continue}
                    let patch=ScreenPatch.outline(image)
                    guard !patch.isEmpty else{continue}
                    if let previous,!ScreenPatch.differs(previous,patch){continue}
                    if !last.isEmpty,!ScreenPatch.differs(last,patch){snapshot=image;break}
                    last=patch
                }
                guard let frame=snapshot else{note("توقفت لأن الشاشة لم تتغير أو لم تستقر.");return}
                let view=self.revision, before=ScreenPatch.outline(frame)
                let labels=await Task.detached(priority:.userInitiated){LocalVision.labels(frame)}.value
                guard live(),self.revision==view else{return}
                let choices=labels.filter{!seen.contains(LocalGrammar.key($0))}
                guard let menu=MenuPrompt(goal,labels:choices) else{note("لم أجد قائمة واضحة للتنقل.");return}
                let exact=menu.options.first{LocalGrammar.key($0)==goal}
                let label:String
                if let exact {label=exact}
                else {
                    let index=await ModelChoice.shared.choose(menu.prompt,count:menu.options.count)
                    guard let option=menu.selection(index) else{
                        note(index<0 ? "نزّل النموذج المحلي من إعدادات دايف للتنقل بالهدف.":"توقفت لأن الخيار التالي غير واضح.");return
                    }
                    label=option
                }
                guard live(),self.ready(id),self.revision==view,let current=self.capture?.latestFrame,
                      !ScreenPatch.differs(before,ScreenPatch.outline(current)) else{note("تغيّرت الشاشة. أعد الطلب.");return}
                let point=await Task.detached(priority:.userInitiated){LocalVision.locate(label,image:current)}.value
                guard live(),self.ready(id),self.revision==view,let p=point,p.y>0.08,p.y<0.91,
                      let fresh=self.capture?.latestFrame,!ScreenPatch.differs(before,ScreenPatch.outline(fresh)),
                      seen.insert(LocalGrammar.key(label)).inserted else{note("تعذّر التحقق من موضع الخيار.");return}
                guard (try? await self.deliver(.tap(Double(p.x),Double(p.y)),id:id))==true else{note("تعذّر النقر.");return}
                previous=before
                note("ضغطت «"+label+"»")
                if exact != nil {return}
                if round==4 {note("توقفت بعد أربع خطوات. آخر خيار «"+label+"».")}
            }
        }
    }
}
