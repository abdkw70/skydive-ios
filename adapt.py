#!/usr/bin/env python3
from pathlib import Path
import sys, shutil
root=Path(sys.argv[1])
base=Path(__file__).parent
app=root/'iOS/App'
def edit(file,fn):
    p=app/file
    old=p.read_text()
    new=fn(old)
    assert old!=new, file
    p.write_text('// Modified for Dive Offline: local commands, no remote call provider.\n'+new if file.endswith('.swift') else new)
def region(s,a,b,value):
    i=s.index(a);j=s.index(b,i)
    return s[:i]+value+s[j:]
for name in ['LocalGrammar.swift','LocalCall.swift','ModelChoice.swift','DiveRank.c']:
    shutil.copyfile(base/name,app/name)
def live(s):
    s=s.replace('import SwiftUI','import SwiftUI\nimport Speech',1)
    s=s.replace('brain.routed ? RouterVault.saved : account.signedIn','true').replace('brain.routed ? RouterCall(setup:.saved) : PhoneSession()','LocalCall()')
    s=s.replace('account.restoreIfNeeded()','_ = connected')
    s=s.replace('func start(){','''func start(){
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            SFSpeechRecognizer.requestAuthorization { [weak self] _ in
                Task { @MainActor in self?.status="اضغط بدء مرة أخرى بعد إذن الكلام." }
            }
            return
        }''',1)
    assert 'LocalCall()' in s and 'account.restoreIfNeeded()' not in s
    return s
edit('FlightLive.swift',live)
def home(s):
    s=region(s,'Text(model.brain.routed ?','\n            }','Text("يعمل الصوت وقراءة الشاشة على الجهاز. قل افتح الحاسبة. لإيقاف الجلسة قل دايف توقف.")')
    return s.replace('model.brain.routed ? "Start talking" : "Start Skydive"','"بدء التحكم المحلي"').replace('let Skydive tap','let Dive Offline tap')
edit('LiveView.swift',home)
def settings(s):
    s=region(s,'                Button { choosing = true }','                Status(title: "Microphone"', '''                LocalPreferences()
''')
    s=region(s,'        FlightSection(title: "Account and privacy"','            if paired {','''        FlightSection(title: "الخصوصية", footer: "تنفيذ الأوامر محلي. قد يتطلب إعداد خدمات الجهاز اتصالًا بخوادم Apple. أوقف المشاركة قبل فتح بيانات حساسة.") {
''')
    s=s.replace('Pair it on Wi-Fi, then connect \\(brain.account).','Pair it on Wi-Fi for local control.')
    return s+'''
private struct LocalPreferences: View {
    @AppStorage("offline.locale") private var locale="ar-SA"
    var body: some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Dive Offline").font(.headline)
            ModelPanel()
            Picker("لغة الأوامر",selection:$locale) {
                Text("عربي").tag("ar-SA")
                Text("English").tag("en-US")
            }.pickerStyle(.segmented)
            Text("افتح يوتيوب • انزل • ارجع • اكتب مرحبا").font(.subheadline)
            Text("اضغط سبعة، ثم تأكيد خلال ١٢ ثانية. يتطلب الصوت دعم اللغة على الجهاز.").font(.footnote)
        }.padding()
    }
}
'''
edit('SettingsPage.swift',settings)
edit('FlightGuide.swift',lambda s:s.replace('Skydive','Dive Offline'))
edit('Brain.swift',lambda s:s.replace('routed ? "Mobile Dive" : "Skydive"','"Dive Offline"'))
edit('RecoveryTunnel.swift',lambda s:s.replace('io.github.pallavag.skydive.live','io.github.abdkw70.diveoffline'))
edit('../project.yml',lambda s:s.replace('io.github.pallavag.skydive.live','io.github.abdkw70.diveoffline').replace('CFBundleDisplayName: Mobile Dive','CFBundleDisplayName: Dive Offline').replace('with Skydive.','locally.').replace('NSMicrophoneUsageDescription: Your voice and the entire shared screen go to OpenAI during your Skydive session.','NSMicrophoneUsageDescription: Listen for your commands on this iPhone during screen sharing.\n        NSSpeechRecognitionUsageDescription: Recognize commands using only on-device speech recognition.'))
(root/'NOTICE').write_text((root/'NOTICE').read_text()+'\nDive Offline modifications: local speech, command parsing, Vision OCR, settings and identifiers. Independent from Mobile Dive, OpenAI and Apple.\n')

with (app/'Bridge.h').open('a') as header:
    header.write('\nint dive_rank(const char *path, const char *prompt, int count);\n')
edit('../project.yml',lambda s:s.replace('      - framework: WebRTC.xcframework','      - framework: llama.xcframework\n        embed: true\n        codeSign: true\n      - framework: WebRTC.xcframework'))
prepare=root/'Tools/prepare.sh'
prepare.write_text(prepare.read_text().replace('cd "$src"; xcodegen generate', '''(
    cd "$d"
    curl -fLsS --retry 2 https://github.com/ggml-org/llama.cpp/releases/download/b5046/llama-b5046-xcframework.zip -o llama.zip
    echo 'c19be78b5f00d8d29a25da41042cb7afa094cbf6280a225abe614b03b20029ab  llama.zip' | shasum -a 256 -c -
    mkdir -p rank-sdk
    ditto -xk llama.zip rank-sdk
    sdk=$(find "$d/rank-sdk" -type d -name llama.xcframework -print -quit)
    test -n "$sdk"
    ln -sfn "$sdk" "$src/llama.xcframework"
)
cd "$src"; xcodegen generate'''))
shutil.copyfile(base/'llama-LICENSE.txt',app/'llama-LICENSE.txt')
# v30: foreground user-requested YouTube opens do not depend on a background transition.
def direct(s):
    s=s.replace('        guard phase == .live,session?.say(words)==true else {return false}', '''        guard phase == .live else{return false}
        if app.applicationState == .active,LocalGrammar.youtube(words) {
            askedAt=now
            voice.stop()
            lastAnswer="جارٍ فتح يوتيوب…"
            let token=ticket
            Task { @MainActor [weak self] in
                guard let self,self.phase == .live,self.ticket==token else{return}
                let web=URL(string:"https://www.youtube.com/")!
                if await self.app.open(web,options:[.universalLinksOnly:true]) {
                    self.lastAnswer="قبل النظام فتح يوتيوب."
                    return
                }
                guard self.phase == .live,self.ticket==token,self.app.applicationState == .active else{return}
                let ok=await self.app.open(web,options:[:])
                self.lastAnswer=ok ? "فتح النظام رابط يوتيوب." : "رفض النظام فتح رابط يوتيوب."
            }
            return true
        }
        guard session?.say(words)==true else{lastAnswer="ما فهمت الأمر. جرّب افتح يوتيوب أو الرئيسية.";return false}
        lastAnswer=nil''')
    s=s.replace('guard requested != nil else {rejected+=1;return false}', '''guard requested != nil else {
                rejected+=1
                (session as? LocalCall)?.reason="ما لقيت التطبيق بالاسم. جرّب اسمه مثل ما يظهر على الشاشة."
                return false
            }''')
    s=s.replace('guard ScreenFrame.hasContrast(frame) else {rejected+=1;return false}', '''guard ScreenFrame.hasContrast(frame) else {
            (session as? LocalCall)?.reason="صورة الشاشة غير واضحة أو محمية. جرّب الشاشة الرئيسية."
            rejected+=1;return false
        }''')
    s=s.replace('guard now<deadline,open(),revision==view,service.alive else {rejected+=1;return false}', '''guard now<deadline,open(),revision==view,service.alive else {
            (session as? LocalCall)?.reason="تغيّرت الشاشة أو انتهت مهلة التنفيذ. انتظر استقرار الشاشة."
            rejected+=1;return false
        }''')
    s=s.replace('guard sent == .sent else {arriving=0;rejected+=1;return false}', '''guard sent == .sent else {
            (session as? LocalCall)?.reason="ما وصل تأكيد من الآيفون. افحص الاتصال من إعدادات التطبيق."
            arriving=0;rejected+=1;return false
        }''')
    assert 'LocalGrammar.youtube' in s and s.count('?.reason=')>=4
    return s
edit('FlightLive.swift',direct)
edit('LiveView.swift',lambda s:s.replace('Text("Mobile Dive")','Text("Dive Offline · 31")').replace('"I’m listening"','"جلسة التحكم"'))
edit('../project.yml',lambda s:s.replace('CURRENT_PROJECT_VERSION: 29','CURRENT_PROJECT_VERSION: 31'))

def speechBridge(s):
    return s.replace('        service.valid=', '''        if let local=service as? LocalCall {
            local.feedback={ [weak self] message in
                guard let self,self.ticket==id else{return}
                self.lastAnswer=message
            }
            local.foreground={ [weak self] words in
                guard let self,self.ticket==id,self.app.applicationState == .active else{return false}
                return self.reply(words)
            }
        }
        service.valid=''')
edit('FlightLive.swift',speechBridge)
