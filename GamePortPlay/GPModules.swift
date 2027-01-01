import SwiftUI
import UniformTypeIdentifiers

struct GPModules:View {
    @State private var pick=false
    @State private var busy=false
    @State private var reports=[GPInspect]()
    @State private var failures=[String]()
    var body:some View {
        List {
            Section("Chơi trong GamePort Play"){
                NavigationLink {StrikeGame()} label:{Label("Strike • Sút phạt",systemImage:"soccerball")}
                NavigationLink {CircuitGame()} label:{Label("Circuit • Bật đèn",systemImage:"lightbulb.max.fill")}
                Text("Hai game Swift tích hợp sẵn. Không cần cài thêm, bật JIT hoặc nhập P12 trong ứng dụng.").font(.footnote)
            }
            Section("Kiểm tra IPA trên iPhone"){
                Button("Chọn IPA từ Tệp",systemImage:"doc.text.magnifyingglass"){pick=true}.disabled(busy)
                if busy {ProgressView("Đang đọc gói…")}
                Text("Chỉ đọc cấu trúc tệp trên máy. Không cài, không chạy mã từ IPA. Kết quả không xác nhận chữ ký hoặc FPS.").font(.footnote)
                ForEach(Array(failures.enumerated()),id:\.offset){_,reason in Text(reason).foregroundStyle(.orange)}
            }
            ForEach(reports){item in
                Section(item.title){
                    Text(item.bundle).textSelection(.enabled)
                    LabeledContent("Tệp chính",value:item.executable)
                    Text(item.format)
                    LabeledContent("iOS tối thiểu",value:item.minimum)
                    LabeledContent("Framework và dylib",value:String(item.frameworks))
                    if item.web {
                        NavigationLink("Có index.html • Thử nhập Game HTML5"){WebArcade()}
                    }
                    Text("Không thể chạy tệp thực thi này trực tiếp bằng Ad Hoc trong GamePort Play. Cần mô-đun biên dịch cùng ứng dụng hoặc bản cài riêng.").font(.footnote)
                    if !item.links.isEmpty {Text("Liên kết cho bản cài riêng • "+item.links.joined(separator:", ")).font(.caption)}
                }
            }
        }
        .navigationTitle("Game native")
        .fileImporter(isPresented:$pick,allowedContentTypes:[.item],allowsMultipleSelection:true){result in
            guard case .success(let urls)=result else {return}
            busy=true;failures=[];reports=[]
            Task {
                defer {busy=false}
                for url in urls {
                    do {
                        let item=try await Task.detached(priority:.utility){try GPInspect.read(url)}.value
                        reports.append(item)
                    }catch {failures.append(url.lastPathComponent+" • "+error.localizedDescription)}
                }
            }
        }
    }
}

private struct StrikeGame:View {
    @AppStorage("gp.strike.record") private var record=0
    @State private var shots=0
    @State private var goals=0
    @State private var endpoint:CGPoint?
    @State private var keeper=0.5
    @State private var result="Chạm vào khung thành để sút"
    @State private var frozen=false
    var body:some View {
        VStack(spacing:14){
            HStack{Text("SÚT  "+String(shots)+"/10");Spacer();Text("Ghi bàn  "+String(goals));Spacer();Text("Kỷ lục  "+String(record))}.font(.caption.bold()).monospacedDigit()
            TimelineView(.animation(minimumInterval:1.0/60,paused:frozen || shots==10)){timeline in
                GeometryReader{geo in
                    let w=geo.size.width,h=geo.size.height
                    let pos:Double=frozen ? keeper : 0.5+0.37*sin(timeline.date.timeIntervalSinceReferenceDate*(2.3+Double(shots)*0.18))
                    ZStack{
                        LinearGradient(colors:[Color(red:0.03,green:0.1,blue:0.2),.teal,.green.opacity(0.52)],startPoint:.top,endPoint:.bottom)
                        ForEach(0..<8,id:\.self){i in
                            Rectangle().fill(.white.opacity(0.05)).frame(height:h/22).position(x:w/2,y:h*(0.41+CGFloat(i)*0.084))
                        }
                        Circle().stroke(.white.opacity(0.55),lineWidth:2).frame(width:w*0.67).position(x:w/2,y:h*0.87)
                        Rectangle().fill(.black.opacity(0.32)).overlay(Rectangle().stroke(.white,lineWidth:4)).frame(width:w*0.88,height:h*0.28).position(x:w/2,y:h*0.22)
                        ForEach(1..<11,id:\.self){i in
                            Rectangle().fill(.white.opacity(0.16)).frame(width:1,height:h*0.28).position(x:w*(0.06+0.08*CGFloat(i)),y:h*0.22)
                        }
                        Capsule().fill(.orange).frame(width:w*0.21,height:h*0.26).overlay(Image(systemName:"figure.handball").font(.largeTitle).foregroundStyle(.black)).position(x:w*CGFloat(pos),y:h*0.23)
                        Image(systemName:"soccerball").resizable().symbolRenderingMode(.palette).foregroundStyle(.black,.white).frame(width:frozen ? 23:49,height:frozen ? 23:49).position(endpoint ?? CGPoint(x:w/2,y:h*0.85)).animation(.easeOut(duration:0.24),value:endpoint)
                    }.clipShape(RoundedRectangle(cornerRadius:22)).contentShape(Rectangle())
                    .onTapGesture {pt in
                        guard shots<10,!frozen,pt.y<h*0.45 else {return}
                        keeper=pos;frozen=true;endpoint=pt;shots+=1
                        let x=pt.x/w,y=pt.y/h
                        if !(0.06...0.94).contains(x) || !(0.08...0.36).contains(y){result="Ra ngoài!"}
                        else if abs(Double(x)-pos)<0.13 {result="Thủ môn cản phá!"}
                        else {goals+=1;record=max(record,goals);result="Vào!"}
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.8){endpoint=nil;frozen=false}
                    }
                }
            }
            Text(shots==10 && !frozen ? "Kết quả  "+String(goals)+" / 10":result).font(.headline)
            Button("Chơi lại"){shots=0;goals=0;result="Chạm vào khung thành để sút"}.disabled(frozen)
        }.padding().navigationTitle("Strike").navigationBarTitleDisplayMode(.inline)
    }
}

private struct CircuitGame:View {
    @AppStorage("gp.circuit.level") private var level=1
    @State private var board=0
    @State private var moves=0
    func mask(_ index:Int)->Int {
        let r=index/4,c=index%4
        return (0..<16).reduce(0){acc,i in abs(i/4-r)+abs(i%4-c)<=1 ? acc | (1<<i):acc}
    }
    func reset(){
        board=0;moves=0
        for i in 0..<min(10,level+1){board ^= mask((level*7+i*5)%16)}
        if board==0 {board=mask(5)}
    }
    var body:some View {
        VStack(spacing:24){
            Text("MÀN "+String(level)+"   •   "+String(moves)+" LƯỢT").font(.headline.monospacedDigit())
            Text("Tắt hết đèn. Mỗi lần chạm đổi trạng thái ô đó và các ô kề cạnh.").multilineTextAlignment(.center)
            LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:9),count:4),spacing:9){
                ForEach(0..<16,id:\.self){i in
                    let lit=(board & (1<<i)) != 0
                    Button{
                        guard board != 0 else {return}
                        board ^= mask(i);moves+=1
                    } label:{
                        RoundedRectangle(cornerRadius:14).fill(lit ? mint:Color.indigo.opacity(0.25)).aspectRatio(1,contentMode:.fit)
                            .overlay(Image(systemName:lit ? "bolt.fill":"circle").foregroundStyle(lit ? Color.black:Color.gray))
                    }.accessibilityLabel("Ô "+String(i+1)+(lit ? " sáng":" tắt"))
                }
            }
            if board==0 {Button("Hoàn thành • Màn tiếp"){level+=1;reset()}.buttonStyle(.borderedProminent)}
            Button("Đặt lại màn"){reset()}
        }.padding(24).navigationTitle("Circuit").navigationBarTitleDisplayMode(.inline).onAppear{reset()}
    }
}
