import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
import Foundation

struct StoreScreen {
    let input: String
    let title: String
    let subtitle: String
    let output: String
}

let inputDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let outputDirectory = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
let screens = [
    StoreScreen(input: "JDPinacola-game.png", title: "La pinacola, sul tuo iPhone", subtitle: "Una bella mano. La combinazione giusta.", output: "Store-01-partita.png"),
    StoreScreen(input: "JDPinacola-turn.png", title: "La partita prende forma", subtitle: "Vedi cosa ha calato il computer.", output: "Store-02-partita.png"),
    StoreScreen(input: "JDPinacola-hint.png", title: "Un consiglio al momento giusto", subtitle: "Chiedi un suggerimento durante la partita.", output: "Store-03-suggerimenti.png"),
    StoreScreen(input: "JDPinacola-rules.png", title: "Le regole, sempre a portata di mano", subtitle: "Consulta i punti e le combinazioni in ogni momento.", output: "Store-04-regole.png")
]
let canvasWidth = 1290
let canvasHeight = 2796
let colorSpace = CGColorSpaceCreateDeviceRGB()
let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

func drawText(_ text: String, fontName: String, size: CGFloat, color: CGColor, centeredAt x: CGFloat, y: CGFloat, in context: CGContext) {
    let font = CTFontCreateWithName(fontName as CFString, size, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font, NSAttributedString.Key(kCTForegroundColorAttributeName as String): color]))
    let width = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    context.textPosition = CGPoint(x: x - width / 2, y: y)
    CTLineDraw(line, context)
}

for screen in screens {
    let sourceURL = inputDirectory.appendingPathComponent(screen.input)
    guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil), let screenshot = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        fatalError("Screenshot non trovato o illeggibile: \(sourceURL.path)")
    }
    let context = CGContext(data: nil, width: canvasWidth, height: canvasHeight, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: bitmapInfo)!
    context.setAllowsAntialiasing(true)
    context.setShouldAntialias(true)
    let dark = CGColor(red: 0.09, green: 0.16, blue: 0.14, alpha: 1)
    let light = CGColor(red: 0.16, green: 0.29, blue: 0.24, alpha: 1)
    let gradient = CGGradient(colorsSpace: colorSpace, colors: [light, dark] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: canvasHeight), end: CGPoint(x: canvasWidth, y: 0), options: [])

    let gold = CGColor(red: 0.88, green: 0.73, blue: 0.42, alpha: 1)
    let paper = CGColor(red: 0.97, green: 0.96, blue: 0.93, alpha: 1)
    context.setStrokeColor(gold.copy(alpha: 0.35)!)
    context.setLineWidth(3)
    context.stroke(CGRect(x: 34, y: 34, width: canvasWidth - 68, height: canvasHeight - 68))
    drawText(screen.title, fontName: "Georgia-Bold", size: 58, color: paper, centeredAt: CGFloat(canvasWidth) / 2, y: 2676, in: context)
    drawText(screen.subtitle, fontName: "AvenirNext-DemiBold", size: 30, color: gold, centeredAt: CGFloat(canvasWidth) / 2, y: 2618, in: context)

    let imageWidth: CGFloat = 1150
    let imageHeight = imageWidth * CGFloat(screenshot.height) / CGFloat(screenshot.width)
    let imageRect = CGRect(x: (CGFloat(canvasWidth) - imageWidth) / 2, y: 58, width: imageWidth, height: imageHeight)
    let frameRect = imageRect.insetBy(dx: -10, dy: -10)
    let framePath = CGPath(roundedRect: frameRect, cornerWidth: 42, cornerHeight: 42, transform: nil)
    context.setShadow(offset: CGSize(width: 0, height: 12), blur: 20, color: CGColor(gray: 0, alpha: 0.34))
    context.addPath(framePath); context.setFillColor(gold.copy(alpha: 0.72)!); context.fillPath()
    context.setShadow(offset: .zero, blur: 0, color: nil)
    let imagePath = CGPath(roundedRect: imageRect, cornerWidth: 34, cornerHeight: 34, transform: nil)
    context.saveGState(); context.addPath(imagePath); context.clip()
    context.draw(screenshot, in: imageRect)
    context.restoreGState()

    let outputURL = outputDirectory.appendingPathComponent(screen.output)
    let destination = CGImageDestinationCreateWithURL(outputURL as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Impossibile scrivere \(outputURL.path)") }
    print(outputURL.lastPathComponent)
}
