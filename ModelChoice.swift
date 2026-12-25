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
            Text("دايف ساعدني أغيّر إضاءة الشاشة. يقترح زرًا ظاهرًا واحدًا، وقد يخطئ. لا تُرسل صور الشاشة للنموذج عبر الشبكة.").font(.footnote)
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
