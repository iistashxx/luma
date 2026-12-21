import SwiftUI
import WebKit
import Combine

@main
struct LumaApp: App {
    var body: some Scene {
        WindowGroup { Home() }
    }
}

@MainActor
final class Store: NSObject, ObservableObject, WKNavigationDelegate, WKScriptMessageHandler {
    static let defaultServer = "luma-messenger.duckdns.org"
    private static let serverKey = "chat.luma.dns.server"
    @Published var host = Store.defaultServer
    @Published var address: URL?
    @Published var error = ""
    @Published var visible = false
    @Published var dark = false
    @Published var selected = "chats"
    @Published var loading = false
    weak var web: WKWebView?
    init(defaults: UserDefaults) {
        super.init()
        if let saved = defaults.string(forKey: Self.serverKey), !saved.isEmpty {
            host = saved
        }
        connect()
    }
    func connect() {
        var h = host.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if h.hasPrefix("https://") { h.removeFirst(8) }
        while h.hasSuffix("/") { h.removeLast() }
        guard h.range(of: #"^[a-z0-9][a-z0-9.-]*\.[a-z0-9-]+(:[0-9]{1,5})?$"#,options: .regularExpression) != nil,
              !h.contains(".."), let url = URL(string: "https://\(h)/"), url.host != nil else {
            error = "Укажи адрес без путей и паролей"
            return
        }
        error = ""
        host = h
        loading = true
        visible = false
        address = url
    }
    func reset(_ text: String = "") {
        web?.stopLoading()
        web = nil
        address = nil
        loading = false
        visible = false
        error = text
        UserDefaults.standard.removeObject(forKey: Self.serverKey)
    }
    func choose(_ key: String) {
        web?.evaluateJavaScript("window.lumaSelect('\(key)')")
    }
    func userContentController(_ controller: WKUserContentController, didReceive m: WKScriptMessage) {
        guard m.frameInfo.isMainFrame, m.webView === web, let info = m.body as? [String:Any] else { return }
        if info["settings"] as? Bool == true { reset(); return }
        visible = info["visible"] as? Bool ?? false
        dark = info["dark"] as? Bool ?? false
        selected = info["section"] as? String ?? "chats"
    }
    func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let u = action.request.url, let hostURL = address, u.scheme == "https",
            u.host == hostURL.host, u.port == hostURL.port, action.targetFrame?.isMainFrame == true else {
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }
    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
        view.evaluateJavaScript("typeof window.lumaSelect === 'function'") { [weak self,weak view] result,_ in
            guard let self, let view, view === self.web else { return }
            if result as? Bool == true {
                self.loading = false
                UserDefaults.standard.set(self.host, forKey: Store.serverKey)
            } else { self.reset("На этом адресе не найден сервер Luma") }
        }
    }
    func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if view === web && (error as NSError).code != NSURLErrorCancelled { reset("Не удалось подключиться. Проверь адрес и HTTPS.") }
    }
    func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if view === web && (error as NSError).code != NSURLErrorCancelled { reset("Соединение прервано. Попробуй ещё раз.") }
    }
    func webViewWebContentProcessDidTerminate(_ view: WKWebView) { view.reload() }
}
struct Client: UIViewRepresentable {
    let store: Store
    let address: URL
    func makeUIView(context: Context) -> WKWebView {
        let c = WKWebViewConfiguration()
        c.userContentController.add(store,name:"luma")
        c.allowsInlineMediaPlayback = true
        c.mediaTypesRequiringUserActionForPlayback = []
        let w = WKWebView(frame:.zero,configuration:c)
        store.web = w
        w.navigationDelegate = store
        w.scrollView.contentInsetAdjustmentBehavior = .never
        w.load(URLRequest(url:address,timeoutInterval:22))
        return w
    }
    func updateUIView(_ uiView: WKWebView,context: Context) {}
    static func dismantleUIView(_ uiView: WKWebView,coordinator: ()) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName:"luma")
        uiView.navigationDelegate = nil
    }
}
struct Destination: Identifiable {
    let id: String
    let name: String
    let icon: String
}
struct Home: View {
    @StateObject private var store = Store(defaults: .standard)
    let tabs = [Destination(id:"chats",name:"Чаты",icon:"bubble.left.and.bubble.right.fill"),
                Destination(id:"channel",name:"Каналы",icon:"megaphone.fill"),
                Destination(id:"contacts",name:"Контакты",icon:"person.2.fill"),
                Destination(id:"phone",name:"Звонки",icon:"phone.fill"),
                Destination(id:"user",name:"Профиль",icon:"person.crop.circle.fill")]
    var body: some View {
        ZStack(alignment:.bottom) {
            if let url = store.address {
                Client(store:store,address:url).id(url)
                if store.loading {
                    ProgressView("Подключаемся к Luma…")
                        .padding(22).glassEffect(.regular, in: RoundedRectangle(cornerRadius: 26))
                        .frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
                }
                if store.visible { dock.transition(.move(edge:.bottom).combined(with:.opacity)) }
            } else { connection }
        }
        .animation(.smooth(duration:0.23),value:store.visible)
        .preferredColorScheme(store.address == nil ? nil : (store.dark ? .dark : .light))
    }
    var dock: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing:0) {
                ForEach(tabs) { item in
                    let active = (store.selected == "channels" ? "channel" : store.selected) == item.id
                    Button { store.choose(item.id) } label: {
                        VStack(spacing:4) {
                            Image(systemName:item.icon).font(.system(size:19,weight:.medium))
                            Text(item.name).font(.system(size:10,weight:.medium)).lineLimit(1).minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth:.infinity,minHeight:52)
                        .foregroundStyle(active ? Color.accentColor : Color.primary)
                        .background(active ? Color.accentColor.opacity(0.13) : Color.clear,in:Capsule())
                        .contentShape(Capsule())
                    }.buttonStyle(.plain)
                }
            }
            .padding(5)
            .glassEffect(.regular.interactive(),in:Capsule())
        }
        .padding(.horizontal,12).padding(.bottom,6)
    }
    var connection: some View {
        ZStack {
            LinearGradient(colors:[Color.purple.opacity(0.23),Color.indigo.opacity(0.06),Color.mint.opacity(0.16)],startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea()
            ScrollView {
                VStack(spacing:20) {
                    Image(systemName:"bubble.left.fill").font(.system(size:52)).foregroundStyle(.indigo).frame(width:96,height:96).glassEffect(.regular,in:Circle())
                    Text("Luma").font(.largeTitle.bold())
                    Text("Введи адрес своего сервера Luma").foregroundStyle(.secondary)
                    TextField(Store.defaultServer,text:$store.host).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().padding(18).glassEffect(.regular,in:Capsule()).onSubmit { store.connect() }
                    Button { store.connect() } label: {
                        Text("Подключиться").font(.headline).frame(maxWidth:.infinity)
                    }.buttonStyle(.glassProminent).tint(.indigo).controlSize(.large)
                    if store.host != Store.defaultServer {
                        Button("Вернуться на сервер Luma") { store.host = Store.defaultServer; store.connect() }
                    }
                    if !store.error.isEmpty { Text(store.error).foregroundStyle(.red) }
                }.padding(.horizontal,26).padding(.top,82).multilineTextAlignment(.center)
            }
        }
    }
}