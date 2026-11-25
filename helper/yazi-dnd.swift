// yazi-dnd — tiny macOS drag & drop bridge for terminal file managers.
//   yazi-dnd drag <file>...   floating panel at the mouse; drag files OUT of it
//   yazi-dnd drop <dir>       floating drop zone; files/images dropped IN are saved to <dir>
//   yazi-dnd share <file>...  macOS Share menu for the files (Mail, Messages, Notes, ...)
//   yazi-dnd airdrop <file>... AirDrop sheet for the files
// Esc or clicking elsewhere closes the panel. Build: see Makefile next to this file.
import AppKit
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count >= 3, ["drag", "drop", "share", "airdrop"].contains(args[1]) else {
    FileHandle.standardError.write("usage: yazi-dnd drag|share|airdrop <file>... | yazi-dnd drop <dir>\n".data(using: .utf8)!)
    exit(2)
}
let mode = args[1]
let operands = Array(args.dropFirst(2)).map { URL(fileURLWithPath: $0).standardizedFileURL }

let logPath: String? = ProcessInfo.processInfo.environment["YAZI_DND_LOG"] ?? "/tmp/yazi-dnd.log"
if let p = logPath, let size = (try? FileManager.default.attributesOfItem(atPath: p))?[.size] as? Int, size > 200_000 {
    try? FileManager.default.removeItem(atPath: p)
}
func log(_ m: String) {
    guard let p = logPath, let d = (m + "\n").data(using: .utf8) else { return }
    if let h = FileHandle(forWritingAtPath: p) { h.seekToEndOfFile(); h.write(d); h.closeFile() } else { FileManager.default.createFile(atPath: p, contents: d) }
}

func uniqueURL(_ dir: URL, _ name: String) -> URL {
    var url = dir.appendingPathComponent(name)
    let base = url.deletingPathExtension().lastPathComponent, ext = url.pathExtension
    var i = 1
    while FileManager.default.fileExists(atPath: url.path) {
        url = dir.appendingPathComponent(ext.isEmpty ? "\(base) (\(i))" : "\(base) (\(i)).\(ext)")
        i += 1
    }
    return url
}

func stamp() -> String {
    let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; return f.string(from: Date())
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { NSApp.terminate(nil) }
    override func keyDown(with e: NSEvent) { if e.keyCode == 53 { NSApp.terminate(nil) } else { super.keyDown(with: e) } }
}

// MARK: drag out
final class DragView: NSView, NSDraggingSource {
    let files: [URL]
    init(files: [URL], frame: NSRect) { self.files = files; super.init(frame: frame) }
    required init?(coder: NSCoder) { fatalError() }

    var iconRect: NSRect { NSRect(x: (bounds.width - 64) / 2, y: 34, width: 64, height: 64) }

    override func draw(_ r: NSRect) {
        NSColor.windowBackgroundColor.setFill(); bounds.fill()
        let icon = files.count == 1 ? thumb(files[0]) : NSWorkspace.shared.icon(for: .data)
        icon.draw(in: iconRect)
        let label = files.count == 1 ? files[0].lastPathComponent : "\(files.count) files"
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byTruncatingMiddle
        (label as NSString).draw(in: NSRect(x: 6, y: 10, width: bounds.width - 12, height: 16),
            withAttributes: [.font: NSFont.systemFont(ofSize: 11), .paragraphStyle: para, .foregroundColor: NSColor.labelColor])
    }

    func thumb(_ u: URL) -> NSImage {
        if let t = UTType(filenameExtension: u.pathExtension), t.conforms(to: .image), let img = NSImage(contentsOf: u) { return img }
        return NSWorkspace.shared.icon(forFile: u.path)
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func mouseDown(with e: NSEvent) {
        log("mouseDown key=\(window?.isKeyWindow ?? false) appActive=\(NSApp.isActive)")
        let items: [NSDraggingItem] = files.enumerated().map { i, u in
            let it = NSDraggingItem(pasteboardWriter: u as NSURL)
            it.setDraggingFrame(iconRect.offsetBy(dx: CGFloat(i) * 4, dy: -CGFloat(i) * 4), contents: thumb(u))
            return it
        }
        beginDraggingSession(with: items, event: e, source: self)
        log("session begun (\(files.count) item(s))")
    }

    override func mouseUp(with e: NSEvent) { log("mouseUp") }

    func draggingSession(_ s: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation {
        c == .outsideApplication ? [.copy, .link, .generic] : .copy
    }
    func draggingSession(_ s: NSDraggingSession, endedAt p: NSPoint, operation: NSDragOperation) {
        log("session ended op=\(operation.rawValue)")
        if operation != [] { NSApp.terminate(nil) }
    }
}

// MARK: drop in
final class DropView: NSView {
    let dest: URL
    var hot = false { didSet { needsDisplay = true } }
    let queue = OperationQueue()
    init(dest: URL, frame: NSRect) {
        self.dest = dest; super.init(frame: frame)
        registerForDraggedTypes(NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }
            + [.fileURL, .URL, .png, .tiff, NSPasteboard.PasteboardType("public.jpeg")])
    }
    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ r: NSRect) {
        (hot ? NSColor.controlAccentColor.withAlphaComponent(0.25) : NSColor.windowBackgroundColor).setFill(); bounds.fill()
        let p = NSBezierPath(roundedRect: bounds.insetBy(dx: 6, dy: 6), xRadius: 10, yRadius: 10)
        p.setLineDash([6, 4], count: 2, phase: 0); p.lineWidth = 2; NSColor.secondaryLabelColor.setStroke(); p.stroke()
        let s = "Drop into\n\(dest.lastPathComponent)" as NSString
        let para = NSMutableParagraphStyle(); para.alignment = .center
        para.lineBreakMode = .byTruncatingMiddle
        s.draw(in: bounds.insetBy(dx: 12, dy: 34), withAttributes: [.font: NSFont.systemFont(ofSize: 13), .paragraphStyle: para, .foregroundColor: NSColor.labelColor])
    }

    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation { log("drop entered"); hot = true; return .copy }
    override func draggingExited(_ s: NSDraggingInfo?) { hot = false }

    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        hot = false
        let pb = s.draggingPasteboard
        let group = DispatchGroup()
        var saved: [URL] = []
        let lock = NSLock()
        func done(_ u: URL) { lock.lock(); saved.append(u); lock.unlock() }

        // 1. Real files (Finder, other file managers)
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            for u in urls {
                let to = uniqueURL(dest, u.lastPathComponent)
                if (try? FileManager.default.copyItem(at: u, to: to)) != nil { done(to) }
            }
        }
        // 2. File promises (Safari/Chrome image drags, Mail attachments, Photos)
        else if let promises = pb.readObjects(forClasses: [NSFilePromiseReceiver.self], options: nil) as? [NSFilePromiseReceiver], !promises.isEmpty {
            for p in promises {
                group.enter()
                p.receivePromisedFiles(atDestination: dest, options: [:], operationQueue: queue) { u, err in
                    if err == nil { done(u) }; group.leave()
                }
            }
        }
        // 3. Raw image data
        else if let data = pb.data(forType: .png) ?? pb.data(forType: NSPasteboard.PasteboardType("public.jpeg")) {
            let ext = pb.data(forType: .png) != nil ? "png" : "jpg"
            let to = uniqueURL(dest, "dropped-\(stamp()).\(ext)")
            if (try? data.write(to: to)) != nil { done(to) }
        } else if let tiff = pb.data(forType: .tiff), let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
            let to = uniqueURL(dest, "dropped-\(stamp()).png")
            if (try? png.write(to: to)) != nil { done(to) }
        }
        // 4. Web URL (e.g. dragging a link/image URL) -> download
        else if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] {
            for u in urls where u.scheme?.hasPrefix("http") == true {
                group.enter()
                URLSession.shared.downloadTask(with: u) { tmp, resp, _ in
                    if let tmp {
                        var name = resp?.suggestedFilename ?? u.lastPathComponent
                        if name.isEmpty || name == "/" { name = "download-\(stamp())" }
                        let to = uniqueURL(self.dest, name)
                        if (try? FileManager.default.moveItem(at: tmp, to: to)) != nil { done(to) }
                    }
                    group.leave()
                }.resume()
            }
        }

        group.notify(queue: .main) {
            for u in saved { print(u.path) }
            fflush(stdout)
            NSApp.terminate(nil)
        }
        return true
    }
}

// MARK: share / AirDrop
final class Sharer: NSObject, NSSharingServicePickerDelegate, NSSharingServiceDelegate {
    var window: NSWindow?
    func sharingServicePicker(_ p: NSSharingServicePicker, didChoose service: NSSharingService?) {
        if service == nil { NSApp.terminate(nil) }
    }
    func sharingServicePicker(_ p: NSSharingServicePicker, delegateFor service: NSSharingService) -> NSSharingServiceDelegate? { self }
    func sharingService(_ s: NSSharingService, didShareItems items: [Any]) { NSApp.terminate(nil) }
    func sharingService(_ s: NSSharingService, didFailToShareItems items: [Any], error: Error) { NSApp.terminate(nil) }
    func sharingService(_ s: NSSharingService, sourceWindowForShareItems items: [Any], sharingContentScope: UnsafeMutablePointer<NSSharingService.SharingContentScope>) -> NSWindow? { window }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let sharer = Sharer()
    var panel: Panel!
    func applicationDidFinishLaunching(_ n: Notification) {
        let size = NSSize(width: 150, height: 110)
        let m = NSEvent.mouseLocation
        let frame = NSRect(x: m.x - size.width / 2, y: m.y - size.height / 2, width: size.width, height: size.height)
        panel = Panel(contentRect: frame, styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = mode == "drag" ? "Drag out" : "Drop in"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let bounds = NSRect(origin: .zero, size: size)
        switch mode {
        case "drag": panel.contentView = DragView(files: operands, frame: bounds)
        case "drop": panel.contentView = DropView(dest: operands[0], frame: bounds)
        default: panel.contentView = NSView(frame: bounds)
        }
        if let snap = ProcessInfo.processInfo.environment["YAZI_DND_SNAPSHOT"], let v = panel.contentView,
           let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) {
            v.cacheDisplay(in: v.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: snap))
            exit(0)
        }
        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        log("launch mode=\(mode) key=\(panel.isKeyWindow) active=\(NSApp.isActive) frame=\(panel.frame)")
        if logPath != nil {
            NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .leftMouseDragged, .appKitDefined, .applicationDefined]) { e in log("event \(e.type.rawValue) at \(e.locationInWindow) win=\(e.window != nil)"); return e }
            // mouse presses that went to another app instead of us: who got them?
            NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { e in
                let all = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] ?? []
                let hit = all.first { ($0[kCGWindowNumber as String] as? Int) == e.windowNumber }
                log("click went elsewhere: owner=\(hit?[kCGWindowOwnerName as String] ?? "?") layer=\(hit?[kCGWindowLayer as String] ?? "?") front=\(NSWorkspace.shared.frontmostApplication?.localizedName ?? "?")")
            }
        }

        if mode == "share" || mode == "airdrop" {
            panel.title = mode == "share" ? "Share" : "AirDrop"
            sharer.window = panel
            let items = operands as [Any]
            if mode == "airdrop" {
                guard let svc = NSSharingService(named: .sendViaAirDrop), svc.canPerform(withItems: items) else {
                    FileHandle.standardError.write("AirDrop unavailable\n".data(using: .utf8)!); exit(1)
                }
                svc.delegate = sharer
                svc.perform(withItems: items)
            } else {
                let picker = NSSharingServicePicker(items: items)
                picker.delegate = sharer
                let v = panel.contentView!; DispatchQueue.main.async { picker.show(relativeTo: v.bounds, of: v, preferredEdge: .minY) }
            }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
app.setActivationPolicy(ProcessInfo.processInfo.environment["YAZI_DND_REGULAR"] != nil ? .regular : .accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
