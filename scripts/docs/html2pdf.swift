// Prints an HTML file to a US Letter PDF with WebKit, after its images have loaded. Usage: html2pdf <in.html> <out.pdf>
import AppKit
import WebKit
final class D: NSObject, WKNavigationDelegate {
    let web: WKWebView; let out: URL
    init(_ w: WKWebView, _ o: URL) { web = w; out = o }
    func webView(_ w: WKWebView, didFinish n: WKNavigation!) {
        // Wait for every image to finish decoding before printing.
        w.evaluateJavaScript("Promise.all([...document.images].map(i => i.decode().catch(() => 0))).then(() => 1)") { _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.print(w) }
        }
    }
    func print(_ w: WKWebView) {
        let info = NSPrintInfo()
        info.paperSize = NSSize(width: 612, height: 792)
        info.topMargin = 54; info.bottomMargin = 54; info.leftMargin = 54; info.rightMargin = 54
        info.jobDisposition = .save
        info.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = out
        let op = w.printOperation(with: info)
        op.showsPrintPanel = false; op.showsProgressPanel = false
        op.view?.frame = NSRect(x: 0, y: 0, width: 504, height: 648)
        op.runModal(for: w.window ?? NSWindow(), delegate: self, didRun: #selector(done), contextInfo: nil)
    }
    @objc func done() { exit(0) }
}
let a = CommandLine.arguments
let app = NSApplication.shared
let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 504, height: 648), styleMask: [], backing: .buffered, defer: false)
let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 504, height: 648))
win.contentView = web
let d = D(web, URL(fileURLWithPath: a[2]))
web.navigationDelegate = d
web.loadFileURL(URL(fileURLWithPath: a[1]), allowingReadAccessTo: URL(fileURLWithPath: "/"))
DispatchQueue.main.asyncAfter(deadline: .now() + 30) { exit(1) }
app.run()
