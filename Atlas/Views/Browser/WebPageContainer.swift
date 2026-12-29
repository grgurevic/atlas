import UIKit
import WebKit

/// Defer WebKit viewport changes until the native view has a usable size.
final class WebPageContainer: UIView {
    var pageInsets: UIEdgeInsets = .zero {
        didSet {
            if pageInsets != oldValue { setNeedsLayout() }
        }
    }

    private var appliedInsets: UIEdgeInsets?

    // Sample the first content row from an existing snapshot, away from header controls.
    // This fills the otherwise black overscroll region without moving site controls.
    func matchTopEdge(of web: WKWebView, snapshot: UIImage) {
        let inset = web.scrollView.adjustedContentInset.top
        guard inset > 0, abs(web.scrollView.contentOffset.y + inset) < 1,
              let source = snapshot.cgImage, web.bounds.height > 0 else { return }
        let y = ((inset + 2) * CGFloat(source.height) / web.bounds.height).rounded()
        let row = CGRect(x: 0, y: y, width: CGFloat(source.width), height: 2)
        guard let strip = source.cropping(to: row) else { return }
        var pixel = [UInt8](repeating: 0, count: 4)
        let sampled = pixel.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1,
                                          bitsPerComponent: 8, bytesPerRow: 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(strip, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard sampled, pixel[3] == 255 else { return }
        let color = UIColor(red: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                            blue: CGFloat(pixel[2]) / 255, alpha: 1)
        web.underPageBackgroundColor = color
        web.scrollView.backgroundColor = color
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let web = subviews.first as? WKWebView,
              appliedInsets != pageInsets,
              web.bounds.height > pageInsets.top + pageInsets.bottom,
              web.bounds.width > pageInsets.left + pageInsets.right else { return }

        appliedInsets = pageInsets
        let scroll = web.scrollView
        let atTop = scroll.contentOffset.y <= -scroll.adjustedContentInset.top + 1
        web.obscuredContentInsets = pageInsets
        scroll.contentInset = pageInsets
        scroll.automaticallyAdjustsScrollIndicatorInsets = false
        scroll.verticalScrollIndicatorInsets = pageInsets
        if atTop && !scroll.isDragging {
            scroll.contentOffset.y = -pageInsets.top
        }
    }
}
