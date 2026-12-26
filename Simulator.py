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
    precondition(actions.count==10 && actions.last == .tap(0.2,0.3))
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
    precondition(actions.count==17 && camera.latestFrame?.page==3)
    camera.lastFrameAt+=1;try await settle()
    precondition(actions.count==18 && camera.latestFrame?.page==4)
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

# Run the same controller against synthetic screens and a recording gesture driver.
controller=Path(__file__).with_name("Run39.swift").read_text()
controller=controller.replace("private func execute39","func execute39")
controller=controller[:controller.index('                    if step=="SCREEN"')] + controller[controller.index('                    if step=="DOWN"'):]
controller=controller.replace('try await Task.sleep(for:.milliseconds(ms))','await Task.yield()')
controller+="\n"+Path(__file__).with_name("Navigate40.swift").read_text().replace("private func navigate40","func navigate40")
vision=read("Screen39")
vision='enum Screen39 { static func shutter(_ image:CGImage)->CGPoint? {nil}\n'+vision[vision.index('    static func point('):]
stub=r'''
typealias CGImage=[(String,CGPoint,Float)]
actor ModelChoice {
    static let shared=ModelChoice()
    func choose(_ goal:String,count:Int) async ->Int {
        try? await Task.sleep(for:.milliseconds(300))
        return 1
    }
}
enum LocalVision {
    static func read(_ image:CGImage)->CGImage{image}
    static func locate(_ label:String,image:CGImage)->CGPoint? {
        guard let i=LocalGrammar.unique(label,labels(image)) else{return nil}
        return image[i].1
    }
    static func labels(_ image:CGImage)->[String]{image.map{$0.0}}
}
enum ScreenFrame { static func hasContrast(_ image:CGImage)->Bool{!image.isEmpty} }
enum ScreenPatch {
    static func outline(_ image:CGImage)->[UInt8]{[UInt8(image.count)]}
    static func differs(_ a:[UInt8],_ b:[UInt8])->Bool{a != b}
}
enum FlightFault:Error {case home}
enum Status {case live,active,background,universalLinksOnly}
class LocalCall {func followLabels(_ labels:[String]){}}
class UI {
    var isProtectedDataAvailable=true
    var applicationState=Status.background
    var url:URL?
    func open(_ u:URL,options:[Status:Bool]) async ->Bool {url=u;return true}
}
class Camera {var latestFrame:CGImage?}
func line(_ name:String,_ x:Double,_ y:Double)->(String,CGPoint,Float){(name,CGPoint(x:x,y:y),1)}
@MainActor final class FlightLive {
    var app=UI(),ticket=UUID(),turn=UUID(),phase=Status.live,revision:UInt64=1
    var answerJob:Task<Void,Never>?,lastAnswer:String?,lastApp:String?,session:Any?
    var capture:Camera?=Camera(),pending=false,videoMode=false
    var trace=[Gesture]()
    var keyboard=false
    func goBack(){}
    func ready(_ id:UUID)->Bool{true}
    func comeForward()async{app.applicationState = .active}
    func waitActive(_ id:UUID,limit:Int) async throws{}
    func deliver(_ action:Gesture,id:UUID) async throws->Bool{
        trace.append(action)
        if case .tap=action,keyboard {capture?.latestFrame=[line("Search",0.4,0.2),line("123",0.1,0.83)]}
        return true
    }
    func navigateTest(_ goal:String,_ lines:CGImage,change:Bool=false) async {
        trace=[];capture?.latestFrame=lines;keyboard=false
        navigate40(goal)
        if change {
            try? await Task.sleep(for:.milliseconds(520))
            revision+=1
            capture?.latestFrame=[]
        }
        await answerJob?.value
    }
    func test(_ text:String,_ lines:CGImage) async {
        trace=[];app=UI();lastApp=nil;lastAnswer=nil
        capture?.latestFrame=lines
        execute39(Intent39.parse(text)!)
        await answerJob?.value
    }
}
@main struct Run {
    @MainActor static func main()async {
        let f=FlightLive()
        let battery=line("البطارية",0.35,0.25)
        await f.navigateTest("البطاريه",[battery])
        precondition(f.trace == [.tap(0.35,0.25)])
        await f.navigateTest("البطاريه",[battery,battery])
        precondition(f.trace.isEmpty)
        await f.navigateTest("مساحه التخزين",[line("General",0.4,0.3)],change:true)
        precondition(f.trace.isEmpty)
        await f.navigateTest("ارسال",[line("Send",0.4,0.3)])
        precondition(f.trace.isEmpty)
        print("Navigation: exact, duplicate, stale and disallowed targets checked")
        let field=[line("Search",0.3,0.21)]
        await f.test("افتح سفاري وابحث عن برج الكويت",[])
        let web=URLComponents(url:f.app.url!,resolvingAgainstBaseURL:false)!
        precondition(web.host=="www.google.com" && web.queryItems?.first?.value=="برج الكويت" && f.trace.isEmpty)
        await f.test("ادخل سفاري",field)
        precondition(f.trace == [.open("Safari")])
        await f.test("ابحث لي عن سيارات",[line("الاشتراكات",0.4,0.14)])
        precondition(f.app.url?.host=="www.youtube.com" && f.trace.isEmpty)
        await f.test("ابحث عن مطعم",[line("Google Maps",0.1,0.75)])
        let mapURL=URLComponents(url:f.app.url!,resolvingAgainstBaseURL:false)!
        precondition(mapURL.host=="www.google.com" && mapURL.path=="/maps/search/" && f.trace.isEmpty)
        precondition(mapURL.queryItems?.contains(URLQueryItem(name:"api",value:"1"))==true)
        precondition(mapURL.queryItems?.contains(URLQueryItem(name:"query",value:"مطعم"))==true)
        await f.test("ادخل الى جيميل وادخل اول بريد",[line("كل البريد الوارد",0.7,0.16),line("6:36 ص",0.12,0.24),line("Sender",0.68,0.24)])
        precondition(f.trace.count==2 && f.trace.first == .open("Gmail"))
        await f.test("افتح أول مقطع باليوتيوب",[line("الاشتراكات",0.4,0.14),line("21:22",0.13,0.77)])
        precondition(f.trace.count==1)
        await f.test("ابحث عن سيارات",field)
        precondition(f.trace.count==1)
        f.keyboard=true
        await f.test("ابحث عن سيارات",field)
        precondition(f.trace == [.tap(0.3,0.21),.text("سيارات"),.enter])
        await f.test("ابحث عن سيارات",field+field)
        precondition(f.trace.isEmpty)
        await f.test("افتح سناب شات والتقط صورة",field)
        precondition(f.trace == [.open("Snapchat")])
        print("Context and gesture dispatch passed on simulated views")
    }
}
'''
with TemporaryDirectory() as tmp:
    main=Path(tmp)/'Context.swift'
    main.write_text('\n'.join(['import Foundation',channel[channel.index('enum Gesture:'):channel.index('struct Input:')],read('LaunchName'),read('LocalGrammar'),stub,vision,controller]))
    subprocess.run(['swiftc','-parse-as-library',str(main),'-o',tmp+'/test'],check=True)
    subprocess.run([tmp+'/test'],check=True)
