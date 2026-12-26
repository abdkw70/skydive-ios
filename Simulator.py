#!/usr/bin/env python3
"""Exercise real LocalCall dispatch on Linux with no device, no captures or live audio."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess,sys
src=Path(sys.argv[1])/'iOS/App'
def read(name):return (src/(name+'.swift')).read_text()
channel=read('Channel')
proto=read('PhoneCall').split('extension PhoneSession:')[0].replace('extension SoloAudio: VoiceInput {}','')
call=read('LocalCall')
call=call[call.index('@MainActor final class LocalCall'):]
call=call[:call.index('    private var lastPartial=')]+call[call.index('    var foreground:'):]
call=call[:call.index('        silence?.cancel()')]+'''        action?.cancel();mic.stop();screen=nil;confirmation=nil
    }
'''+call[call.index('    func fence()'):]
call=call[:call.index('    func arm()')]+'''    func arm(){armed=true}
'''+call[call.index('    func spoken('):]
mocks="""
actor ModelChoice {static let shared=ModelChoice();func choose(_ prompt:String,count:Int)->Int {2}}
class GlideAccount {}
struct FlightFault {}
struct OwnerAsk {}
enum SessionStep {case success}
struct FakeFrame: Sendable {var page:UInt8=0}
class PhoneCapture {var latestFrame:FakeFrame?=FakeFrame();var lastFrameAt=1.0}
enum LocalVision {
 static func labels(_ image:FakeFrame)->[String]{
    switch image.page {
    case 2:return ["Settings","Wi-Fi","General"]
    case 3:return ["General","About","Software Update"]
    default:return ["About","Model Name","Model Number"]
    }
 }
 static func scan(_ label:String,image:FakeFrame)->(CGPoint?,Bool){image.page==1 || labels(image).contains(label) ? (CGPoint(x:0.2,y:0.3),false):(nil,true)}
 static func locate(_ label:String,image:FakeFrame)->CGPoint? {["7","General","About"].contains(label) ? CGPoint(x:0.2,y:0.3) : nil}}
enum ScreenPatch {
 static func outline(_ image:FakeFrame)->[UInt8]{[image.page]}
 static func differs(_ a:[UInt8],_ b:[UInt8])->Bool {a != b}
}
@main struct Exercise {
 @MainActor static func main() async throws {
    let call=LocalCall(),camera=PhoneCapture()
    var allowed=true
    var actions=[Gesture]()
    call.valid={true};call.clear={allowed}
    call.perform={ actions.append($0);return true }
    let job=Task {try await call.connect(account:GlideAccount(),capture:camera,earlier:nil)}
    for _ in 0..<100 where !call.alive {await Task.yield()}
    precondition(call.alive)
    func pause() async throws {try await Task.sleep(for:.milliseconds(540))}
    precondition(call.say("افتح الحاسبة"));try await pause()
    precondition(actions == [.open("Calculator")])
    precondition(call.say("اضغط ٧"));try await pause()
    precondition(actions.count==1)
    call.fence();_ = call.say("تأكيد");try await pause()
    precondition(actions.count==1)
    _ = call.say("اضغط سبعة");try await pause();_=call.say("تأكيد");try await pause()
    precondition(actions.last == .tap(0.2,0.3))
    _=call.say("اكتب مرحبا");try await pause();precondition(actions.last == .text("مرحبا"))
    _=call.say("انزل");try await pause();precondition(actions.count==4)
    precondition(!call.say("unknown"))
    _=call.say("افتح الحاسبة واضغط سبعة");try await Task.sleep(for:.seconds(2))
    precondition(actions.count==5 && actions.last == .open("Calculator"))
    _=call.say("تأكيد");try await pause();precondition(actions.last == .tap(0.2,0.3))
    _=call.say("ابحث عن الكويت");try await Task.sleep(for:.seconds(2))
    precondition(actions.last == .spotlight)
    _=call.say("تأكيد");try await pause();precondition(actions.last == .text("الكويت"))
    call.perform={ gesture in
        actions.append(gesture)
        if case .drag=gesture {camera.latestFrame=FakeFrame(page:1);camera.lastFrameAt+=1}
        return true
    }
    _=call.say("انزل لين تلاقي 7");try await Task.sleep(for:.milliseconds(1600))
    precondition(actions.count==9)
    _=call.say("تأكيد");try await pause();precondition(actions.last == .tap(0.2,0.3))
    camera.latestFrame=FakeFrame()
    _=call.say("scroll to 7");try await pause();call.fence()
    try await Task.sleep(for:.seconds(1));_=call.say("تأكيد");try await pause()
    precondition(actions.count==11)
    camera.latestFrame=FakeFrame(page:2)
    var answer=""
    call.onAnswer={answer=$0}
    call.perform={ g in
        actions.append(g)
        if case .tap=g {camera.latestFrame=FakeFrame(page:(camera.latestFrame?.page ?? 0)+1)}
        return true
    }
    func settle() async throws {try await Task.sleep(for:.milliseconds(2000))}
    _=call.say("وريني معلومات الجهاز");try await settle()
    precondition(answer.contains("General"))
    _=call.say("تأكيد");try await settle()
    precondition(answer.contains("About"))
    _=call.say("تأكيد");try await settle()
    precondition(answer.contains("ظهرت") && actions.count==14)
    camera.latestFrame=FakeFrame(page:2)
    _=call.say("ساعدني أوصل إلى عام");try await pause()
    precondition(answer.contains("General") && actions.count==14)
    camera.latestFrame=FakeFrame(page:3)
    _=call.say("تأكيد");try await pause()
    precondition(actions.count==14)
    var direct=false
    call.foreground={ words in direct=LocalGrammar.youtube(words);return direct }
    call.spoken("افتح يوتيوب")
    precondition(direct && actions.count==14)
    call.foreground=nil
    call.spoken("افتح يوتيوب");try await pause()
    precondition(actions.last == .open("YouTube") && actions.count==15)
    call.spoken("اضغط سبعة");try await pause()
    precondition(actions.count==16 && actions.last == .tap(0.2,0.3))
    call.spoken("تأكيد");try await pause()
    precondition(actions.last == .tap(0.2,0.3) && actions.count==16)
    camera.latestFrame=FakeFrame(page:2)
    call.followLabels(["General","About"]);try await pause()
    precondition(answer.contains("General") && actions.count==16)
    call.spoken("تأكيد");try await pause();camera.lastFrameAt+=1;try await settle()
    precondition(answer.contains("About") && actions.count==17)
    call.spoken("تأكيد");try await pause();precondition(actions.count==18)
    allowed=false;_=call.say("افتح سفاري");try await pause()
    call.close();try await job.value
    precondition(!call.alive && actions.count==18)
    print("Simulated dispatch, confirmation, view change, blocked controls, and close passed")
 }
}
"""
with TemporaryDirectory() as tmp:
    main=Path(tmp)/'Test.swift'
    main.write_text('\n'.join([proto,channel[channel.index('enum Gesture:'):channel.index('struct Input:')],read('LaunchName'),read('LiveVoice'),read('LocalGrammar'),call,mocks]))
    subprocess.run(['swiftc','-parse-as-library',str(main),'-o',tmp+'/test'],check=True)
    subprocess.run([tmp+'/test'],check=True)
