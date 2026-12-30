import SwiftUI
import WebKit

struct Board: Identifiable, Hashable { let url: URL; let title: String; let group: String; let date: Date; let text: String; var id: URL { url } }

let home = FileManager.default.homeDirectoryForCurrentUser
let store = home.appendingPathComponent(".local/share/whiteboard")
let shown = store.appendingPathComponent("shown.tsv")   // written by `whiteboard show`: project (or blank) <tab> path; the last named project wins

// topics.tsv in the store (optional): group <tab> words, separated by commas. Words in the title or path count 10, words on the page count 1.
let topics: [(String, [String])] = ((try? String(contentsOf: store.appendingPathComponent("topics.tsv"), encoding: .utf8)) ?? "")
    .split(separator: "\n").map { $0.components(separatedBy: "\t") }.filter { $0.count == 2 }
    .map { ($0[0], $0[1].components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }) }
func topic(name: String, text: String) -> String {
    let scores = topics.map { t in (t.0, t.1.reduce(0) { $0 + (name.contains($1) ? 10 : 0) + min(5, text.components(separatedBy: $1).count - 1) }) }
    guard let top = scores.max(by: { $0.1 < $1.1 }), top.1 > 1 else { return "Other" }   // one stray word isn't enough
    return scores.first { $0.1 == top.1 }!.0
}

func scan() -> [Board] {
    let fm = FileManager.default
    // folders.txt in the store (optional): extra folders of boards, one per line, ~ is fine
    let roots = ((try? String(contentsOf: store.appendingPathComponent("folders.txt"), encoding: .utf8)) ?? "").split(separator: "\n").map { URL(fileURLWithPath: (String($0) as NSString).expandingTildeInPath) }
    let skip = Set(roots.map { $0.appendingPathComponent("index.html").standardizedFileURL })
    var project: [String: String] = [:], files: [URL] = []
    for line in ((try? String(contentsOf: shown, encoding: .utf8)) ?? "").split(separator: "\n") {
        let p = line.components(separatedBy: "\t"); guard p.count == 2 else { continue }
        if !p[0].isEmpty { project[p[1]] = p[0] }
        files.append(URL(fileURLWithPath: p[1]))
    }
    for r in roots { files += (fm.enumerator(at: r, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []).filter { $0.pathExtension == "html" } }
    var seen = Set<String>(), out: [Board] = []
    for u in files.map(\.standardizedFileURL) where !skip.contains(u) && seen.insert(u.path).inserted && fm.fileExists(atPath: u.path) {
        let page = String(((try? String(contentsOf: u, encoding: .utf8)) ?? "").prefix(200_000))
        let saved = u.path.hasPrefix(store.path)
        let text = page.replacingOccurrences(of: "(?s)<(style|script).*?</\\1>|<[^>]+>", with: " ", options: .regularExpression)
        let fallback = (saved ? u.deletingLastPathComponent() : u.deletingPathExtension()).lastPathComponent
            .replacingOccurrences(of: saved ? "^\\d{4}-\\d{2}-\\d{2}-" : "^$", with: "", options: .regularExpression).replacingOccurrences(of: "-", with: " ")
        var t = page.range(of: "<title>([^<]+)", options: .regularExpression).map { String(page[$0].dropFirst(7)).trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "&amp;", with: "&") } ?? page.range(of: "(?s)<h1[^>]*>.*?</h1>", options: .regularExpression).map { page[$0].replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression).replacingOccurrences(of: "&amp;", with: "&").trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
            ?? fallback.prefix(1).uppercased() + fallback.dropFirst()
        let parent = u.deletingLastPathComponent().lastPathComponent
        if parent == "drills" || parent == "boards" { t += " (\(parent))" }
        let name = (t + " " + u.path.replacingOccurrences(of: home.path, with: "")).lowercased(), low = text.lowercased()
        let d = (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        out.append(Board(url: u, title: t, group: project[u.path] ?? topic(name: name, text: low), date: d, text: name + " " + low))
    }
    return out.sorted { $0.date > $1.date }
}
func move(_ b: Board, to group: String) {
    let log = (try? String(contentsOf: shown, encoding: .utf8)) ?? ""
    try? (log + "\(group)\t\(b.url.path)\n").write(to: shown, atomically: true, encoding: .utf8)
}
// the last answers and drawing saved with a board (same folder names as whiteboard.swift's versionsDir)
func lastVersion(_ u: URL, _ file: String) -> URL? {
    let v = store.appendingPathComponent("versions/" + u.path.replacingOccurrences(of: "/", with: "_"))
    return ((try? FileManager.default.contentsOfDirectory(atPath: v.path)) ?? []).sorted().last.map { v.appendingPathComponent("\($0)/\(file)") }.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
}

struct Web: NSViewRepresentable {
    let url: URL?
    func makeNSView(context: Context) -> WKWebView { WKWebView() }
    func updateNSView(_ v: WKWebView, context: Context) {
        guard let url, v.url != url else { return }
        let c = v.configuration.userContentController
        c.removeAllUserScripts()
        if let a = lastVersion(url, "answers.json"), let j = try? String(contentsOf: a, encoding: .utf8), (try? JSONSerialization.jsonObject(with: Data(j.utf8))) != nil {   // put the answers back in the boxes
            c.addUserScript(WKUserScript(source: "{const a=\(j);document.querySelectorAll('[data-answer]').forEach(e=>{const v=a[e.dataset.answer];if(v!=null)e.value=v})}", injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        }
        v.loadFileURL(url, allowingReadAccessTo: home)
    }
}

struct ContentView: View {
    @State var boards = scan()
    @State var sel: Board?
    @State var q = ""
    @State var drawing = false
    var hits: [Board] { q.isEmpty ? boards : boards.filter { b in q.lowercased().split(separator: " ").allSatisfy { b.text.contains($0) } } }
    var sections: [String] { var s: [String] = []; for b in hits where !s.contains(b.group) { s.append(b.group) }; return s }   // boards are newest first, so the project used last comes first
    func reload() { boards = scan(); if let s = sel { sel = boards.first { $0.url == s.url } } else { sel = boards.first } }
    var body: some View {
        NavigationSplitView {
            List(selection: $sel) {
                ForEach(sections, id: \.self) { g in
                    Section(g) {
                        ForEach(hits.filter { $0.group == g }) { b in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(b.title).lineLimit(1)
                                Text(b.date, format: .dateTime.month(.abbreviated).day()).font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(b)
                            .contextMenu { Menu("Move to") { ForEach(topics.map(\.0) + ["Other"], id: \.self) { t in Button(t) { move(b, to: t); reload() } } } }
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 270)
            .searchable(text: $q, placement: .sidebar)
        } detail: {
            Group {
                if drawing, let u = sel.flatMap({ lastVersion($0.url, "board.png") }), let im = NSImage(contentsOf: u) {
                    ScrollView { Image(nsImage: im).resizable().scaledToFit() }.background(.white)
                } else if boards.isEmpty {
                    VStack(spacing: 8) { Text("No boards yet").font(.title2.bold()); Text("Every board you open with Whiteboard is kept here.").foregroundStyle(.secondary) }
                } else { Web(url: sel?.url) }
            }
                .navigationTitle(sel?.title ?? "Boards")
                .toolbar {
                    if sel.flatMap({ lastVersion($0.url, "board.png") }) != nil { Toggle("My drawing", systemImage: "pencil.tip", isOn: $drawing) }
                    Button("Pop out", systemImage: "rectangle.portrait.on.rectangle.portrait") {
                        guard let f = sel?.url.path else { return }
                        let p = Process()
                        p.executableURL = [home.path + "/.local/bin", "/Applications/Whiteboard.app/Contents/MacOS", home.path + "/Applications/Whiteboard.app/Contents/MacOS"]
                            .map { URL(fileURLWithPath: $0 + "/whiteboard") }.first { FileManager.default.isExecutableFile(atPath: $0.path) } ?? URL(fileURLWithPath: "/usr/bin/false")
                        p.arguments = ["show", f, "--w", "1000", "--h", "760", "--stay"]
                        p.environment = ProcessInfo.processInfo.environment.merging(["WB_ROOT": home.path]) { $1 }
                        try? p.run()
                    }.disabled(sel == nil)
                }
        }
        .onAppear { sel = sel ?? boards.first }
        .onReceive(NotificationCenter.default.publisher(for: .init("reload"))) { _ in reload() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in reload() }
    }
}

@main struct BoardsApp: App {
    init() { if CommandLine.arguments.contains("--list") { for b in scan() { print("\(b.group)\t\(b.title)") }; exit(0) } }   // check the sorting from Terminal
    var body: some Scene {
        WindowGroup { ContentView().frame(minWidth: 700, minHeight: 450) }.defaultSize(width: 1200, height: 800)
            .commands {
                CommandGroup(after: .toolbar) {
                    Button("Reload Boards") { NotificationCenter.default.post(name: .init("reload"), object: nil) }
                        .keyboardShortcut("r")
                }
            }
    }
}
