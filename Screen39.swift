import Foundation
import CoreGraphics
import Vision

enum Screen39 {
    static func shutter(_ image:CGImage)->CGPoint? {
        let width=240, height=Int((240*Double(image.height)/Double(image.width)).rounded())
        guard (315...610).contains(height) else{return nil}
        var pixels=[UInt8](repeating:0,count:width*height)
        let drew=pixels.withUnsafeMutableBytes{ bytes->Bool in
            guard let c=CGContext(data:bytes.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0) else{return false}
            c.interpolationQuality = .medium
            c.draw(image,in:CGRect(x:0,y:0,width:width,height:height))
            return true
        }
        guard drew else{return nil}
        let rays=(0..<32).map{Double($0)*Double.pi/16}.map{(cos($0),sin($0))}
        var best=20,center=0
        for y in stride(from:Int(Double(height)*0.63),to:Int(Double(height)*0.86),by:2){
            func white(_ r:Int)->Int {
                var count=0
                for (u,v) in rays {
                    let x=120+Int((Double(r)*u).rounded()),row=y+Int((Double(r)*v).rounded())
                    if pixels[row*width+x]>210 {count+=1}
                }
                return count
            }
            for r in 18...31 {
                let bright=white(r)
                if bright<28 {continue}
                let score=bright-max(white(r-5),white(r+5))
                if score>best {best=score;center=y}
            }
        }
        return center==0 ? nil:CGPoint(x:0.5,y:Double(center)/Double(height))
    }
    static func point(_ action:String,_ image:CGImage)->CGPoint? {
        if action=="SHUTTER"{return shutter(image)}
        let hits=LocalVision.read(image).filter{$0.2>=0.55 && $0.1.y>0.075 && $0.1.y<0.93}
        if action=="FIELD" {
            let names=["بحث","البحث","ابحث","search","search here","ابحث هنا","search mail","البحث في البريد","search youtube","البحث في يوتيوب"]
            let found=hits.filter{names.contains(LocalGrammar.key($0.0).trimmingCharacters(in:.punctuationCharacters))}
            return found.count==1 ? found[0].1:nil
        }
        let mail=action.hasPrefix("MAIL:")
        let n=Int(action.suffix(1)) ?? 0
        guard n>0 else{return nil}
        let text=hits.map{LocalGrammar.key($0.0)}
        let inbox=text.contains{$0.contains("الوارد") || $0.contains("inbox") || $0.contains("primary") || $0=="الاساسيه"}
        if mail && !inbox{return nil}
        var rows=[CGPoint]()
        for (word,p,_) in hits.sorted(by:{$0.1.y<$1.1.y}) {
            let t=LocalGrammar.key(word)
            guard p.y>0.15,p.y<0.90,(p.x<0.29 || p.x>0.71),
                  t.range(of:#"^\d{1,2}:\d{2}(:\d{2})?\s*(ص|م|am|pm)?$"#,options:.regularExpression) != nil else{continue}
            if mail {
                guard hits.contains(where:{abs($0.1.y-p.y)<0.019 && abs($0.1.x-p.x)>0.2 && $0.0.count>2}) else{continue}
                rows.append(CGPoint(x:0.5,y:p.y+0.018))
            } else {
                guard !t.contains("ص"),!t.contains("م"),!t.contains("am"),!t.contains("pm"),p.y>0.23,
                      !hits.contains(where:{abs($0.1.y-p.y)<0.095 && ["اعلان","sponsored","ad","install","تنزيل"].contains(LocalGrammar.key($0.0))}) else{continue}
                rows.append(CGPoint(x:0.5,y:p.y-0.045))
            }
        }
        return rows.count>=n ? rows[n-1]:nil
    }
    static func context(_ image:CGImage)->String? {
        let labels=LocalVision.labels(image).map(LocalGrammar.key)
        if labels.contains(where:{$0.contains("الاشتراكات") || $0=="subscriptions" || $0=="shorts" || $0.contains("search youtube")}) {return "YouTube"}
        if labels.contains(where:{$0.contains("google maps") || $0=="googlemaps" || $0.contains("خرائط google")}) || (labels.contains("استكشاف") && labels.contains("محفوظاتك")){return "Google Maps"}
        if labels.contains(where:{$0.contains("البريد الوارد") || $0=="inbox"}) && labels.contains(where:{$0=="انشاء" || $0=="compose"}) {return "Gmail"}
        return nil
    }
    static func focusedSearch(_ image:CGImage)->Bool{
        let items=LocalVision.read(image)
        let field=items.contains { line in
            let k=LocalGrammar.key(line.0)
            return (k.hasPrefix("بحث") || k.hasPrefix("ابحث") || k.hasPrefix("search") || k.hasPrefix("البحث")) && line.1.y<0.4
        }
        let keyboard=items.contains{$0.1.y>0.69 && ["123","١٢٣","search","بحث","space","مسافه"].contains(LocalGrammar.key($0.0))}
        return field && keyboard
    }
}
