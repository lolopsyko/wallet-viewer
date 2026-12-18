// Mon Wallet — app macOS native : lit les .pkpass d'un dossier et affiche la galerie (template.html) dans une WKWebView.
import Cocoa
import WebKit

let STYLES = ["boardingPass", "coupon", "eventTicket", "generic", "storeCard"]
let FIELD_GROUPS = ["headerFields", "primaryFields", "secondaryFields", "auxiliaryFields", "backFields"]
let LANGS = ["fr", "en"]
let fm = FileManager.default
let SCHEME = "wallet"
let HOME_URL = URL(string: "\(SCHEME)://app/index.html")!

// MARK: - Lecture des passes (portage de build.py)

let stringsRegex = try! NSRegularExpression(pattern: #""((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;"#)

func readStrings(_ url: URL) -> [String: String] {
    guard let data = try? Data(contentsOf: url) else { return [:] }
    let b = [UInt8](data.prefix(3))
    var text: String?
    if b.count >= 2, (b[0] == 0xFF && b[1] == 0xFE) || (b[0] == 0xFE && b[1] == 0xFF) {
        text = String(data: data, encoding: .utf16)
    } else {
        text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16LittleEndian)
    }
    guard var t = text else { return [:] }
    if t.hasPrefix("\u{FEFF}") { t.removeFirst() }
    var out: [String: String] = [:]
    let ns = t as NSString
    for m in stringsRegex.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
        out[ns.substring(with: m.range(at: 1))] = ns.substring(with: m.range(at: 2))
    }
    return out
}

func findImage(_ folder: URL, _ name: String) -> String? {
    var candidates: [String] = []
    for lang in LANGS { for s in ["@2x", "@3x", ""] { candidates.append("\(lang).lproj/\(name)\(s).png") } }
    for s in ["@2x", "@3x", ""] { candidates.append("\(name)\(s).png") }
    return candidates.first { fm.fileExists(atPath: folder.appendingPathComponent($0).path) }
}

let urlAllowed: CharacterSet = {
    var c = CharacterSet.alphanumerics
    c.insert(charactersIn: "-._~/@")
    return c
}()

func imageURL(_ folder: URL, _ rel: String) -> String {
    let p = "cards/\(folder.lastPathComponent)/\(rel)"
    return p.addingPercentEncoding(withAllowedCharacters: urlAllowed) ?? p
}

func loadPass(_ folder: URL) throws -> [String: Any] {
    let data = try Data(contentsOf: folder.appendingPathComponent("pass.json"))
    guard let d = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        throw NSError(domain: "wallet", code: 1, userInfo: [NSLocalizedDescriptionKey: "pass.json invalide"])
    }
    var strings: [String: String] = [:]
    for lang in LANGS.reversed() {
        strings.merge(readStrings(folder.appendingPathComponent("\(lang).lproj/pass.strings"))) { $1 }
    }
    func tr(_ v: Any?) -> Any {
        guard let v, !(v is NSNull) else { return "" }
        if let s = v as? String { return strings[s] ?? s }
        return v
    }
    func str(_ v: Any?) -> String? { (v as? String).flatMap { $0.isEmpty ? nil : $0 } }

    let style = STYLES.first { d[$0] != nil } ?? "generic"
    let body = d[style] as? [String: Any] ?? [:]
    var fields: [String: Any] = [:]
    for g in FIELD_GROUPS {
        fields[g] = (body[g] as? [[String: Any]] ?? []).map { ["label": tr($0["label"]), "value": tr($0["value"])] }
    }
    let bc = (d["barcode"] as? [String: Any]) ?? (d["barcodes"] as? [[String: Any]])?.first
    var img: [String: String] = [:]
    for n in ["logo", "icon", "strip", "background", "thumbnail", "footer"] {
        if let rel = findImage(folder, n) { img[n] = imageURL(folder, rel) }
    }
    return [
        "id": folder.lastPathComponent,
        "style": style,
        "transit": body["transitType"] ?? NSNull(),
        "org": tr(d["organizationName"]),
        "desc": tr(d["description"]),
        "logoText": tr(d["logoText"]),
        "date": str(d["relevantDate"]) ?? str(d["expirationDate"]) ?? "",
        "voided": (d["voided"] as? Bool) ?? false,
        "fg": d["foregroundColor"] ?? NSNull(),
        "bg": d["backgroundColor"] ?? NSNull(),
        "label": d["labelColor"] ?? NSNull(),
        "fields": fields,
        "barcode": bc.map { ["format": $0["format"] ?? NSNull(), "message": $0["message"] ?? NSNull(), "alt": $0["altText"] ?? NSNull()] } ?? NSNull(),
        "img": img,
    ]
}

func isPkpassDir(_ u: URL) -> Bool {
    var isDir: ObjCBool = false
    return u.pathExtension == "pkpass" && fm.fileExists(atPath: u.path, isDirectory: &isDir) && isDir.boolValue
}

/// Accepte un dossier « Passes », son sous-dossier « Cards », ou n'importe quel dossier contenant des .pkpass.
func resolveCardsDir(_ root: URL) -> URL? {
    for c in [root.appendingPathComponent("Cards"), root.appendingPathComponent("Passes/Cards"), root] {
        if let items = try? fm.contentsOfDirectory(at: c, includingPropertiesForKeys: nil), items.contains(where: isPkpassDir) {
            return c
        }
    }
    return nil
}

func loadAll(_ cardsDir: URL) -> [[String: Any]] {
    let folders = ((try? fm.contentsOfDirectory(at: cardsDir, includingPropertiesForKeys: nil)) ?? [])
        .filter(isPkpassDir).sorted { $0.lastPathComponent < $1.lastPathComponent }
    var out = [[String: Any]?](repeating: nil, count: folders.count)
    let lock = NSLock()
    DispatchQueue.concurrentPerform(iterations: folders.count) { i in
        do {
            let p = try loadPass(folders[i])
            lock.lock(); out[i] = p; lock.unlock()
        } catch {
            NSLog("ignoré %@: %@", folders[i].lastPathComponent, error.localizedDescription)
        }
    }
    return out.compactMap { $0 }
}

// MARK: - Serveur interne wallet://

final class SchemeHandler: NSObject, WKURLSchemeHandler {
    var html = Data()
    var cardsDir: URL?

    static let mimes = ["png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg", "gif": "image/gif",
                        "js": "text/javascript", "css": "text/css", "json": "application/json"]

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let path = url.path
        var data: Data?
        var mime = "application/octet-stream"
        if path == "/" || path == "/index.html" {
            data = html; mime = "text/html; charset=utf-8"
        } else if path == "/qrcode.min.js" {
            data = Bundle.main.url(forResource: "qrcode.min", withExtension: "js").flatMap { try? Data(contentsOf: $0) }
            mime = "text/javascript"
        } else if path.hasPrefix("/cards/"), let dir = cardsDir?.standardizedFileURL {
            let f = dir.appendingPathComponent(String(path.dropFirst("/cards/".count))).standardizedFileURL
            if f.path.hasPrefix(dir.path + "/") {
                data = try? Data(contentsOf: f)
                mime = Self.mimes[f.pathExtension.lowercased()] ?? mime
            }
        }
        guard let data else { task.didFailWithError(URLError(.fileDoesNotExist)); return }
        let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                   headerFields: ["Content-Type": mime, "Content-Length": "\(data.count)"])!
        task.didReceive(resp)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

// MARK: - Application

final class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    var window: NSWindow!
    var web: WKWebView!
    let scheme = SchemeHandler()
    let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ n: Notification) {
        buildMenu()
        let cfg = WKWebViewConfiguration()
        cfg.setURLSchemeHandler(scheme, forURLScheme: SCHEME)
        cfg.userContentController.add(self, name: "hidden")
        web = WKWebView(frame: .zero, configuration: cfg)
        web.navigationDelegate = self
        web.setValue(false, forKey: "drawsBackground")

        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: 820),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Mon Wallet"
        window.minSize = NSSize(width: 420, height: 400)
        window.contentView = web
        window.center()
        window.setFrameAutosaveName("MainWindow")
        window.makeKeyAndOrderFront(nil)

        if let root = initialRoot() { load(root) } else { chooseFolder(nil) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }

    func initialRoot() -> URL? {
        var candidates: [URL] = []
        if let saved = defaults.string(forKey: "folder") { candidates.append(URL(fileURLWithPath: saved)) }
        let besideApp = Bundle.main.bundleURL.deletingLastPathComponent()
        candidates += [besideApp.appendingPathComponent("Passes"), besideApp,
                       fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Passes")]
        return candidates.first { resolveCardsDir($0) != nil }
    }

    func load(_ root: URL) {
        guard let cards = resolveCardsDir(root) else {
            alert("Aucune carte trouvée", "Le dossier « \(root.path) » ne contient pas de fichiers .pkpass.")
            return
        }
        defaults.set(root.path, forKey: "folder")
        window.title = "Mon Wallet — chargement…"
        let hidden = defaults.stringArray(forKey: "hidden") ?? []
        DispatchQueue.global(qos: .userInitiated).async {
            let passes = loadAll(cards)
            let html = Self.render(passes: passes, hidden: hidden)
            DispatchQueue.main.async {
                self.scheme.cardsDir = cards
                self.scheme.html = html
                self.window.title = "Mon Wallet"
                self.window.representedURL = root
                self.web.load(URLRequest(url: HOME_URL))
            }
        }
    }

    static func render(passes: [[String: Any]], hidden: [String]) -> Data {
        guard let tURL = Bundle.main.url(forResource: "template", withExtension: "html"),
              var t = try? String(contentsOf: tURL, encoding: .utf8) else { return Data("template.html manquant".utf8) }
        // JSONSerialization échappe « / » en « \/ », donc aucun « </script> » ne peut sortir du bloc.
        let json = (try? JSONSerialization.data(withJSONObject: passes)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        let hid = (try? JSONSerialization.data(withJSONObject: hidden)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        if Bundle.main.url(forResource: "qrcode.min", withExtension: "js") != nil {
            t = t.replacingOccurrences(of: "https://cdnjs.cloudflare.com/ajax/libs/qrcode-generator/1.4.4/qrcode.min.js", with: "qrcode.min.js")
        }
        t = t.replacingOccurrences(of: "__DATA__", with: json)
        t = t.replacingOccurrences(of: "</head>", with: "<script>window.__HIDDEN__=\(hid);</script>\n</head>")
        return Data(t.utf8)
    }

    // Persistance des cartes masquées (appelé depuis le JS).
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        if m.name == "hidden", let ids = m.body as? [String] { defaults.set(ids, forKey: "hidden") }
    }

    func webView(_ w: WKWebView, decidePolicyFor a: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let u = a.request.url, u.scheme != SCHEME, u.scheme != "about" {
            NSWorkspace.shared.open(u); decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }

    // MARK: Actions

    @objc func chooseFolder(_ sender: Any?) {
        let p = NSOpenPanel()
        p.canChooseDirectories = true
        p.canChooseFiles = false
        p.message = "Choisissez le dossier « Passes » (ou « Cards ») contenant vos cartes .pkpass"
        p.prompt = "Ouvrir"
        if let saved = defaults.string(forKey: "folder") { p.directoryURL = URL(fileURLWithPath: saved) }
        p.beginSheetModal(for: window) { r in if r == .OK, let u = p.url { self.load(u) } }
    }

    @objc func reload(_ sender: Any?) {
        if let s = defaults.string(forKey: "folder") { load(URL(fileURLWithPath: s)) }
    }

    @objc func revealFolder(_ sender: Any?) {
        if let d = scheme.cardsDir { NSWorkspace.shared.activateFileViewerSelecting([d]) }
    }

    @objc func focusSearch(_ sender: Any?) {
        web.evaluateJavaScript("var q=document.getElementById('q'); q && (q.focus(), q.select());")
    }

    func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.addButton(withTitle: "Choisir un dossier…")
        a.addButton(withTitle: "Annuler")
        if a.runModal() == .alertFirstButtonReturn { chooseFolder(nil) }
    }

    func buildMenu() {
        let main = NSMenu()
        func sub(_ title: String, _ items: [NSMenuItem]) {
            let m = NSMenu(title: title)
            items.forEach(m.addItem)
            let it = NSMenuItem(); it.submenu = m; main.addItem(it)
        }
        func item(_ t: String, _ a: Selector?, _ k: String, _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: k); i.keyEquivalentModifierMask = mods; return i
        }
        sub("Mon Wallet", [
            item("À propos de Mon Wallet", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
            .separator(),
            item("Masquer Mon Wallet", #selector(NSApplication.hide(_:)), "h"),
            item("Masquer les autres", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option]),
            .separator(),
            item("Quitter Mon Wallet", #selector(NSApplication.terminate(_:)), "q"),
        ])
        sub("Fichier", [
            item("Ouvrir un dossier de cartes…", #selector(chooseFolder(_:)), "o"),
            item("Recharger", #selector(reload(_:)), "r"),
            item("Afficher dans le Finder", #selector(revealFolder(_:)), "r", [.command, .shift]),
            .separator(),
            item("Fermer", #selector(NSWindow.performClose(_:)), "w"),
        ])
        sub("Édition", [
            item("Couper", #selector(NSText.cut(_:)), "x"),
            item("Copier", #selector(NSText.copy(_:)), "c"),
            item("Coller", #selector(NSText.paste(_:)), "v"),
            item("Tout sélectionner", #selector(NSText.selectAll(_:)), "a"),
            .separator(),
            item("Rechercher", #selector(focusSearch(_:)), "f"),
        ])
        sub("Fenêtre", [
            item("Réduire", #selector(NSWindow.performMiniaturize(_:)), "m"),
            item("Zoom", #selector(NSWindow.performZoom(_:)), ""),
            item("Plein écran", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control]),
        ])
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.activate(ignoringOtherApps: true)
app.run()
