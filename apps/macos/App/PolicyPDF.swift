// apps/macos/App/PolicyPDF.swift (envsurance)
import AppKit
import SwiftUI

/// Draws the policy into a one page PDF the size of the user's paper, and keeps the file private to them.
enum PolicyPDF {
    static func save(_ document: PolicyDocument, to url: URL) throws {
        let paper = NSPrintInfo.shared.paperSize
        let renderer = ImageRenderer(content: document.frame(width: paper.width, height: paper.height))
        var written = false
        renderer.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else {
                return
            }
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
            context.closePDF()
            written = true
        }
        guard written else {
            throw AppProblem.policyNotSaved
        }
        do {
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o600],
                ofItemAtPath: url.path(percentEncoded: false)
            )
        } catch {
            throw AppProblem.policyNotSaved
        }
    }
}
