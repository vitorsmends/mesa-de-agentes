import AppKit
import WebKit
import PDFKit
import CryptoKit
import UniformTypeIdentifiers

final class App: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {
    typealias Fields = [String: Any]

    private var window: NSWindow!
    private var web: WKWebView!
    private var page: URL!
    private var documentURL: URL?
    private var documentVersion: Data?
    private let workspace = NSSplitViewController()
    private let pdfView = PDFView()
    private let pdfTitle = NSTextField(labelWithString: "PDF")
    private var pdfPane: NSSplitViewItem?
    private var compactRestore: (frame: NSRect, minimumSize: NSSize, pdfVisible: Bool, pdfDivider: CGFloat)?
    private var displayedPDF: URL?
    private var pdfURL: URL?
    private lazy var buildFolder = files.temporaryDirectory.appendingPathComponent("mesa-latex-" + UUID().uuidString)
    private var jobs: [String: Process] = [:]
    private let files = FileManager.default
    private let home = FileManager.default.homeDirectoryForCurrentUser
    private var storage: URL {
        files.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Mesa de Agentes/chats.json")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(self, name: "mesa")
        web = WKWebView(frame: .zero, configuration: configuration)
        web.navigationDelegate = self
        page = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "Web")!
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1050, height: 720),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Mesa de Agentes"
        window.minSize = NSSize(width: 660, height: 520)
        configureWorkspace()
        window.center()
        window.makeKeyAndOrderFront(nil)

        let menu = NSMenu()
        let app = NSMenuItem()
        app.submenu = NSMenu()
        app.submenu?.addItem(withTitle: "Encerrar Mesa de Agentes", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(app)
        let edit = NSMenuItem()
        edit.submenu = NSMenu(title: "Editar")
        for (title, action, key) in [("Desfazer", "undo:", "z"), ("Recortar", "cut:", "x"), ("Copiar", "copy:", "c"), ("Colar", "paste:", "v"), ("Selecionar tudo", "selectAll:", "a")] {
            edit.submenu?.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        menu.addItem(edit)
        NSApp.mainMenu = menu
        NSApp.activate(ignoringOtherApps: true)
        web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        for job in jobs.values where job.isRunning { job.interrupt() }
        try? files.removeItem(at: buildFolder)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(action.request.url == page ? .allow : .cancel)
    }

    private func emit(_ data: Fields) {
        web.callAsyncJavaScript("window.receive(payload)", arguments: ["payload": data], in: nil, in: .page, completionHandler: nil)
    }

    private var searchPath: String {
        let paths = [home.appendingPathComponent(".local/bin").path,
                     "/opt/homebrew/bin", "/usr/local/bin", "/Library/TeX/texbin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]
        return (paths + [ProcessInfo.processInfo.environment["PATH"] ?? ""]).joined(separator: ":")
    }

    private func executable(_ name: String) -> URL? {
        searchPath.split(separator: ":").map { URL(fileURLWithPath: String($0)).appendingPathComponent(name) }
            .first { files.isExecutableFile(atPath: $0.path) }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, web.url == page,
              let data = message.body as? Fields, let action = data["action"] as? String else { return }
        switch action {
        case "load":
            let saved = (try? JSONSerialization.jsonObject(with: Data(contentsOf: storage))) as? [Fields] ?? []
            let codexHome = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
                ?? home.appendingPathComponent(".codex")
            let cache = (try? JSONSerialization.jsonObject(with: Data(contentsOf: codexHome.appendingPathComponent("models_cache.json")))) as? Fields
            let cachedModels = (cache?["models"] as? [Fields] ?? []).filter { $0["visibility"] as? String == "list" }
                .compactMap { $0["slug"] as? String }
            emit(["kind": "load", "chats": saved, "device": Host.current().localizedName ?? "Este Mac",
                  "codexModels": cachedModels, "installed": ["codex": executable("codex") != nil, "agy": executable("agy") != nil]])
        case "save":
            if let chats = data["chats"] as? [Fields] {
                do {
                    try files.createDirectory(at: storage.deletingLastPathComponent(), withIntermediateDirectories: true,
                                              attributes: [.posixPermissions: 0o700])
                    try JSONSerialization.data(withJSONObject: chats).write(to: storage, options: .atomic)
                } catch { emit(["kind": "notice", "text": "Não foi possível salvar os chats: \(error.localizedDescription)"]) }
            }
        case "folder":
            let panel = NSOpenPanel()
            panel.canChooseDirectories = true
            panel.canChooseFiles = false
            panel.prompt = "Selecionar pasta"
            if let current = data["path"] as? String, !current.isEmpty {
                panel.directoryURL = URL(fileURLWithPath: current)
            }
            panel.beginSheetModal(for: window) { response in
                if response == .OK, let url = panel.url {
                    self.emit(["kind": "folder", "path": url.path, "id": data["id"] as? String ?? ""])
                }
            }
        case "openTex":
            let panel = NSOpenPanel()
            if let folder = data["path"] as? String, !folder.isEmpty { panel.directoryURL = URL(fileURLWithPath: folder) }
            panel.allowedContentTypes = [UTType(filenameExtension: "tex") ?? .plainText]
            panel.beginSheetModal(for: window) { response in
                if response == .OK, let url = panel.url { self.readDocument(url) }
            }
        case "reloadTex":
            if let url = documentURL { readDocument(url) }
        case "saveTex", "compileTex":
            if let content = data["content"] as? String { saveDocument(content, compile: action == "compileTex") }
        case "compact":
            setCompact(data["enabled"] as? Bool == true)
        case "showPDF":
            if let url = pdfURL ?? documentURL?.deletingPathExtension().appendingPathExtension("pdf") { showPDF(url) }
        case "stop":
            if let id = data["id"] as? String, let job = jobs[id], job.isRunning {
                job.interrupt()
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if job.isRunning { job.terminate() }
                }
            }
        case "run", "usage", "models":
            guard let id = data["id"] as? String, jobs[id] == nil,
                  let tool = data["tool"] as? String, ["agy", "codex"].contains(tool) else { return }
            guard let binary = executable(tool) else {
                emit(["kind": "failure", "id": id, "text": "CLI \(tool) não encontrada no PATH deste Mac."])
                return
            }
            var args: [String]
            var input: String?
            var directory = home
            if action == "run" {
                guard let prompt = data["prompt"] as? String,
                      !prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      let path = data["path"] as? String else { return }
                var isDirectory: ObjCBool = false
                guard files.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
                    emit(["kind": "failure", "id": id, "text": "Selecione uma pasta existente."])
                    return
                }
                directory = URL(fileURLWithPath: path, isDirectory: true)
                let session = data["session"] as? String ?? ""
                let model = data["model"] as? String ?? ""
                if tool == "codex" {
                    args = ["exec"] + (session.isEmpty ? [] : ["resume"]) +
                        ["--json", "--skip-git-repo-check", "--dangerously-bypass-approvals-and-sandbox"]
                    if !model.isEmpty { args.append("--model=" + model) }
                    if !session.isEmpty { args.append(session) }
                    args.append("-")
                    input = prompt
                } else {
                    args = ["--output-format=stream-json", "--dangerously-skip-permissions",
                            "--disable-slash-commands", "--print=" + prompt]
                    if !model.isEmpty { args.append("--model=" + model) }
                    if !session.isEmpty { args.append("--conversation=" + session) }
                }
            } else if tool == "agy" {
                args = [action]
            } else {
                args = ["app-server", "--listen", "stdio://"]
                let method = action == "usage" ? "account/rateLimits/read" : "model/list"
                let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
                input = """
                {"id":1,"method":"initialize","params":{"clientInfo":{"name":"mesa_de_agentes","title":"Mesa de Agentes","version":"\(version)"}}}
                {"method":"initialized"}
                {"id":2,"method":"\(method)","params":{}}

                """
            }
            start(id: id, binary: binary, args: args, input: input, directory: directory,
                  rpc: action != "run" && tool == "codex", timeout: action != "run")
        default:
            break
        }
    }

    private func documentStatus(_ text: String) {
        emit(["kind": "texStatus", "text": text])
    }

    private func readDocument(_ url: URL) {
        do {
            let bytes = try Data(contentsOf: url)
            guard let source = String(data: bytes, encoding: .utf8) else {
                documentStatus("Este editor abre arquivos LaTeX em UTF-8.")
                return
            }
            if documentURL != url {
                pdfURL = nil
                displayedPDF = nil
                pdfView.document = nil
                pdfTitle.stringValue = "Compile para visualizar o PDF"
            }
            documentURL = url
            documentVersion = bytes
            emit(["kind": "texOpened", "name": url.lastPathComponent, "path": url.path,
                  "directory": url.deletingLastPathComponent().path, "source": source])
        } catch { documentStatus(error.localizedDescription) }
    }

    private func saveDocument(_ source: String, compile: Bool) {
        guard let url = documentURL, jobs["latex"] == nil else { return }
        do {
            guard try Data(contentsOf: url) == documentVersion else {
                documentStatus("O arquivo mudou no disco. Faça uma cópia do texto do editor, se necessário, e clique em Recarregar.")
                return
            }
            let bytes = Data(source.utf8)
            if bytes != documentVersion { try bytes.write(to: url, options: .atomic) }
            documentVersion = bytes
            emit(["kind": "texSaved"])
            if !compile {
                documentStatus("Arquivo salvo.")
                return
            }
            guard let tool = executable("latexmk") else {
                documentStatus("latexmk não encontrado. Instale uma distribuição TeX, como MacTeX, para compilar.")
                return
            }
            // Separate build directory per source root, preserving auxiliary files for subsequent builds.
            let project = buildFolder.appendingPathComponent(SHA256.hash(data: Data(url.path.utf8)).map { String(format: "%02x", $0) }.joined())
            try files.createDirectory(at: project, withIntermediateDirectories: true)
            let output = project.appendingPathComponent(url.deletingPathExtension().lastPathComponent).appendingPathExtension("pdf")
            emit(["kind": "texCompiling"])
            start(id: "latex", binary: tool,
                  args: ["-pdf", "-interaction=nonstopmode", "-halt-on-error", "-file-line-error",
                         "-latexoption=-no-shell-escape", "-outdir=" + project.path, "./" + url.lastPathComponent],
                  input: nil, directory: url.deletingLastPathComponent(), rpc: false, timeout: false, pdf: output)
        } catch { documentStatus(error.localizedDescription) }
    }

    private func configureWorkspace() {
        workspace.splitView.isVertical = true
        workspace.splitView.dividerStyle = .thin
        let main = NSViewController()
        main.view = web
        let item = NSSplitViewItem(viewController: main)
        item.minimumThickness = 540
        workspace.addSplitViewItem(item)
        window.contentViewController = workspace
    }

    private func makePDFPane() -> NSSplitViewItem {
        let controller = NSViewController()
        let panel = NSView()
        panel.appearance = NSAppearance(named: .aqua)
        panel.wantsLayer = true
        panel.layer?.backgroundColor = NSColor(srgbRed: 0.97, green: 0.96, blue: 0.99, alpha: 1).cgColor
        controller.view = panel

        pdfView.autoScales = true
        pdfView.displayMode = .singlePageContinuous
        pdfView.translatesAutoresizingMaskIntoConstraints = false
        pdfTitle.lineBreakMode = .byTruncatingMiddle
        pdfTitle.font = .systemFont(ofSize: 12, weight: .semibold)
        pdfTitle.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let zoomOut = NSButton(title: "−", target: pdfView, action: #selector(PDFView.zoomOut(_:)))
        zoomOut.setAccessibilityLabel("Diminuir zoom")
        let zoomIn = NSButton(title: "+", target: pdfView, action: #selector(PDFView.zoomIn(_:)))
        zoomIn.setAccessibilityLabel("Aumentar zoom")
        let close = NSButton(title: "Ocultar", target: self, action: #selector(hidePDF))
        for button in [zoomOut, zoomIn, close] {
            button.bezelStyle = .rounded
            button.setContentHuggingPriority(.required, for: .horizontal)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        let header = NSStackView(views: [pdfTitle, zoomOut, zoomIn, close])
        header.orientation = .horizontal
        header.distribution = .fill
        header.spacing = 8
        header.translatesAutoresizingMaskIntoConstraints = false
        panel.addSubview(header)
        panel.addSubview(pdfView)
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: panel.topAnchor, constant: 7),
            header.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: 10),
            header.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -8),
            pdfView.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 6),
            pdfView.leadingAnchor.constraint(equalTo: panel.leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: panel.trailingAnchor),
            pdfView.bottomAnchor.constraint(equalTo: panel.bottomAnchor),
        ])
        let pane = NSSplitViewItem(viewController: controller)
        pane.minimumThickness = 285
        pane.preferredThicknessFraction = 0.34
        pane.canCollapse = true
        return pane
    }

    @objc private func hidePDF() {
        pdfPane?.isCollapsed = true
        window.minSize = NSSize(width: 660, height: 520)
    }

    private func setCompact(_ enabled: Bool) {
        if enabled {
            guard compactRestore == nil, !window.styleMask.contains(.fullScreen) else {
                emit(["kind": "compact", "enabled": compactRestore != nil])
                return
            }
            let pdfVisible = pdfPane?.isCollapsed == false
            let divider = workspace.splitView.arrangedSubviews.first?.frame.width ?? 0
            compactRestore = (window.frame, window.minSize, pdfVisible, divider)
            pdfPane?.isCollapsed = true
            workspace.splitViewItems[0].minimumThickness = 300
            window.minSize = NSSize(width: 320, height: 240)
            window.level = .floating
            let screen = window.screen?.visibleFrame ?? window.frame
            let width = min(396, screen.width)
            let height = min(350, screen.height)
            window.setFrame(NSRect(x: screen.maxX - width - 12, y: screen.maxY - height - 12,
                                   width: width, height: height), display: true)
        } else if let restore = compactRestore {
            compactRestore = nil
            window.level = .normal
            workspace.splitViewItems[0].minimumThickness = 540
            window.minSize = restore.minimumSize
            window.setFrame(restore.frame, display: true)
            if restore.pdfVisible {
                pdfPane?.isCollapsed = false
                workspace.view.layoutSubtreeIfNeeded()
                workspace.splitView.setPosition(restore.pdfDivider, ofDividerAt: 0)
            }
        }
        emit(["kind": "compact", "enabled": compactRestore != nil])
    }

    private func showPDF(_ url: URL) {
        guard let document = PDFDocument(url: url), document.pageCount > 0 else {
            documentStatus("PDF indisponível. Compile o documento primeiro.")
            return
        }
        let oldPage = displayedPDF == url
            ? (pdfView.currentPage.flatMap { pdfView.document?.index(for: $0) } ?? 0)
            : 0
        displayedPDF = url
        pdfView.document = document
        pdfTitle.stringValue = url.lastPathComponent

        // Recompilation updates the existing pane without resizing it.
        if let pdfPane, !pdfPane.isCollapsed {
            revealPage(oldPage, in: document)
            return
        }
        let bounds = window.screen?.visibleFrame ?? window.frame
        window.minSize = NSSize(width: 825, height: 520)
        if window.frame.width < min(1230, bounds.width) {
            var frame = window.frame
            frame.size.width = min(1230, bounds.width)
            frame.origin.x = max(bounds.minX, min(frame.minX, bounds.maxX - frame.width))
            window.setFrame(frame, display: true)
        }
        if let pdfPane {
            pdfPane.isCollapsed = false
        } else {
            let pane = makePDFPane()
            workspace.addSplitViewItem(pane)
            pdfPane = pane
        }
        workspace.view.layoutSubtreeIfNeeded()
        let width = workspace.splitView.bounds.width
        workspace.splitView.setPosition(width - max(285, width * 0.34), ofDividerAt: 0)
        workspace.view.layoutSubtreeIfNeeded()
        revealPage(oldPage, in: document)
    }

    private func revealPage(_ index: Int, in document: PDFDocument) {
        guard let page = document.page(at: min(index, document.pageCount - 1)) else { return }
        let bounds = page.bounds(for: pdfView.displayBox)
        pdfView.go(to: PDFDestination(page: page, at: NSPoint(x: bounds.minX, y: bounds.maxY)))
        // PDFKit's default first-page layout is deferred until the pane is visible.
        DispatchQueue.main.async {
            guard self.pdfView.document === document else { return }
            self.pdfView.go(to: PDFDestination(page: page, at: NSPoint(x: bounds.minX, y: bounds.maxY)))
        }
    }

    private func start(id: String, binary: URL, args: [String], input: String?, directory: URL, rpc: Bool, timeout: Bool, pdf: URL? = nil) {
        let process = Process()
        process.executableURL = binary
        process.arguments = args
        process.currentDirectoryURL = directory
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = searchPath
        environment["NO_COLOR"] = "1"
        process.environment = environment
        let output = Pipe()
        let stdin = Pipe()
        process.standardOutput = output
        process.standardError = output
        process.standardInput = stdin
        do { try process.run() } catch {
            if id == "latex" { emit(["kind": "texDone", "code": 1, "text": error.localizedDescription]) }
            else { emit(["kind": "failure", "id": id, "text": error.localizedDescription]) }
            return
        }
        jobs[id] = process
        DispatchQueue.global(qos: .userInitiated).async {
            if let input { try? stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8)) }
            if !rpc { try? stdin.fileHandleForWriting.close() }
        }
        if timeout {
            DispatchQueue.main.asyncAfter(deadline: .now() + 20) {
                if process.isRunning { process.terminate() }
            }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            var pending = Data()
            let reader = output.fileHandleForReading
            func deliver(_ line: Data) {
                let string = String(decoding: line, as: UTF8.self)
                DispatchQueue.main.async {
                    self.emit(id == "latex" ? ["kind": "texLine", "line": string] : ["kind": "line", "id": id, "line": string])
                }
                if rpc, let object = (try? JSONSerialization.jsonObject(with: line)) as? Fields,
                   object["id"] as? Int == 2 {
                    try? stdin.fileHandleForWriting.close()
                }
            }
            while true {
                let bytes = reader.availableData
                if bytes.isEmpty { break }
                pending.append(bytes)
                while let end = pending.firstIndex(of: 10) {
                    deliver(Data(pending[..<end]))
                    pending.removeSubrange(...end)
                }
            }
            if !pending.isEmpty { deliver(pending) }
            process.waitUntilExit()
            DispatchQueue.main.async {
                self.jobs.removeValue(forKey: id)
                if let pdf {
                    let status = process.terminationStatus
                    self.emit(["kind": "texDone", "code": status])
                    if status == 0 {
                        self.pdfURL = pdf
                        if self.compactRestore == nil { self.showPDF(pdf) }
                    }
                } else {
                    self.emit(["kind": "done", "id": id, "code": process.terminationStatus])
                }
            }
        }
    }
}

let app = NSApplication.shared
let delegate = App()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
