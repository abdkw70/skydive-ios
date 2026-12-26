import Foundation
import SwiftUI
import UIKit

@MainActor final class DiveCloud: ObservableObject {
    @Published var host=""
    @Published var secret=""
    @Published var enabled=false
    static let shared=DiveCloud()
    struct Reply:Decodable {let step:String;let message:String}
    func suggest(_ goal:String,_ frame:CGImage,_ labels:[String]) async throws -> Reply {
        guard enabled,secret.count>=32,let url=URL(string:"https://"+host+"/native"),
              url.host==host,url.path=="/native",url.user==nil,url.password==nil,
              let image=UIImage(cgImage:frame).jpegData(compressionQuality:0.65),image.count<4300000 else{throw URLError(.badURL)}
        var request=URLRequest(url:url,timeoutInterval:30)
        request.httpMethod="POST"
        request.setValue("Bearer "+secret,forHTTPHeaderField:"Authorization")
        request.setValue("application/json",forHTTPHeaderField:"Content-Type")
        request.httpBody=try JSONSerialization.data(withJSONObject:["goal":goal,"image":image.base64EncodedString(),"labels":Array(labels.prefix(60))])
        let (data,response)=try await URLSession.shared.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode==200 else{throw URLError(.badServerResponse)}
        let reply=try JSONDecoder().decode(Reply.self,from:data)
        if reply.step.hasPrefix("TAP:") {
            let name=String(reply.step.dropFirst(4))
            guard !name.isEmpty,name.count<=60,labels.filter({$0==name}).count==1 else{throw URLError(.cannotParseResponse)}
        } else if !["UP","DOWN","HOME",""].contains(reply.step){throw URLError(.cannotParseResponse)}
        return reply
    }
}

struct DiveCloudPanel:View {
    @ObservedObject var config:DiveCloud
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        NavigationStack {
            Form {
                Section("إعدادات مؤقتة لهذه الجلسة") {
                    TextField("اسم المضيف فقط بدون https://",text:$config.host)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("NATIVE_TOKEN",text:$config.secret)
                    Toggle("تفعيل المساعدة السحابية",isOn:$config.enabled)
                    Text("عند قول «حلل الشاشة» مع طلبك، تُرسل لقطة واحدة والنص إلى خادمك وGemini. لا تستخدمها مع بيانات خاصة. قل «تأكيد» لتنفيذ الخطوة بعد مراجعتها.")
                    Button("مسح الاتصال",role:.destructive){config.enabled=false;config.secret="";config.host=""}
                }
            }.navigationTitle("Dive Cloud").toolbar {Button("تم"){dismiss()}}
        }
    }
}
