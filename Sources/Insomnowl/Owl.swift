import AppKit

/// The owl of the menu bar: eyes open while this Mac stays awake, closed when it may sleep.
enum Owl {
    static func image(awake: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            let head = NSBezierPath()
            head.move(to: NSPoint(x: 2.4, y: 16.6))
            head.curve(to: NSPoint(x: 9, y: 13.9), controlPoint1: NSPoint(x: 3.8, y: 14.9), controlPoint2: NSPoint(x: 6, y: 13.9))
            head.curve(to: NSPoint(x: 15.6, y: 16.6), controlPoint1: NSPoint(x: 12, y: 13.9), controlPoint2: NSPoint(x: 14.2, y: 14.9))
            head.curve(to: NSPoint(x: 16.6, y: 8), controlPoint1: NSPoint(x: 16.6, y: 13.6), controlPoint2: NSPoint(x: 16.8, y: 10.6))
            head.curve(to: NSPoint(x: 9, y: 1.2), controlPoint1: NSPoint(x: 16.4, y: 4), controlPoint2: NSPoint(x: 13.2, y: 1.2))
            head.curve(to: NSPoint(x: 1.4, y: 8), controlPoint1: NSPoint(x: 4.8, y: 1.2), controlPoint2: NSPoint(x: 1.6, y: 4))
            head.curve(to: NSPoint(x: 2.4, y: 16.6), controlPoint1: NSPoint(x: 1.2, y: 10.6), controlPoint2: NSPoint(x: 1.4, y: 13.6))
            head.close()
            head.lineWidth = 1.3
            head.lineJoinStyle = .round
            head.stroke()

            for x in [5.75, 12.25] {
                let eye = NSBezierPath()
                if awake {
                    eye.appendOval(in: NSRect(x: x - 2.3, y: 6.4, width: 4.6, height: 4.6))
                    eye.fill()
                    NSGraphicsContext.current?.compositingOperation = .clear
                    NSBezierPath(ovalIn: NSRect(x: x - 0.1, y: 8.6, width: 1.5, height: 1.5)).fill()
                    NSGraphicsContext.current?.compositingOperation = .sourceOver
                } else {
                    eye.appendArc(withCenter: NSPoint(x: x, y: 9.6), radius: 2.2, startAngle: 200, endAngle: 340)
                    eye.lineWidth = 1.3
                    eye.lineCapStyle = .round
                    eye.stroke()
                }
            }

            let beak = NSBezierPath()
            beak.move(to: NSPoint(x: 7.9, y: 6.2))
            beak.line(to: NSPoint(x: 10.1, y: 6.2))
            beak.line(to: NSPoint(x: 9, y: 4.2))
            beak.close()
            beak.fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}
