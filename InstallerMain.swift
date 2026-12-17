import AppKit

final class Installer: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var window: NSWindow!
    private let heading = NSTextField(labelWithString: "Instalar Mesa de Agentes")
    private let detail = NSTextField(wrappingLabelWithString: "O instalador configura Codex e Antigravity e cria atalhos na Mesa e no Dock. Os agentes executam com permissão total.")
    private let progress = NSProgressIndicator()
    private let logs = NSButton(title: "Abrir registro", target: nil, action: nil)
    private let primary = NSButton(title: "Instalar", target: nil, action: nil)
    private var running = false
    private var installed = false

    private var home: URL { FileManager.default.homeDirectoryForCurrentUser }
    private var logURL: URL { home.appendingPathComponent("Library/Logs/Mesa de Agentes - Instalacao.log") }
    private var appURL: URL { home.appendingPathComponent("Applications/Mesa de Agentes.app") }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 220),
                          styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.title = "Instalador da Mesa de Agentes"
        window.delegate = self
        heading.font = .systemFont(ofSize: 22, weight: .semibold)
        detail.font = .systemFont(ofSize: 13)
        detail.maximumNumberOfLines = 4
        detail.lineBreakMode = .byWordWrapping
        progress.style = .bar
        progress.isIndeterminate = false
        progress.minValue = 0
        progress.maxValue = 6
        progress.setAccessibilityLabel("Progresso da instalação")
        logs.target = self
        logs.action = #selector(openLog)
        logs.isEnabled = FileManager.default.fileExists(atPath: logURL.path)
        primary.target = self
        primary.action = #selector(installOrOpen)
        primary.keyEquivalent = "\r"
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let footer = NSStackView(views: [logs, spacer, primary])
        footer.spacing = 10
        let stack = NSStackView(views: [heading, detail, progress, footer])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        let contents = NSView()
        window.contentView = contents
        contents.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: contents.topAnchor, constant: 22),
            stack.leadingAnchor.constraint(equalTo: contents.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: contents.trailingAnchor, constant: -22),
            detail.widthAnchor.constraint(equalTo: stack.widthAnchor),
            progress.widthAnchor.constraint(equalTo: stack.widthAnchor),
            footer.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if running { NSSound.beep() }
        return !running
    }

    @objc private func openLog() { NSWorkspace.shared.open(logURL) }

    @objc private func installOrOpen() {
        if installed {
            NSWorkspace.shared.openApplication(at: appURL, configuration: NSWorkspace.OpenConfiguration()) { _, error in
                DispatchQueue.main.async {
                    if let error { self.detail.stringValue = error.localizedDescription }
                    else { NSApp.terminate(nil) }
                }
            }
            return
        }
        guard !running, let script = Bundle.main.url(forResource: "Installer", withExtension: "sh") else { return }
        running = true
        heading.stringValue = "Instalando"
        detail.stringValue = "Preparando a instalação…"
        progress.doubleValue = 0
        primary.isEnabled = false

        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = output
        do { try process.run() } catch {
            finish(success: false, loginPending: false, error: error.localizedDescription)
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            var pending = Data()
            var loginPending = false
            let reader = output.fileHandleForReading
            while true {
                let data = reader.availableData
                if data.isEmpty { break }
                pending.append(data)
                while let end = pending.firstIndex(of: 10) {
                    let line = String(decoding: pending[..<end], as: UTF8.self)
                    pending.removeSubrange(...end)
                    if line == "MESA_LOGIN_PENDING" { loginPending = true }
                    let parts = line.split(separator: "\t", maxSplits: 2)
                    if parts.count == 3, parts[0] == "MESA_STAGE", let stage = Double(parts[1]) {
                        let message = String(parts[2])
                        DispatchQueue.main.async {
                            self.progress.doubleValue = stage
                            self.detail.stringValue = message
                            self.logs.isEnabled = true
                        }
                    }
                }
            }
            process.waitUntilExit()
            let pendingAuthentication = loginPending
            DispatchQueue.main.async {
                self.finish(success: process.terminationStatus == 0, loginPending: pendingAuthentication, error: nil)
            }
        }
    }

    private func finish(success: Bool, loginPending: Bool, error: String?) {
        running = false
        installed = success
        heading.stringValue = success ? "Instalação concluída" : "Instalação interrompida"
        if success {
            progress.doubleValue = progress.maxValue
            detail.stringValue = loginPending
                ? "O app e os atalhos estão prontos. Pelo menos um login ficou pendente. Reabra o instalador para tentar essa etapa novamente."
                : "A Mesa de Agentes está pronta. Você pode abrir agora ou usar o ícone na Mesa ou no Dock."
        } else {
            detail.stringValue = error ?? "Consulte o registro para ver o erro e tente novamente."
        }
        logs.isEnabled = FileManager.default.fileExists(atPath: logURL.path)
        primary.title = success ? "Abrir Mesa de Agentes" : "Tentar novamente"
        primary.isEnabled = true
    }
}

let app = NSApplication.shared
let installer = Installer()
app.setActivationPolicy(.regular)
app.delegate = installer
app.run()
