// Apache-2.0. Optional one-step local ranking of visible navigation items.
import SwiftUI
import Foundation
import CryptoKit

actor ModelChoice {
    static let shared = ModelChoice()
    static let url = URL.cachesDirectory.appending(path:"offline-qwen-1.5-q4.gguf")
    static let digest = "6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e"
    static let source = URL(string:"https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf")!
    private var downloading=false
    func download() async throws {
        guard !downloading else {throw URLError(.resourceUnavailable)}
        downloading=true
        defer {downloading=false}
        let (file,response)=try await URLSession.shared.download(from:Self.source)
        defer {try? FileManager.default.removeItem(at:file)}
        guard (response as? HTTPURLResponse)?.statusCode==200 else{throw URLError(.badServerResponse)}
        let stream=try FileHandle(forReadingFrom:file)
        defer {try? stream.close()}
        var hash=SHA256()
        while let chunk=try stream.read(upToCount:1048576),!chunk.isEmpty {
            try Task.checkCancellation()
            hash.update(data:chunk)
        }
        guard hash.finalize().map({String(format:"%02x",$0)}).joined()==Self.digest else{throw URLError(.cannotDecodeContentData)}
        try FileManager.default.moveItem(at:file,to:Self.url)
    }
    func choose(_ prompt:String,count:Int)->Int {
        guard FileManager.default.fileExists(atPath:Self.url.path) else{return -1}
        return Int(dive_rank(Self.url.path,prompt,Int32(count)))
    }
    func remove() throws {try FileManager.default.removeItem(at:Self.url)}
}

struct ModelPanel: View {
    @State private var installed=FileManager.default.fileExists(atPath:ModelChoice.url.path)
    @State private var busy=false
    @State private var message=""
    var body: some View {
        VStack(alignment:.leading) {
            Text("Qwen2.5 1.5B • اختياري وتجريبي").font(.headline)
            Text("للأسئلة والمحادثة المحلية. قد يخطئ. يظهر الرد في النشاط المباشر، حتى على شاشة القفل.").font(.footnote)
            Button(installed ? "حذف النموذج من الجهاز" : "تنزيل النموذج من Hugging Face (١٫١٢ غيغابايت)") {
                busy=true
                message=installed ? "جارٍ الحذف" : "جارٍ التنزيل والتحقق. ابقَ داخل التطبيق."
                Task {
                    defer {busy=false;installed=FileManager.default.fileExists(atPath:ModelChoice.url.path)}
                    do {
                        if installed {try await ModelChoice.shared.remove();message="تم الحذف"}
                        else {try await ModelChoice.shared.download();message="اكتمل التحقق"}
                    } catch {message="تعذرت العملية. راجع الاتصال والمساحة المتاحة."}
                }
            }.disabled(busy)
            if busy {ProgressView()}
            Text(message).font(.footnote)
        }
    }
}

extension ModelChoice {
    func answer(_ question:String,history:String)->String {
        guard FileManager.default.fileExists(atPath:Self.url.path) else{return "للأسئلة العامة نزّل نموذج Qwen مرة واحدة من إعدادات دايف."}
        let clean={ (v:String) in v.replacingOccurrences(of:"<|",with:"").replacingOccurrences(of:"|>",with:"") }
        let prompt="<|im_start|>system\nأجب بالعربية باختصار. أنت مساعد محلي بلا إنترنت. لا تدّع تنفيذ أي إجراء.\n<|im_end|>\n<|im_start|>user\n"+clean(String(history.suffix(350)))+"\n"+clean(String(question.prefix(350)))+"<|im_end|>\n<|im_start|>assistant\n"
        var buffer=[CChar](repeating:0,count:2048)
        let n=dive_chat(Self.url.path,prompt,&buffer,2048)
        let result=String(decoding:buffer.prefix(Int(n)).map{UInt8(bitPattern:$0)},as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
        return result.isEmpty ? "ما قدرت أجهز الرد محليًا. جرّب سؤال أقصر." : result
    }
}

extension ModelChoice {
    func plan(_ raw:String,context:String)->[String]? {
        guard FileManager.default.fileExists(atPath:Self.url.path) else{return nil}
        let prompt="<|im_start|>system\nTranslate Arabic device tasks into one line. For conversation or questions output CHAT. Only these actions: OPEN:app name, DOWN, UP, HOME, BACK, WEB:search query, VIDEO:search query, READ:question about visible screen, TAP:label. Separate actions with |. OPEN first. READ WEB VIDEO must be last. Multiple TAP steps allowed only at the end. Examples: افتح الصور وانزل => OPEN:Photos|DOWN ; دور لي على سيارات بالنت => WEB:سيارات ; شو مكتوب بالشاشة => READ:لخص الشاشة. No explanations.<|im_end|>\n<|im_start|>user\nPrevious: "+String(context.suffix(110))+"\nTask: "+String(raw.prefix(220)).replacingOccurrences(of:"<|",with:"")+"<|im_end|>\n<|im_start|>assistant\n"
        var buffer=[CChar](repeating:0,count:1024)
        let n=dive_chat(Self.url.path,prompt,&buffer,1024)
        return DivePlan.validate(String(decoding:buffer.prefix(Int(n)).map{UInt8(bitPattern:$0)},as:UTF8.self))
    }
}
