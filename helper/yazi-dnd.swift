// yazi-dnd: tiny macOS drag & drop bridge for terminal file managers and editors.
//   yazi-dnd drag <file>...      floating chip with a big preview under the mouse; drag the files OUT of it
//   yazi-dnd drag --clipboard    same, for the files / image currently on the clipboard
//   yazi-dnd drop <dir>          floating drop zone; files/images dropped IN are saved to <dir>
//   yazi-dnd share <file>...     macOS Share menu for the files (Mail, Messages, Notes, ...)
//   yazi-dnd airdrop <file>...   AirDrop sheet for the files
// Flags: --clipboard use the clipboard instead of file arguments, --check only report whether there is something to drag.
// The chip closes on Esc, on a click elsewhere, or after a few idle seconds (YAZI_DND_IDLE overrides, in seconds).
import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

let args = CommandLine.arguments
let modes = ["drag", "drop", "share", "airdrop"]
let flags = Set(args.dropFirst(2).filter { $0.hasPrefix("--") })
let positional = args.dropFirst(2).filter { !$0.hasPrefix("--") }
let useClipboard = flags.contains("--clipboard")
guard args.count >= 2, modes.contains(args[1]), useClipboard || !positional.isEmpty else {
    FileHandle.standardError.write("usage: yazi-dnd drag|share|airdrop (<file>... | --clipboard) | yazi-dnd drop <dir>\n".data(using: .utf8)!)
    exit(2)
}
let mode = args[1]

func stamp() -> String {
    let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"; return f.string(from: Date())
}

/// Files on the clipboard, or, for a copied image, a temp file holding it.
func clipboardFiles() -> [URL] {
    // YAZI_DND_PASTEBOARD=<name> reads a named pasteboard instead (used by tests, keeps your clipboard untouched)
    let pb = ProcessInfo.processInfo.environment["YAZI_DND_PASTEBOARD"].map { NSPasteboard(name: NSPasteboard.Name($0)) } ?? NSPasteboard.general
    if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty { return urls }
    var data: Data?
    var ext = "png"
    if let d = pb.data(forType: .png) { data = d }
    else if let d = pb.data(forType: NSPasteboard.PasteboardType("public.jpeg")) { data = d; ext = "jpg" }
    else if let t = pb.data(forType: .tiff), let rep = NSBitmapImageRep(data: t), let png = rep.representation(using: .png, properties: [:]) { data = png }
    guard let d = data else { return [] }
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("yazi-dnd", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    // temp files from earlier runs are not needed after a day
    for u in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
        if let m = (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, m.timeIntervalSinceNow < -86_400 {
            try? FileManager.default.removeItem(at: u)
        }
    }
    let url = dir.appendingPathComponent("clipboard-\(stamp()).\(ext)")
    return (try? d.write(to: url)) != nil ? [url] : []
}

let operands: [URL] = useClipboard ? clipboardFiles() : positional.map { URL(fileURLWithPath: $0).standardizedFileURL }
if mode != "drop" {
    if operands.isEmpty || operands.contains(where: { !FileManager.default.fileExists(atPath: $0.path) }) {
        FileHandle.standardError.write((useClipboard ? "clipboard has no files or image\n" : "file not found\n").data(using: .utf8)!)
        exit(1)
    }
}
if flags.contains("--check") { exit(0) }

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

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { NSApp.terminate(nil) }
    override func keyDown(with e: NSEvent) { if e.keyCode == 53 { NSApp.terminate(nil) } else { super.keyDown(with: e) } }
}

// MARK: drag out: a borderless chip with a big preview
let snapshotMode = ProcessInfo.processInfo.environment["YAZI_DND_SNAPSHOT"] != nil

func fileMeta(_ files: [URL]) -> String {
    let keys: Set<URLResourceKey> = [.fileSizeKey, .isDirectoryKey, .localizedTypeDescriptionKey]
    if files.count == 1, let v = try? files[0].resourceValues(forKeys: keys) {
        let kind = v.localizedTypeDescription ?? "File"
        if v.isDirectory == true { return kind }
        return "\(kind) · \(ByteCountFormatter.string(fromByteCount: Int64(v.fileSize ?? 0), countStyle: .file))"
    }
    let total = files.reduce(Int64(0)) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    return "\(ByteCountFormatter.string(fromByteCount: total, countStyle: .file)) total"
}

final class ChipView: NSView, NSDraggingSource {
    static let maxListed = 6
    static let ghosts = 8   // drag images for the first few items; ALL items are dragged
    let files: [URL]
    /// space for the list of names under the preview (+20 so the stacked cards do not touch it) when several files are dragged
    static func extra(for n: Int) -> CGFloat {
        n > 1 ? CGFloat(min(n, ChipView.maxListed)) * 14 + (n > ChipView.maxListed ? 14 : 0) + 6 + 20 : 0
    }
    var listHeight: CGFloat { ChipView.extra(for: files.count) }
    var chipSize: NSSize { NSSize(width: 224, height: 252 + listHeight) }
    var previewArea: NSRect { NSRect(x: 14, y: 70 + listHeight, width: 196, height: 168) }
    var previews: [NSImage] = []
    var down: NSPoint?
    var started = false
    var flash = false { didSet { needsDisplay = true } }
    var onActivity: (() -> Void)?
    var onDropped: (() -> Void)?

    init(files: [URL]) {
        self.files = files
        super.init(frame: NSRect(origin: .zero, size: NSSize(width: 224, height: 252 + ChipView.extra(for: files.count))))
        previews = files.prefix(ChipView.ghosts).map { ChipView.quickPreview($0) }
        // Quick Look thumbnails for everything that is not a plain image (PDF, documents, video, ...)
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        for (i, u) in files.prefix(ChipView.ghosts).enumerated() where !ChipView.isImage(u) {
            let req = QLThumbnailGenerator.Request(fileAt: u, size: previewArea.size, scale: scale, representationTypes: .all)
            QLThumbnailGenerator.shared.generateBestRepresentation(for: req) { rep, _ in
                guard let img = rep?.nsImage else { return }
                DispatchQueue.main.async { if i < self.previews.count { self.previews[i] = img; self.needsDisplay = true } }
            }
        }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }

    static func isImage(_ u: URL) -> Bool {
        guard let t = UTType(filenameExtension: u.pathExtension) else { return false }
        return t.conforms(to: .image) && !t.conforms(to: .pdf)
    }

    /// Instant preview: decoded thumbnail for images, the file's icon for the rest (replaced when Quick Look answers).
    static func quickPreview(_ u: URL) -> NSImage {
        if isImage(u), let src = CGImageSourceCreateWithURL(u as CFURL, nil),
           let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
               kCGImageSourceCreateThumbnailFromImageAlways: true,
               kCGImageSourceCreateThumbnailWithTransform: true,
               kCGImageSourceThumbnailMaxPixelSize: 640,
           ] as CFDictionary) {
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
        let icon = NSWorkspace.shared.icon(forFile: u.path)
        icon.size = NSSize(width: 128, height: 128)
        return icon
    }

    /// Where the first preview is drawn: aspect-fit inside the preview area (never upscaled beyond 2x of its pixels).
    func fitRect(for img: NSImage) -> NSRect {
        var a = previewArea
        // leave room right and below for the stacked cards of a multi-file drag
        if files.count > 1 { a = NSRect(x: a.minX, y: a.minY + 16, width: a.width - 16, height: a.height - 16) }
        let w = max(img.size.width, 1), h = max(img.size.height, 1)
        let k = min(a.width / w, a.height / h)
        let sz = NSSize(width: w * k, height: h * k)
        return NSRect(x: a.midX - sz.width / 2, y: a.midY - sz.height / 2, width: sz.width, height: sz.height)
    }

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

    override func draw(_ r: NSRect) {
        if snapshotMode { NSColor(white: 0.16, alpha: 1).setFill(); bounds.fill() }
        // stacked cards behind the preview for several files
        if files.count > 1 {
            for i in stride(from: min(files.count, 3) - 1, through: 1, by: -1) {
                let card = fitRect(for: previews[0]).offsetBy(dx: CGFloat(i) * 8, dy: -CGFloat(i) * 8)
                NSColor(white: 1, alpha: 0.14).setFill()
                NSBezierPath(roundedRect: card, xRadius: 6, yRadius: 6).fill()
            }
        }
        let img = previews.first ?? NSImage()
        let rect = fitRect(for: img)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow(); shadow.shadowColor = NSColor(white: 0, alpha: 0.35); shadow.shadowBlurRadius = 8; shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        img.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()

        if files.count > 1 {
            // every file that will be dragged, so a stale selection is visible before you drop it
            let listPara = NSMutableParagraphStyle(); listPara.alignment = .center; listPara.lineBreakMode = .byTruncatingMiddle
            var y = 70 + listHeight - 20 - 6
            for u in files.prefix(ChipView.maxListed) {
                y -= 14
                (u.lastPathComponent as NSString).draw(in: NSRect(x: 14, y: y, width: bounds.width - 28, height: 14),
                    withAttributes: [.font: NSFont.systemFont(ofSize: 10.5), .paragraphStyle: listPara, .foregroundColor: NSColor.secondaryLabelColor])
            }
            if files.count > ChipView.maxListed {
                y -= 14
                ("… and \(files.count - ChipView.maxListed) more" as NSString).draw(in: NSRect(x: 14, y: y, width: bounds.width - 28, height: 14),
                    withAttributes: [.font: NSFont.systemFont(ofSize: 10.5), .paragraphStyle: listPara, .foregroundColor: NSColor.tertiaryLabelColor])
            }
        }
        let para = NSMutableParagraphStyle(); para.alignment = .center; para.lineBreakMode = .byTruncatingMiddle
        let title = files.count == 1 ? files[0].lastPathComponent : "\(files.count) items"
        (title as NSString).draw(in: NSRect(x: 12, y: 38, width: bounds.width - 24, height: 18),
            withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .paragraphStyle: para, .foregroundColor: NSColor.labelColor])
        (fileMeta(files) as NSString).draw(in: NSRect(x: 12, y: 20, width: bounds.width - 24, height: 15),
            withAttributes: [.font: NSFont.systemFont(ofSize: 11), .paragraphStyle: para, .foregroundColor: NSColor.secondaryLabelColor])
        let hint = flash ? "✓ dropped" : "drag me"
        (hint as NSString).draw(in: NSRect(x: 12, y: 4, width: bounds.width - 24, height: 13),
            withAttributes: [.font: NSFont.systemFont(ofSize: 9.5), .paragraphStyle: para, .foregroundColor: flash ? NSColor.systemGreen : NSColor.tertiaryLabelColor])
    }

    override func mouseEntered(with e: NSEvent) { onActivity?() }
    override func mouseMoved(with e: NSEvent) { onActivity?() }

    override func mouseDown(with e: NSEvent) {
        log("mouseDown key=\(window?.isKeyWindow ?? false) appActive=\(NSApp.isActive)")
        down = e.locationInWindow; started = false; onActivity?()
    }

    override func mouseDragged(with e: NSEvent) {
        guard !started, let p0 = down else { return }
        let p = e.locationInWindow
        guard hypot(p.x - p0.x, p.y - p0.y) > 3 else { return }
        started = true
        let base = fitRect(for: previews[0])
        let items: [NSDraggingItem] = files.enumerated().map { i, u in
            let it = NSDraggingItem(pasteboardWriter: u as NSURL)
            let k = CGFloat(min(i, ChipView.ghosts - 1))
            // the ghost starts exactly where the preview is drawn, as if you picked the picture up;
            // only the first few items get an image, but every file is on the pasteboard
            it.setDraggingFrame(base.offsetBy(dx: k * 6, dy: -k * 6), contents: i < previews.count ? previews[i] : nil)
            return it
        }
        let session = beginDraggingSession(with: items, event: e, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = true
        log("session begun (\(files.count) item(s)): \(files.prefix(12).map { $0.lastPathComponent }.joined(separator: ", "))")
    }

    override func mouseUp(with e: NSEvent) { log("mouseUp started=\(started)"); down = nil }

    func draggingSession(_ s: NSDraggingSession, sourceOperationMaskFor c: NSDraggingContext) -> NSDragOperation {
        c == .outsideApplication ? [.copy, .link, .generic] : .copy
    }
    func draggingSession(_ s: NSDraggingSession, endedAt p: NSPoint, operation: NSDragOperation) {
        log("session ended op=\(operation.rawValue)")
        started = false
        if operation != [] {
            flash = true
            onDropped?()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { self.flash = false }
        } else {
            onActivity?()
        }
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
                    if let tmp = tmp {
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
            // let the drag source see the drop as accepted before this process goes away
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { NSApp.terminate(nil) }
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
    var chipDeadline = Date()
    var idleSeconds: TimeInterval { TimeInterval(ProcessInfo.processInfo.environment["YAZI_DND_IDLE"] ?? "") ?? 8 }

    func showChip() {
        let chip = ChipView(files: operands)
        let size = chip.chipSize
        let m = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(m, $0.frame, false) } ?? NSScreen.main!
        let vis = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        var origin = NSPoint(x: m.x - size.width / 2, y: m.y - size.height / 2)
        origin.x = max(vis.minX, min(origin.x, vis.maxX - size.width))
        origin.y = max(vis.minY, min(origin.y, vis.maxY - size.height))
        panel = Panel(contentRect: NSRect(origin: origin, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let fx = NSVisualEffectView(frame: NSRect(origin: .zero, size: size))
        fx.material = .hudWindow; fx.state = .active; fx.blendingMode = .behindWindow
        fx.wantsLayer = true; fx.layer?.cornerRadius = 18; fx.layer?.masksToBounds = true
        fx.addSubview(chip)
        panel.contentView = fx

        if let snap = ProcessInfo.processInfo.environment["YAZI_DND_SNAPSHOT"] {
            // offscreen render for layout checks: give Quick Look a moment to answer
            RunLoop.main.run(until: Date().addingTimeInterval(1.5))
            if let rep = chip.bitmapImageRepForCachingDisplay(in: chip.bounds) {
                chip.cacheDisplay(in: chip.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: snap))
            }
            exit(0)
        }

        // idle timeout, extended by any activity over the chip
        chipDeadline = Date().addingTimeInterval(idleSeconds)
        chip.onActivity = { [unowned self] in self.chipDeadline = Date().addingTimeInterval(self.idleSeconds) }
        chip.onDropped = { [unowned self] in self.chipDeadline = Date().addingTimeInterval(3) } // grace period for one more drop
        Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [unowned self] _ in
            if Date() > self.chipDeadline && !chip.started { log("chip idle timeout"); NSApp.terminate(nil) }
        }
        // a click anywhere else dismisses the chip (global monitors only see events meant for other apps)
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { _ in log("click elsewhere, closing"); NSApp.terminate(nil) }

        panel.makeKeyAndOrderFront(nil)
        panel.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        log("launch mode=drag chip key=\(panel.isKeyWindow) active=\(NSApp.isActive) frame=\(panel.frame) files=\(operands.count): \(operands.prefix(12).map { $0.lastPathComponent }.joined(separator: ", "))")
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        if mode == "drag" { showChip(); return }
        let size = NSSize(width: 150, height: 110)
        let m = NSEvent.mouseLocation
        let frame = NSRect(x: m.x - size.width / 2, y: m.y - size.height / 2, width: size.width, height: size.height)
        panel = Panel(contentRect: frame, styleMask: [.titled, .closable, .utilityWindow, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Drop in"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let bounds = NSRect(origin: .zero, size: size)
        switch mode {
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
