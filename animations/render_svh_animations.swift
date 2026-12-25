import Foundation
import CoreGraphics
import CoreText
import AVFoundation
import CoreVideo
import ImageIO

// ============================================================================
// SVH NINE-THEORY SYNCHRONIZED ANIMATION RENDERER (1080 x 1350 @ 60fps H.264)
// Faithful @matheorems editorial aesthetic: crisp white card, 3x3 open grid,
// crimson titles, muted chronological years, royal blue + warm gold diagrams,
// one synchronized crimson red dot across 8 exact eras + 9th stochastic frontier,
// and LaTeX-grade CoreText mathematical equations with real fraction bars.
// ============================================================================

let W = 1080
let H = 1350
let FPS: Int32 = 60
let TOTAL_FRAMES = 600 // 10.00 seconds seamless loop

// Exact editorial palette matching @matheorems
struct Pal {
    static let bg        = CGColor(srgbRed: 1.000, green: 1.000, blue: 1.000, alpha: 1.0)
    static let header    = CGColor(srgbRed: 0.118, green: 0.161, blue: 0.231, alpha: 1.0) // #1E293B
    static let title     = CGColor(srgbRed: 0.643, green: 0.141, blue: 0.161, alpha: 1.0) // #A42429
    static let year      = CGColor(srgbRed: 0.412, green: 0.455, blue: 0.525, alpha: 1.0) // #697486
    static let eq        = CGColor(srgbRed: 0.059, green: 0.090, blue: 0.165, alpha: 1.0) // #0F172A
    static let blue      = CGColor(srgbRed: 0.114, green: 0.306, blue: 0.537, alpha: 1.0) // #1D4E89
    static let blueMid   = CGColor(srgbRed: 0.231, green: 0.443, blue: 0.722, alpha: 1.0) // #3B71B8
    static let blueFill  = CGColor(srgbRed: 0.231, green: 0.443, blue: 0.722, alpha: 0.16)
    static let blueLight = CGColor(srgbRed: 0.231, green: 0.443, blue: 0.722, alpha: 0.08)
    static let red       = CGColor(srgbRed: 0.710, green: 0.110, blue: 0.110, alpha: 1.0) // #B51C1C
    static let redRing   = CGColor(srgbRed: 0.520, green: 0.070, blue: 0.070, alpha: 1.0)
    static let gold      = CGColor(srgbRed: 0.784, green: 0.541, blue: 0.180, alpha: 1.0) // #C88A2E
    static let goldFill  = CGColor(srgbRed: 0.851, green: 0.608, blue: 0.263, alpha: 0.23)
    static let goldLight = CGColor(srgbRed: 0.851, green: 0.608, blue: 0.263, alpha: 0.11)
    static let axis      = CGColor(srgbRed: 0.380, green: 0.435, blue: 0.510, alpha: 1.0)
    static let gray      = CGColor(srgbRed: 0.580, green: 0.639, blue: 0.722, alpha: 1.0)
    static let faint     = CGColor(srgbRed: 0.796, green: 0.835, blue: 0.882, alpha: 1.0)
    static let white     = CGColor(srgbRed: 1.000, green: 1.000, blue: 1.000, alpha: 1.0)
}

func hash01(_ n: Double) -> Double {
    let x = sin(n * 12.9898 + 78.233) * 43758.5453
    return x - floor(x)
}

// ============================================================================
// CORETEXT TYPOGRAPHY + RECURSIVE LATEX-STYLE MATH EQUATION ENGINE
// ============================================================================

enum TextAlign { case left, center, right }

func makeFont(_ name: String, _ size: CGFloat) -> CTFont {
    return CTFontCreateWithName(name as CFString, size, nil)
}

let fontHeader   = makeFont("HelveticaNeue-Bold", 37)
let fontTitle    = makeFont("HelveticaNeue-Bold", 20.5)
let fontYear     = makeFont("HelveticaNeue-Medium", 15.5)
let fontSmallLbl = makeFont("HelveticaNeue-Bold", 11.5)
let fontAxis     = makeFont("Georgia-Italic", 14.5)
let fontAxisUp   = makeFont("Georgia", 13.5)
let fontEmblem   = makeFont("Georgia-Bold", 40)

func makeLine(_ str: String, font: CTFont, color: CGColor) -> CTLine {
    let attrs: [CFString: Any] = [
        kCTFontAttributeName: font,
        kCTForegroundColorAttributeName: color
    ]
    let attrStr = CFAttributedStringCreate(nil, str as CFString, attrs as CFDictionary)!
    return CTLineCreateWithAttributedString(attrStr)
}

func lineWidth(_ line: CTLine) -> CGFloat {
    return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
}

// Draws text in our top-down flipped context with glyphs right-side-up!
// (x, y) is the baseline point in top-down coordinates.
func drawText(_ ctx: CGContext, _ str: String, x: CGFloat, y: CGFloat, font: CTFont, color: CGColor, align: TextAlign = .center) {
    let line = makeLine(str, font: font, color: color)
    let w = lineWidth(line)
    let dx: CGFloat
    switch align {
    case .left:   dx = 0
    case .center: dx = -w * 0.5
    case .right:  dx = -w
    }
    ctx.saveGState()
    ctx.translateBy(x: x + dx, y: y)
    ctx.scaleBy(x: 1, y: -1)
    ctx.textMatrix = .identity
    ctx.textPosition = .zero
    CTLineDraw(line, ctx)
    ctx.restoreGState()
}

// Recursive math AST for real horizontal fractions, superscripts, subscripts, and operators
indirect enum MathNode {
    case up(String)                       // upright serif (operators, digits, parens)
    case it(String)                       // italic serif (variables)
    case frac(MathNode, MathNode)         // stacked fraction with crisp horizontal bar
    case sup(MathNode, MathNode)          // base^exp
    case sub(MathNode, MathNode)          // base_idx
    case subSup(MathNode, MathNode, MathNode) // base_idx^exp
    case bigOp(String, MathNode)          // large Σ or Π with subscript below
    case seq([MathNode])                  // horizontal concatenation
}

struct MathMetrics {
    let width: CGFloat
    let ascent: CGFloat  // distance above math axis / baseline
    let descent: CGFloat // distance below baseline
}

func mathFont(_ italic: Bool, _ size: CGFloat) -> CTFont {
    return makeFont(italic ? "Georgia-Italic" : "Georgia", size)
}

func measureMath(_ node: MathNode, size: CGFloat) -> MathMetrics {
    switch node {
    case .up(let s):
        let line = makeLine(s, font: mathFont(false, size), color: Pal.eq)
        var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
        let w = CGFloat(CTLineGetTypographicBounds(line, &asc, &desc, &lead))
        return MathMetrics(width: w, ascent: asc, descent: desc)
    case .it(let s):
        let line = makeLine(s, font: mathFont(true, size), color: Pal.eq)
        var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
        let w = CGFloat(CTLineGetTypographicBounds(line, &asc, &desc, &lead))
        return MathMetrics(width: w + size * 0.04, ascent: asc, descent: desc)
    case .frac(let num, let den):
        let subSz = size * 0.78
        let mn = measureMath(num, size: subSz)
        let md = measureMath(den, size: subSz)
        let w = max(mn.width, md.width) + size * 0.36
        let midShift = size * 0.30
        let asc = midShift + 2.5 + mn.ascent + mn.descent
        let desc = max(0, (2.5 + md.ascent + md.descent) - midShift)
        return MathMetrics(width: w, ascent: asc, descent: desc)
    case .sup(let base, let ex):
        let mb = measureMath(base, size: size)
        let me = measureMath(ex, size: size * 0.66)
        return MathMetrics(width: mb.width + me.width + 0.5, ascent: max(mb.ascent, size * 0.42 + me.ascent), descent: mb.descent)
    case .sub(let base, let idx):
        let mb = measureMath(base, size: size)
        let mi = measureMath(idx, size: size * 0.66)
        return MathMetrics(width: mb.width + mi.width + 0.5, ascent: mb.ascent, descent: max(mb.descent, size * 0.24 + mi.descent))
    case .subSup(let base, let idx, let ex):
        let mb = measureMath(base, size: size)
        let mi = measureMath(idx, size: size * 0.66)
        let me = measureMath(ex, size: size * 0.66)
        return MathMetrics(width: mb.width + max(mi.width, me.width) + 0.8,
                           ascent: max(mb.ascent, size * 0.42 + me.ascent),
                           descent: max(mb.descent, size * 0.24 + mi.descent))
    case .bigOp(let sym, let idx):
        let opLine = makeLine(sym, font: mathFont(false, size * 1.38), color: Pal.eq)
        var asc: CGFloat = 0, desc: CGFloat = 0, lead: CGFloat = 0
        let ow = CGFloat(CTLineGetTypographicBounds(opLine, &asc, &desc, &lead))
        let mi = measureMath(idx, size: size * 0.64)
        let w = max(ow, mi.width) + size * 0.16
        return MathMetrics(width: w, ascent: asc * 0.9, descent: desc + mi.ascent + mi.descent + 1)
    case .seq(let items):
        var totalW: CGFloat = 0, maxA: CGFloat = 0, maxD: CGFloat = 0
        for item in items {
            let m = measureMath(item, size: size)
            totalW += m.width
            maxA = max(maxA, m.ascent)
            maxD = max(maxD, m.descent)
        }
        return MathMetrics(width: totalW, ascent: maxA, descent: maxD)
    }
}

func drawMathNode(_ ctx: CGContext, _ node: MathNode, x: CGFloat, y: CGFloat, size: CGFloat, color: CGColor = Pal.eq) {
    switch node {
    case .up(let s):
        drawText(ctx, s, x: x, y: y, font: mathFont(false, size), color: color, align: .left)
    case .it(let s):
        drawText(ctx, s, x: x, y: y, font: mathFont(true, size), color: color, align: .left)
    case .frac(let num, let den):
        let subSz = size * 0.78
        let mn = measureMath(num, size: subSz)
        let md = measureMath(den, size: subSz)
        let innerW = max(mn.width, md.width) + size * 0.20
        let totalW = innerW + size * 0.16
        let barY = y - size * 0.30
        let barX0 = x + size * 0.08
        ctx.setStrokeColor(color)
        ctx.setLineWidth(max(1.0, size * 0.062))
        ctx.beginPath()
        ctx.move(to: CGPoint(x: barX0, y: barY))
        ctx.addLine(to: CGPoint(x: barX0 + innerW, y: barY))
        ctx.strokePath()
        let numX = x + (totalW - mn.width) * 0.5
        let numY = barY - 3.0 - mn.descent
        drawMathNode(ctx, num, x: numX, y: numY, size: subSz, color: color)
        let denX = x + (totalW - md.width) * 0.5
        let denY = barY + 3.0 + md.ascent
        drawMathNode(ctx, den, x: denX, y: denY, size: subSz, color: color)
    case .sup(let base, let ex):
        let mb = measureMath(base, size: size)
        drawMathNode(ctx, base, x: x, y: y, size: size, color: color)
        drawMathNode(ctx, ex, x: x + mb.width + 0.4, y: y - size * 0.40, size: size * 0.66, color: color)
    case .sub(let base, let idx):
        let mb = measureMath(base, size: size)
        drawMathNode(ctx, base, x: x, y: y, size: size, color: color)
        drawMathNode(ctx, idx, x: x + mb.width + 0.4, y: y + size * 0.24, size: size * 0.66, color: color)
    case .subSup(let base, let idx, let ex):
        let mb = measureMath(base, size: size)
        drawMathNode(ctx, base, x: x, y: y, size: size, color: color)
        drawMathNode(ctx, idx, x: x + mb.width + 0.6, y: y + size * 0.24, size: size * 0.66, color: color)
        drawMathNode(ctx, ex, x: x + mb.width + 0.6, y: y - size * 0.42, size: size * 0.66, color: color)
    case .bigOp(let sym, let idx):
        let opFont = mathFont(false, size * 1.38)
        let opLine = makeLine(sym, font: opFont, color: color)
        let ow = lineWidth(opLine)
        let mi = measureMath(idx, size: size * 0.64)
        let w = max(ow, mi.width) + size * 0.16
        let cx = x + w * 0.5
        drawText(ctx, sym, x: cx, y: y + size * 0.10, font: opFont, color: color, align: .center)
        drawMathNode(ctx, idx, x: cx - mi.width * 0.5, y: y + size * 0.92, size: size * 0.64, color: color)
    case .seq(let items):
        var curX = x
        for item in items {
            drawMathNode(ctx, item, x: curX, y: y, size: size, color: color)
            curX += measureMath(item, size: size).width
        }
    }
}

func drawCenteredMath(_ ctx: CGContext, _ node: MathNode, cx: CGFloat, baselineY: CGFloat, maxWidth: CGFloat, baseSize: CGFloat = 17.5) {
    var sz = baseSize
    var m = measureMath(node, size: sz)
    if m.width > maxWidth {
        sz = baseSize * (maxWidth / m.width)
        m = measureMath(node, size: sz)
    }
    drawMathNode(ctx, node, x: cx - m.width * 0.5, y: baselineY, size: sz, color: Pal.eq)
}

// ============================================================================
// DRAWING PRIMITIVES (Exact @matheorems vector clarity)
// ============================================================================

func drawDot(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, r: CGFloat, fill: CGColor, stroke: CGColor? = nil, lw: CGFloat = 1.6) {
    ctx.setFillColor(fill)
    ctx.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    ctx.fillPath()
    if let s = stroke {
        ctx.setStrokeColor(s)
        ctx.setLineWidth(lw)
        ctx.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        ctx.strokePath()
    }
}

func drawRedParticle(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, r: CGFloat = 7.4) {
    // Clean solid crimson red dot with ultra-crisp white separation halo (matches @matheorems!)
    drawDot(ctx, x, y, r: r, fill: Pal.red, stroke: Pal.white, lw: 1.5)
    ctx.setStrokeColor(Pal.redRing)
    ctx.setLineWidth(0.75)
    ctx.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
    ctx.strokePath()
}

func drawArrow(_ ctx: CGContext, x1: CGFloat, y1: CGFloat, x2: CGFloat, y2: CGFloat, color: CGColor, lw: CGFloat = 2.0, head: CGFloat = 7.5) {
    let ang = atan2(y2 - y1, x2 - x1)
    ctx.setStrokeColor(color)
    ctx.setLineWidth(lw)
    ctx.setLineCap(.round)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: x1, y: y1))
    ctx.addLine(to: CGPoint(x: x2, y: y2))
    ctx.strokePath()
    ctx.setFillColor(color)
    ctx.beginPath()
    ctx.move(to: CGPoint(x: x2, y: y2))
    ctx.addLine(to: CGPoint(x: x2 - head * cos(ang - 0.42), y: y2 - head * sin(ang - 0.42)))
    ctx.addLine(to: CGPoint(x: x2 - head * cos(ang + 0.42), y: y2 - head * sin(ang + 0.42)))
    ctx.closePath()
    ctx.fillPath()
}

func drawAxes(_ ctx: CGContext, cx: CGFloat, cy: CGFloat, xMin: CGFloat, xMax: CGFloat, yMin: CGFloat, yMax: CGFloat, lblX: String = "", lblY: String = "") {
    ctx.setStrokeColor(Pal.axis)
    ctx.setLineWidth(1.35)
    ctx.setLineCap(.round)
    // X axis
    ctx.beginPath()
    ctx.move(to: CGPoint(x: xMin, y: cy))
    ctx.addLine(to: CGPoint(x: xMax, y: cy))
    ctx.strokePath()
    // Y axis
    ctx.beginPath()
    ctx.move(to: CGPoint(x: cx, y: yMax))
    ctx.addLine(to: CGPoint(x: cx, y: yMin))
    ctx.strokePath()
    if !lblX.isEmpty {
        if lblX.count > 2 {
            drawText(ctx, lblX, x: xMax, y: cy + 15, font: fontAxis, color: Pal.axis, align: .right)
        } else {
            drawText(ctx, lblX, x: xMax + 5, y: cy + 4, font: fontAxis, color: Pal.axis, align: .left)
        }
    }
    if !lblY.isEmpty {
        drawText(ctx, lblY, x: cx, y: yMin - 6, font: fontAxis, color: Pal.axis, align: .center)
    }
}

func drawSVHEmblem(_ ctx: CGContext, cx: CGFloat, cy: CGFloat) {
    ctx.saveGState()
    ctx.translateBy(x: cx, y: cy)
    // Cobalt lemniscate infinity loop behind Φ
    ctx.setStrokeColor(Pal.blueMid)
    ctx.setLineWidth(4.5)
    ctx.setLineJoin(.round)
    ctx.beginPath()
    for i in 0...90 {
        let a = Double(i) / 90.0 * Double.pi * 2.0
        let denom = 1.0 + sin(a) * sin(a)
        let px = CGFloat(21.0 * cos(a) / denom)
        let py = CGFloat(17.0 * sin(a) * cos(a) / denom + 4.0)
        if i == 0 { ctx.move(to: CGPoint(x: px, y: py)) }
        else { ctx.addLine(to: CGPoint(x: px, y: py)) }
    }
    ctx.strokePath()
    drawText(ctx, "Φ", x: 0, y: 14, font: fontEmblem, color: Pal.header, align: .center)
    ctx.restoreGState()
}

// ============================================================================
// METADATA FOR ALL 3 LINEAGES (27 PANELS)
// ============================================================================

struct PanelSpec {
    let title: String
    let year: String
    let eq: MathNode
}

struct LineageSpec {
    let id: String
    let filename: String
    let previewBase: String
    let cardHeader: String
    let panels: [PanelSpec]
}

let LINEAGES: [LineageSpec] = [
    // ========================================================================
    // 1. FROM ELEMENTARY RATIOS TO BEAL'S CONJECTURE
    // ========================================================================
    LineageSpec(
        id: "beal",
        filename: "01_From_Elementary_Ratios_to_Beals_Conjecture.mp4",
        previewBase: "fig_01_beal_nine_theories_plate",
        cardHeader: "From elementary ratios to Beal’s Conjecture",
        panels: [
            PanelSpec(title: "Rational Argand clock", year: "1806 / SVH",
                eq: .seq([.it("φ"), .up("("), .it("k"), .up(") = "), .frac(.it("k"), .seq([.it("k"), .up(" + 1")]))])),
            PanelSpec(title: "Weighted AM–GM", year: "1821",
                eq: .seq([
                    .sup(.seq([.up("("), .it("x"), .up("+"), .it("y"), .up(")")]), .seq([.it("x"), .up("+"), .it("y")])),
                    .sup(.seq([.up("("), .it("AB"), .up(")")]), .it("xy")),
                    .up(" ≤ "),
                    .sup(.it("x"), .it("x")), .sup(.it("y"), .it("y")),
                    .sup(.it("C"), .seq([.it("z"), .up("("), .it("x"), .up("+"), .it("y"), .up(")")]))
                ])),
            PanelSpec(title: "Eisenstein norm", year: "1844",
                eq: .seq([
                    .it("N"), .up("("), .it("a"), .up("−"), .it("bω"), .up(") = "),
                    .sup(.it("a"), .up("2")), .up("+"), .it("ab"), .up("+"), .sup(.it("b"), .up("2")),
                    .up(" ≥ "), .frac(.up("3"), .up("4")), .sup(.it("M"), .up("2"))
                ])),
            PanelSpec(title: "Factory EOQ sensitivity", year: "1913",
                eq: .seq([
                    .it("J"), .up("("), .it("k"), .up(") = "),
                    .frac(.up("1"), .up("2")),
                    .up("("), .it("k"), .up(" + "), .sup(.it("k"), .up("−1")), .up(") ≥ 1")
                ])),
            PanelSpec(title: "Little’s Law & SL₂(ℤ)", year: "1961",
                eq: .seq([
                    .sub(.it("M"), .it("φ")), .up(" · "), .sub(.it("M"), .it("μ")), .up(" = "), .it("I"),
                    .up(",  "), .it("μ"), .up("("), .it("φ"), .up("("), .it("k"), .up(")) = "), .it("k")
                ])),
            PanelSpec(title: "Frey–Hellegouarch curve", year: "1985",
                eq: .seq([
                    .it("j"), .up("("), .it("E"), .up(") = "),
                    .frac(.seq([.up("128(2"), .it("J"), .up("+1)"), .sup(.up(""), .up("3"))]), .seq([.it("J"), .up(" + 1")])),
                    .up(" ≥ 1728")
                ])),
            PanelSpec(title: "Function-field Beal k[X]", year: "1981 / Lean 4",
                eq: .seq([
                    .up("deg("), .sup(.it("c"), .it("z")), .up(") < deg rad("), .it("abc"), .up(")")
                ])),
            PanelSpec(title: "Proof-Collision vise", year: "2026 · Lean 4",
                eq: .seq([
                    .subSup(.it("C"), .up("0"), .up("max")),
                    .up(" = "), .sup(.up("10"), .up("110.32")),
                    .up("  (24.56× lift)")
                ])),
            PanelSpec(title: "Integer Beal over ℤ", year: "Open · 2026",
                eq: .seq([
                    .sup(.it("A"), .it("x")), .up(" + "), .sup(.it("B"), .it("y")), .up(" = "), .sup(.it("C"), .it("z")),
                    .up("  (3 twists)")
                ]))
        ]
    ),

    // ========================================================================
    // 2. FROM CARDANO'S CUBIC TO RANK-3 MOTIVES
    // ========================================================================
    LineageSpec(
        id: "motive",
        filename: "02_From_Cardanos_Cubic_to_Rank3_Motives.mp4",
        previewBase: "fig_02_motive_nine_theories_plate",
        cardHeader: "From Cardano’s cubic to Rank-3 motives",
        panels: [
            PanelSpec(title: "Cardano depressed cubic", year: "1545",
                eq: .seq([
                    .sup(.it("m"), .up("3")), .up(" − "), .frac(.up("7"), .up("48")), .it("m"),
                    .up(" + "), .frac(.up("5"), .up("432")), .up(" = 0")
                ])),
            PanelSpec(title: "Vieta clock reciprocity", year: "1615",
                eq: .seq([
                    .it("g′"), .up("("), .sub(.it("z"), .up("1")), .up(") · "),
                    .it("g′"), .up("("), .sub(.it("z"), .up("2")), .up(") = 1")
                ])),
            PanelSpec(title: "Euler’s ζ(4) spine", year: "1734",
                eq: .seq([
                    .sub(.it("ρ"), .up("1")), .up(" = "),
                    .frac(.up("1"), .up("ζ(4)")), .up(" = "),
                    .frac(.up("90"), .sup(.up("π"), .up("4")))
                ])),
            PanelSpec(title: "Simpson multisection", year: "1759",
                eq: .seq([
                    .up("(1 − "), .frac(.up("1"), .up("16")), .up(")ζ(4) = "),
                    .frac(.sup(.up("π"), .up("4")), .up("96"))
                ])),
            PanelSpec(title: "Clausen’s square lift", year: "1828",
                eq: .seq([
                    .sub(.up(""), .up("2")), .sub(.it("F"), .up("1")),
                    .up("("), .frac(.up("1"), .up("12")), .up(","), .frac(.up("5"), .up("12")), .up(";1;"), .it("t"),
                    .sup(.up(")"), .up("2")), .up(" = "),
                    .sub(.up(""), .up("3")), .sub(.it("F"), .up("2")), .up("(…;"), .it("t"), .up(")")
                ])),
            PanelSpec(title: "Dirichlet class number", year: "1839",
                eq: .seq([
                    .it("L"), .up("(1, "), .sub(.it("χ"), .up("−3")), .up(") = "),
                    .frac(.up("π"), .up("3√3")), .up(",  "), .it("h"), .up(" = 1")
                ])),
            PanelSpec(title: "Picard–Fuchs ODE", year: "1866",
                eq: .seq([
                    .up("["), .sup(.it("θ"), .up("3")), .up(" − "), .it("t"),
                    .up("("), .it("θ"), .up("+"), .frac(.up("2"), .up("3")), .up(")("),
                    .it("θ"), .up("+"), .frac(.up("11"), .up("12")), .up(")("),
                    .it("θ"), .up("+"), .frac(.up("17"), .up("12")), .up(")]"), .it("G"), .up(" = 0")
                ])),
            PanelSpec(title: "PWZ & Planck corridor", year: "1990 / 2026",
                eq: .seq([
                    .up("0.7892 < "),
                    .frac(.seq([.it("G"), .up("("), .it("t"), .up(") − 1")]), .seq([.it("μ"), .up("("), .it("t"), .up(")")])),
                    .up(" < "), .frac(.up("187"), .up("216"))
                ])),
            PanelSpec(title: "Rank-3 Frobenius traces", year: "Open · 2026",
                eq: .seq([
                    .sub(.it("a"), .it("p")), .up("("), .sub(.it("M"), .up("3")),
                    .up(") ≡ Tr(Frob"), .sub(.up(""), .it("p")), .up(") (mod 13)")
                ]))
        ]
    ),

    // ========================================================================
    // 3. FROM MÖBIUS CLOCKS TO THE CRITICAL LINE
    // ========================================================================
    LineageSpec(
        id: "rh",
        filename: "03_From_Mobius_Clocks_to_the_Critical_Line.mp4",
        previewBase: "fig_03_rh_nine_theories_plate",
        cardHeader: "From Möbius clocks to the critical line",
        panels: [
            PanelSpec(title: "Cardano–Jensen shift", year: "1545 / 2019",
                eq: .seq([
                    .sub(.up("Δ"), .up("3")), .up("("), .sub(.it("J"), .up("3")), .up(") > 0  (3 real roots)")
                ])),
            PanelSpec(title: "Euler product", year: "1737",
                eq: .seq([
                    .up("ζ("), .it("s"), .up(") = "),
                    .bigOp("∏", .it("p")),
                    .up("(1 − "), .sup(.it("p"), .seq([.up("−"), .it("s")])), .sup(.up(")"), .up("−1"))
                ])),
            PanelSpec(title: "Simpson strip filter", year: "1759",
                eq: .seq([
                    .it("η"), .up("("), .it("s"), .up(") = (1 − "),
                    .sup(.up("2"), .seq([.up("1−"), .it("s")])),
                    .up(") ζ("), .it("s"), .up(")")
                ])),
            PanelSpec(title: "Argand critical clock", year: "1806 / 1997",
                eq: .seq([
                    .it("g"), .up("("), .it("s"), .up(") = "),
                    .frac(.seq([.it("s"), .up(" − 1")]), .it("s")),
                    .up(",  |"), .it("g"), .up("("), .frac(.up("1"), .up("2")), .up("+"), .it("iγ"), .up(")| = 1")
                ])),
            PanelSpec(title: "Eisenstein order-3 SL₂(ℤ)", year: "1844 / SVH",
                eq: .seq([
                    .sub(.it("M"), .it("g")), .up(" = "), .it("S"), .up("·"), .sub(.it("M"), .it("μ")),
                    .up(",  "), .subSup(.it("M"), .it("g"), .up("3")), .up(" = −"), .it("I")
                ])),
            PanelSpec(title: "Riemann circle inversion", year: "1859",
                eq: .seq([
                    .it("g"), .up("(1 − "), .it("s"), .up(") = "),
                    .frac(.up("1"), .seq([.it("g"), .up("("), .it("s"), .up(")")]))
                ])),
            PanelSpec(title: "EOQ Joukowsky blow-up", year: "1913 / SVH",
                eq: .seq([
                    .it("J"), .up("("), .it("r"), .up(") = "),
                    .frac(.up("1"), .up("2")),
                    .up("("), .it("r"), .up(" + "), .sup(.it("r"), .up("−1")), .up(") > 1")
                ])),
            PanelSpec(title: "Zagier–Sarnak & Li λₙ", year: "1981 / 1997",
                eq: .seq([
                    .sub(.it("λ"), .it("n")), .up(" = "),
                    .bigOp("∑", .it("ρ")),
                    .up("(1 − "), .it("g"), .up("("), .it("ρ"), .sup(.up(")"), .it("n")), .up(") ≥ 0")
                ])),
            PanelSpec(title: "Mertens strip horizon", year: "Open · 2026",
                eq: .seq([
                    .it("M"), .up("("), .it("X"), .up(") = "),
                    .it("O"), .up("("), .sup(.it("X"), .up("1/2+ε")), .up(")")
                ]))
        ]
    )
]

// ============================================================================
// ALL 27 BESPOKE MATHEMATICAL PANEL DIAGRAMS
// ============================================================================

func drawPanelDiagram(_ ctx: CGContext, lineageId: String, idx: Int, bx: CGFloat, by: CGFloat, bw: CGFloat, bh: CGFloat, tau: Double) {
    let cx = bx + bw * 0.5
    let cy = by + bh * 0.5
    ctx.saveGState()
    ctx.clip(to: CGRect(x: bx - 14, y: by - 14, width: bw + 28, height: bh + 28))

    if lineageId == "beal" {
        let lk = 1.60 * sin(2.0 * Double.pi * tau)
        let k  = exp(lk)
        let u  = k / (k + 1.0)
        let J  = 0.5 * (k + 1.0 / k)
        let jFrey = 128.0 * pow(2.0 * J + 1.0, 3.0) / (J + 1.0)

        switch idx {
        case 0:
            // 1. Rational Argand Clock
            let R = min(bw, bh) * 0.375
            ctx.setFillColor(Pal.blueLight)
            ctx.addEllipse(in: CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2))
            ctx.fillPath()
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.6)
            ctx.addEllipse(in: CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2))
            ctx.strokePath()
            // Gold reciprocal mirror diameter
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.6)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx, y: cy - R - 8))
            ctx.addLine(to: CGPoint(x: cx, y: cy + R + 8))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            let ang = Double.pi * (0.12 + 0.76 * (1.0 - u))
            let px = cx + R * CGFloat(cos(ang))
            let py = cy - R * CGFloat(sin(ang))
            let mx = cx - R * CGFloat(cos(ang))
            // Spoke
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx, y: cy))
            ctx.addLine(to: CGPoint(x: px, y: py))
            ctx.strokePath()
            // Bezel-Barrier Tangent
            let tx = CGFloat(sin(ang)), ty = CGFloat(cos(ang))
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(2.4)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: px - tx * 40, y: py - ty * 40))
            ctx.addLine(to: CGPoint(x: px + tx * 40, y: py + ty * 40))
            ctx.strokePath()
            drawDot(ctx, mx, py, r: 5.0, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            drawDot(ctx, cx, cy, r: 4.0, fill: Pal.header)
            drawRedParticle(ctx, px, py)
            drawText(ctx, "1/k", x: mx + (mx <= px ? -9 : 9), y: py - 9, font: fontAxis, color: Pal.gold, align: mx <= px ? .right : .left)
            drawText(ctx, "φ(k)", x: px + (px >= mx ? 9 : -9), y: py - 9, font: fontAxis, color: Pal.header, align: px >= mx ? .left : .right)

        case 1:
            // 2. Weighted AM-GM envelope u^(1/3)(1-u)^(1/4)
            let x0 = bx + 20, x1 = bx + bw - 16, y0 = by + bh - 18, y1 = by + 16
            drawAxes(ctx, cx: x0, cy: y0, xMin: x0 - 5, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "u")
            let f: (Double) -> Double = { uu in pow(uu, 1.0/3.0) * pow(1.0 - uu, 1.0/4.0) }
            let uStar = 4.0 / 7.0
            let fMax = f(uStar)
            // Shaded region
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: y0))
            for i in 0...100 {
                let uu = Double(i) / 100.0
                let xx = x0 + CGFloat(uu) * (x1 - x0)
                let yy = y0 - CGFloat(f(uu) / fMax) * (y0 - y1 - 12)
                ctx.addLine(to: CGPoint(x: xx, y: yy))
            }
            ctx.addLine(to: CGPoint(x: x1, y: y0))
            ctx.closePath()
            ctx.setFillColor(Pal.blueFill)
            ctx.fillPath()
            // Blue curve
            ctx.beginPath()
            for i in 0...100 {
                let uu = Double(i) / 100.0
                let xx = x0 + CGFloat(uu) * (x1 - x0)
                let yy = y0 - CGFloat(f(uu) / fMax) * (y0 - y1 - 12)
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.strokePath()
            // Gold peak at u* = 4/7
            let xs = x0 + CGFloat(uStar) * (x1 - x0)
            let ys = y0 - (y0 - y1 - 12)
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.8)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: xs, y: y0))
            ctx.addLine(to: CGPoint(x: xs, y: ys))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            drawDot(ctx, xs, ys, r: 5.5, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            drawText(ctx, "u*", x: xs, y: y0 + 15, font: fontAxis, color: Pal.gold, align: .center)
            let px = x0 + CGFloat(u) * (x1 - x0)
            let py = y0 - CGFloat(f(u) / fMax) * (y0 - y1 - 12)
            drawRedParticle(ctx, px, py)

        case 2:
            // 3. Eisenstein Norm N(a - b*omega) >= 3/4 M^2
            let ox = cx - 14, oy = cy + 8
            let sc = min(bw, bh) * 0.44
            // Gold lower-bound disk r = sqrt(3)/2
            let rFloor = sc * CGFloat(sqrt(3.0) * 0.5)
            ctx.setFillColor(Pal.goldLight)
            ctx.addEllipse(in: CGRect(x: ox - rFloor, y: oy - rFloor, width: rFloor * 2, height: rFloor * 2))
            ctx.fillPath()
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.9)
            ctx.addEllipse(in: CGRect(x: ox - rFloor, y: oy - rFloor, width: rFloor * 2, height: rFloor * 2))
            ctx.strokePath()
            // Outer dashed unit arc
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.setStrokeColor(Pal.blueMid)
            ctx.setLineWidth(1.4)
            ctx.beginPath()
            ctx.addArc(center: CGPoint(x: ox, y: oy), radius: sc, startAngle: -CGFloat.pi * 0.45, endAngle: 0.2, clockwise: false)
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            let p0x = ox + sc, p0y = oy
            let p1x = ox + 0.5 * sc, p1y = oy - CGFloat(sqrt(3.0) * 0.5) * sc
            // Chord
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: p0x, y: p0y))
            ctx.addLine(to: CGPoint(x: p1x, y: p1y))
            ctx.strokePath()
            let px = p0x + CGFloat(u) * (p1x - p0x)
            let py = p0y + CGFloat(u) * (p1y - p0y)
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.9)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: ox, y: oy))
            ctx.addLine(to: CGPoint(x: px, y: py))
            ctx.strokePath()
            drawDot(ctx, ox, oy, r: 4.0, fill: Pal.header)
            drawDot(ctx, p0x, p0y, r: 4.5, fill: Pal.blue)
            drawDot(ctx, p1x, p1y, r: 4.5, fill: Pal.blue)
            drawRedParticle(ctx, px, py)
            drawText(ctx, "1", x: p0x + 8, y: p0y + 4, font: fontAxis, color: Pal.header, align: .left)
            drawText(ctx, "−ω̄", x: p1x + 12, y: p1y - 14, font: fontAxis, color: Pal.header, align: .left)

        case 3:
            // 4. Factory EOQ Joukowsky Sensitivity J(k) >= 1
            let x0 = bx + 18, x1 = bx + bw - 18, y0 = by + bh - 18, y1 = by + 16
            drawAxes(ctx, cx: cx, cy: y0, xMin: x0, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "ln k", lblY: "J")
            let maxLK = 1.85
            let mapX: (Double) -> CGFloat = { v in cx + CGFloat(v / maxLK) * (bw * 0.42) }
            let mapY: (Double) -> CGFloat = { jv in y0 - CGFloat((jv - 0.6) / 2.9) * (y0 - y1) }
            let yFloor = mapY(1.0)
            ctx.setFillColor(Pal.goldLight)
            ctx.fill(CGRect(x: x0, y: yFloor, width: x1 - x0, height: y0 - yFloor))
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.8)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: yFloor))
            ctx.addLine(to: CGPoint(x: x1, y: yFloor))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            ctx.beginPath()
            for i in 0...100 {
                let v = -maxLK + 2.0 * maxLK * Double(i) / 100.0
                let xx = mapX(v), yy = mapY(cosh(v))
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.strokePath()
            let px = mapX(lk), py = mapY(J)
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(2.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: px, y: yFloor))
            ctx.addLine(to: CGPoint(x: px, y: py))
            ctx.strokePath()
            drawDot(ctx, cx, yFloor, r: 5.0, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            drawRedParticle(ctx, px, py)

        case 4:
            // 5. Little's Law & SL2(Z) Dual-Domain Bijection
            let lx = bx + bw * 0.24, rx = bx + bw * 0.76
            let yTop = by + 20, yBot = by + bh - 20
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(3.6)
            ctx.setLineCap(.round)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: lx, y: yBot))
            ctx.addLine(to: CGPoint(x: lx, y: yTop))
            ctx.strokePath()
            drawArrow(ctx, x1: rx, y1: yBot, x2: rx, y2: yTop - 5, color: Pal.blue, lw: 3.6, head: 9)
            for uu in [0.2, 0.35, 0.5, 0.65, 0.8] {
                let kk = uu / (1.0 - uu)
                let yL = yBot - CGFloat(uu) * (yBot - yTop)
                let yR = yBot - CGFloat(log(kk + 1.0) / log(8.0)) * (yBot - yTop)
                ctx.beginPath()
                ctx.move(to: CGPoint(x: lx, y: yL))
                ctx.addCurve(to: CGPoint(x: rx, y: yR), control1: CGPoint(x: cx, y: yL), control2: CGPoint(x: cx, y: yR))
                ctx.setStrokeColor(Pal.faint)
                ctx.setLineWidth(1.5)
                ctx.strokePath()
            }
            let yL = yBot - CGFloat(u) * (yBot - yTop)
            let yR = yBot - CGFloat(min(0.96, max(0.04, log(k + 1.0) / log(8.0)))) * (yBot - yTop)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: lx, y: yL))
            ctx.addCurve(to: CGPoint(x: rx, y: yR), control1: CGPoint(x: cx, y: yL), control2: CGPoint(x: cx, y: yR))
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.9)
            ctx.strokePath()
            drawDot(ctx, lx, yL, r: 6.5, fill: Pal.gold, stroke: Pal.white, lw: 1.5)
            drawRedParticle(ctx, rx, yR)
            drawText(ctx, "φ ∈ (0,1)", x: lx, y: yBot + 15, font: fontSmallLbl, color: Pal.gold, align: .center)
            drawText(ctx, "μ ∈ (0,∞)", x: rx, y: yBot + 15, font: fontSmallLbl, color: Pal.blue, align: .center)

        case 5:
            // 6. Frey-Hellegouarch curve j >= 1728
            let x0 = bx + 18, x1 = bx + bw - 18, y0 = by + bh - 18, y1 = by + 16
            drawAxes(ctx, cx: cx, cy: y0, xMin: x0, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "ln k", lblY: "log j")
            let maxLK = 1.85
            let mapX: (Double) -> CGFloat = { v in cx + CGFloat(v / maxLK) * (bw * 0.42) }
            let mapY: (Double) -> CGFloat = { jv in y0 - CGFloat((log10(jv) - 2.95) / 1.95) * (y0 - y1) }
            let yCM = mapY(1728.0)
            ctx.setFillColor(Pal.goldLight)
            ctx.fill(CGRect(x: x0, y: yCM, width: x1 - x0, height: y0 - yCM))
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.8)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: yCM))
            ctx.addLine(to: CGPoint(x: x1, y: yCM))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            ctx.beginPath()
            for i in 0...100 {
                let v = -maxLK + 2.0 * maxLK * Double(i) / 100.0
                let jv = 128.0 * pow(2.0 * cosh(v) + 1.0, 3.0) / (cosh(v) + 1.0)
                let xx = mapX(v), yy = mapY(jv)
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.strokePath()
            drawDot(ctx, cx, yCM, r: 5.0, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            drawRedParticle(ctx, mapX(lk), mapY(jFrey))
            drawText(ctx, "1728 CM", x: x0 + 4, y: yCM - 5, font: fontSmallLbl, color: Pal.gold, align: .left)

        case 6:
            // 7. Function-Field Beal k[X]: Mason-Stothers contradiction
            let x0 = bx + 22, x1 = bx + bw - 18, y0 = by + bh - 18, y1 = by + 16
            drawAxes(ctx, cx: x0, cy: y0, xMin: x0 - 5, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "deg")
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: y0))
            ctx.addLine(to: CGPoint(x: x1, y: y1 + 10))
            ctx.addLine(to: CGPoint(x: x1, y: y0))
            ctx.closePath()
            ctx.setFillColor(Pal.goldLight)
            ctx.fillPath()
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(2.4)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: y0))
            ctx.addLine(to: CGPoint(x: x1, y: y1 + 10))
            ctx.strokePath()
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.9)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: y0))
            ctx.addLine(to: CGPoint(x: x1, y: y0 - 0.72 * (y0 - y1 - 10)))
            ctx.strokePath()
            let bounce = abs(sin(Double.pi * tau))
            let px = x0 + CGFloat(0.06 + 0.72 * bounce) * (x1 - x0)
            let py = y0 - CGFloat(0.06 + 0.72 * bounce) * 0.72 * (y0 - y1 - 10)
            let pyCap = y0 - CGFloat(0.06 + 0.72 * bounce) * (y0 - y1 - 10)
            ctx.setLineDash(phase: 0, lengths: [3, 3])
            ctx.setStrokeColor(Pal.red)
            ctx.setLineWidth(1.8)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: px, y: py))
            ctx.addLine(to: CGPoint(x: px, y: pyCap))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            drawRedParticle(ctx, px, py)
            drawText(ctx, "deg = 0 only", x: x0 + 8, y: y1 + 14, font: fontSmallLbl, color: Pal.blue, align: .left)

        case 7:
            // 8. Proof-Collision Dual-Jaw Vise
            let x0 = bx + 20, x1 = bx + bw - 20, yTop = by + 16, yBot = by + bh - 16
            let squeeze = 0.5 - 0.5 * cos(2.0 * Double.pi * tau)
            let floorY = yBot - CGFloat(0.18 + 0.28 * squeeze) * (yBot - yTop)
            let ceilY  = yTop + CGFloat(0.18 + 0.28 * squeeze) * (yBot - yTop)
            // Lower blue hardware jaw
            ctx.setFillColor(Pal.blueFill)
            ctx.fill(CGRect(x: x0, y: floorY, width: x1 - x0, height: yBot - floorY))
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: floorY))
            ctx.addLine(to: CGPoint(x: x1, y: floorY))
            ctx.strokePath()
            // Upper gold Szpiro jaw
            ctx.setFillColor(Pal.goldFill)
            ctx.fill(CGRect(x: x0, y: yTop, width: x1 - x0, height: ceilY - yTop))
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(3.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: ceilY))
            ctx.addLine(to: CGPoint(x: x1, y: ceilY))
            ctx.strokePath()
            drawArrow(ctx, x1: x0 + 16, y1: yBot - 5, x2: x0 + 16, y2: floorY + 5, color: Pal.blue, lw: 2.0, head: 6.5)
            drawArrow(ctx, x1: x1 - 16, y1: yTop + 5, x2: x1 - 16, y2: ceilY - 5, color: Pal.gold, lw: 2.0, head: 6.5)
            drawText(ctx, "Gen-8 Floor (10⁵⁴)", x: cx + 8, y: yBot - 5, font: fontSmallLbl, color: Pal.blue, align: .center)
            drawText(ctx, "AM–GM Szpiro (10¹¹⁰·³²)", x: cx - 8, y: yTop + 13, font: fontSmallLbl, color: Pal.gold, align: .center)
            let py = (floorY + ceilY) * 0.5
            let px = cx + CGFloat((1.0 - squeeze * 0.85) * 40.0 * sin(4.0 * Double.pi * tau))
            drawRedParticle(ctx, px, py)

        default:
            // 9. Integer Beal over Z (Stochastic 3-Twist Density — Exact @matheorems Panel 9 Analog!)
            let x0 = bx + 18, x1 = bx + bw - 16, y0 = by + bh - 18, y1 = by + 18
            drawAxes(ctx, cx: x0, cy: y0, xMin: x0 - 4, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "twists", lblY: "ρ")
            let lobeFn: (Double) -> Double = { s in
                exp(-pow((s - 0.20) / 0.085, 2.0))
                + 0.92 * exp(-pow((s - 0.50) / 0.085, 2.0))
                + 0.96 * exp(-pow((s - 0.80) / 0.085, 2.0))
            }
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: y0))
            for i in 0...120 {
                let s = Double(i) / 120.0
                let xx = x0 + CGFloat(s) * (x1 - x0)
                let yy = y0 - CGFloat(lobeFn(s)) * (y0 - y1 - 8)
                ctx.addLine(to: CGPoint(x: xx, y: yy))
            }
            ctx.addLine(to: CGPoint(x: x1, y: y0))
            ctx.closePath()
            ctx.setFillColor(Pal.blueFill)
            ctx.fillPath()
            ctx.beginPath()
            for i in 0...120 {
                let s = Double(i) / 120.0
                let xx = x0 + CGFloat(s) * (x1 - x0)
                let yy = y0 - CGFloat(lobeFn(s)) * (y0 - y1 - 8)
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.9)
            ctx.strokePath()
            let step = floor(tau * 24.0)
            for j in 0..<42 {
                let s = hash01(Double(j) * 17.0 + step * 3.1)
                let h = hash01(Double(j) * 31.0 + step * 5.7) * lobeFn(s)
                if h > 0.06 {
                    drawDot(ctx, x0 + CGFloat(s) * (x1 - x0), y0 - CGFloat(h) * (y0 - y1 - 8), r: 2.3, fill: Pal.blueMid)
                }
            }
            let centers = [0.20, 0.50, 0.80]
            let chosen = centers[Int(hash01(step * 11.3 + 4.2) * 3.0) % 3]
            let jitter = (hash01(step * 7.7 + 1.9) - 0.5) * 0.11
            let rs = max(0.06, min(0.94, chosen + jitter))
            let ry = (0.18 + 0.68 * hash01(step * 19.1)) * lobeFn(rs)
            drawRedParticle(ctx, x0 + CGFloat(rs) * (x1 - x0), y0 - CGFloat(ry) * (y0 - y1 - 8))
        }

    } else if lineageId == "motive" {
        let t = 0.08 + 0.84 * (0.5 - 0.5 * cos(2.0 * Double.pi * tau))

        switch idx {
        case 0:
            // 1. Cardano Depressed Cubic m^3 - 7/48 m + 5/432 = 0
            let x0 = bx + 16, x1 = bx + bw - 16, yTop = by + 16, yBot = by + bh - 16
            drawAxes(ctx, cx: cx, cy: cy, xMin: x0, xMax: x1, yMin: yTop, yMax: yBot, lblX: "m")
            let mapX: (Double) -> CGFloat = { m in cx + CGFloat(m / 0.62) * (bw * 0.43) }
            let mapY: (Double) -> CGFloat = { v in cy - CGFloat(v / 0.095) * (bh * 0.42) }
            ctx.beginPath()
            for i in 0...100 {
                let m = -0.58 + 1.16 * Double(i) / 100.0
                let val = m*m*m - (7.0/48.0)*m + 5.0/432.0
                let xx = mapX(m), yy = mapY(val)
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.strokePath()
            for r in [-5.0/12.0, 1.0/12.0, 1.0/3.0] {
                drawDot(ctx, mapX(r), cy, r: 5.0, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            }
            let curM = -0.48 + 0.96 * t
            let curV = curM*curM*curM - (7.0/48.0)*curM + 5.0/432.0
            drawRedParticle(ctx, mapX(curM), mapY(curV))

        case 1:
            // 2. Vieta Clock Reciprocity g'(z1) g'(z2) = 1
            let R = min(bw, bh) * 0.375
            ctx.setFillColor(Pal.blueLight)
            ctx.addEllipse(in: CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2))
            ctx.fillPath()
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.6)
            ctx.addEllipse(in: CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2))
            ctx.strokePath()
            let ang = Double.pi * (0.14 + 0.72 * t)
            let x1 = cx + R * CGFloat(cos(ang)), y1 = cy - R * CGFloat(sin(ang))
            let x2 = cx - R * CGFloat(cos(ang)), y2 = cy + R * CGFloat(sin(ang))
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(2.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x1, y: y1))
            ctx.addLine(to: CGPoint(x: x2, y: y2))
            ctx.strokePath()
            let tx = CGFloat(sin(ang)), ty = CGFloat(cos(ang))
            ctx.setStrokeColor(Pal.blueMid)
            ctx.setLineWidth(2.1)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x1 - tx*32, y: y1 - ty*32))
            ctx.addLine(to: CGPoint(x: x1 + tx*32, y: y1 + ty*32))
            ctx.move(to: CGPoint(x: x2 - tx*32, y: y2 - ty*32))
            ctx.addLine(to: CGPoint(x: x2 + tx*32, y: y2 + ty*32))
            ctx.strokePath()
            drawDot(ctx, cx, cy, r: 4.0, fill: Pal.header)
            drawDot(ctx, x2, y2, r: 5.5, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            drawRedParticle(ctx, x1, y1)
            let lblR = R + 16
            drawText(ctx, "z₁", x: cx + lblR * CGFloat(cos(ang)), y: cy - lblR * CGFloat(sin(ang)) + 4, font: fontAxis, color: Pal.header, align: .center)
            drawText(ctx, "z₂", x: cx - lblR * CGFloat(cos(ang)), y: cy + lblR * CGFloat(sin(ang)) + 4, font: fontAxis, color: Pal.gold, align: .center)

        case 2:
            // 3. Euler's zeta(4) Primitive Lattice
            let maxR = min(bw, bh) * 0.42
            let curR = maxR * CGFloat(0.28 + 0.68 * t)
            ctx.setFillColor(Pal.blueLight)
            ctx.addEllipse(in: CGRect(x: cx - curR, y: cy - curR, width: curR * 2, height: curR * 2))
            ctx.fillPath()
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.5)
            ctx.addEllipse(in: CGRect(x: cx - curR, y: cy - curR, width: curR * 2, height: curR * 2))
            ctx.strokePath()
            let step: CGFloat = 17
            for ix in -4...4 {
                for iy in -4...4 {
                    if ix == 0 && iy == 0 { continue }
                    let px = cx + CGFloat(ix) * step, py = cy + CGFloat(iy) * step
                    let dist = hypot(px - cx, py - cy)
                    if dist <= maxR + 3 {
                        let inside = dist <= curR
                        let prim = (abs(ix) % 2 != 0 || abs(iy) % 2 != 0)
                        drawDot(ctx, px, py, r: inside ? 2.8 : 1.9, fill: inside ? (prim ? Pal.blue : Pal.gold) : Pal.faint)
                    }
                }
            }
            let rimAng = 2.0 * Double.pi * tau
            drawRedParticle(ctx, cx + curR * CGFloat(cos(rimAng)), cy - curR * CGFloat(sin(rimAng)))

        case 3:
            // 4. Simpson Multisection (1 - 1/16) zeta(4) = pi^4/96
            let x0 = bx + 20, x1 = bx + bw - 16, y0 = by + bh - 20, y1 = by + 18
            drawAxes(ctx, cx: x0, cy: y0, xMin: x0 - 4, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "n")
            let N = 8
            let barW = (x1 - x0 - 16) / CGFloat(N)
            let activeIdx = Int(floor(tau * Double(N))) % N
            for i in 1...N {
                let isEven = (i % 2 == 0)
                let hVal = pow(1.0 / Double(i), 0.75) * Double(y0 - y1 - 14)
                let bxBar = x0 + 8 + CGFloat(i - 1) * barW
                let yBar = y0 - CGFloat(hVal)
                ctx.setFillColor(isEven ? Pal.goldFill : Pal.blueFill)
                ctx.fill(CGRect(x: bxBar + 2, y: yBar, width: barW - 5, height: CGFloat(hVal)))
                ctx.setStrokeColor(isEven ? Pal.gold : Pal.blue)
                ctx.setLineWidth(isEven ? 1.5 : 2.1)
                ctx.stroke(CGRect(x: bxBar + 2, y: yBar, width: barW - 5, height: CGFloat(hVal)))
                if i - 1 == activeIdx {
                    drawRedParticle(ctx, bxBar + barW * 0.5, yBar)
                }
            }
            drawText(ctx, "odd 15/16", x: x1 - 4, y: y1 + 12, font: fontSmallLbl, color: Pal.blue, align: .right)
            drawText(ctx, "even 1/16", x: x1 - 4, y: y1 + 26, font: fontSmallLbl, color: Pal.gold, align: .right)

        case 4:
            // 5. Clausen's Square Lift 2F1^2 = 3F2
            let x0 = bx + 20, x1 = bx + bw - 16, y0 = by + bh - 18, y1 = by + 16
            drawAxes(ctx, cx: x0, cy: y0, xMin: x0 - 4, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "t")
            let f21: (Double) -> Double = { tt in 1.0 + 0.035*tt + 0.028*tt*tt + 0.025*pow(tt, 3.0) + 0.08*pow(tt, 5.0) }
            let mapY: (Double) -> CGFloat = { v in y0 - CGFloat((v - 0.96) / 0.44) * (y0 - y1 - 8) }
            // Shaded gap between 2F1 and 3F2
            ctx.beginPath()
            for i in 0...80 {
                let tt = 0.94 * Double(i) / 80.0
                let xx = x0 + CGFloat(tt) * (x1 - x0), yy = mapY(pow(f21(tt), 2.0))
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            for i in stride(from: 80, through: 0, by: -1) {
                let tt = 0.94 * Double(i) / 80.0
                ctx.addLine(to: CGPoint(x: x0 + CGFloat(tt) * (x1 - x0), y: mapY(f21(tt))))
            }
            ctx.closePath()
            ctx.setFillColor(Pal.goldLight)
            ctx.fillPath()
            // Gold 2F1 curve
            ctx.beginPath()
            for i in 0...80 {
                let tt = 0.94 * Double(i) / 80.0
                let xx = x0 + CGFloat(tt) * (x1 - x0), yy = mapY(f21(tt))
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(2.4)
            ctx.strokePath()
            // Royal blue 3F2 = 2F1^2 curve
            ctx.beginPath()
            for i in 0...80 {
                let tt = 0.94 * Double(i) / 80.0
                let xx = x0 + CGFloat(tt) * (x1 - x0), yy = mapY(pow(f21(tt), 2.0))
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.strokePath()
            let tx = x0 + CGFloat(t) * (x1 - x0)
            let yLow = mapY(f21(t)), yHi = mapY(pow(f21(t), 2.0))
            drawArrow(ctx, x1: tx, y1: yLow, x2: tx, y2: yHi + 7, color: Pal.gold, lw: 1.9, head: 6)
            drawDot(ctx, tx, yLow, r: 4.5, fill: Pal.gold, stroke: Pal.white, lw: 1.3)
            drawRedParticle(ctx, tx, yHi)

        case 5:
            // 6. Dirichlet Class Number L(1, chi_-3) = pi / (3 sqrt 3)
            let x0 = bx + 20, x1 = bx + bw - 16, y0 = by + bh - 18, y1 = by + 18
            drawAxes(ctx, cx: x0, cy: y0, xMin: x0 - 4, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "N")
            let target = Double.pi / (3.0 * sqrt(3.0))
            let mapY: (Double) -> CGFloat = { v in y0 - CGFloat((v - 0.35) / 0.72) * (y0 - y1 - 8) }
            let yTarg = mapY(target)
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(2.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: yTarg))
            ctx.addLine(to: CGPoint(x: x1, y: yTarg))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            var sum = 0.0
            var pts: [(CGFloat, CGFloat)] = []
            for n in 1...18 {
                let chi: Double = (n % 3 == 1) ? 1.0 : ((n % 3 == 2) ? -1.0 : 0.0)
                sum += chi / Double(n)
                pts.append((x0 + CGFloat(Double(n) / 18.0) * (x1 - x0), mapY(sum)))
            }
            ctx.beginPath()
            for (i, pt) in pts.enumerated() {
                if i == 0 { ctx.move(to: CGPoint(x: pt.0, y: pt.1)) }
                else { ctx.addLine(to: CGPoint(x: pt.0, y: pt.1)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.6)
            ctx.strokePath()
            let fIdx = t * Double(pts.count - 1)
            let i0 = Int(floor(fIdx)), i1 = min(pts.count - 1, i0 + 1)
            let frac = CGFloat(fIdx - Double(i0))
            let rx = pts[i0].0 + frac * (pts[i1].0 - pts[i0].0)
            let ry = pts[i0].1 + frac * (pts[i1].1 - pts[i0].1)
            drawRedParticle(ctx, rx, ry)
            drawText(ctx, "π/3√3", x: x1 - 4, y: y1 + 14, font: fontAxis, color: Pal.gold, align: .right)

        case 6:
            // 7. Picard-Fuchs ODE MUM(0) Concentric Monodromy Wavefronts (mirrors @matheorems Panel 7!)
            let maxR = min(bw, bh) * 0.43
            for k in 1...5 {
                let r = maxR * CGFloat(k) / 5.0
                if k == 2 || k == 4 {
                    ctx.setFillColor(k == 2 ? Pal.goldFill : Pal.blueLight)
                    ctx.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                    ctx.fillPath()
                }
                ctx.setStrokeColor(k % 2 == 0 ? Pal.gold : Pal.blue)
                ctx.setLineWidth(k == 5 ? 2.5 : 1.7)
                ctx.addEllipse(in: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
                ctx.strokePath()
            }
            let ang = -Double.pi * 0.30 + 2.0 * Double.pi * tau
            let rad = maxR * CGFloat(0.24 + 0.66 * t)
            let px = cx + rad * CGFloat(cos(ang)), py = cy - rad * CGFloat(sin(ang))
            ctx.setStrokeColor(Pal.red)
            ctx.setLineWidth(2.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx, y: cy))
            ctx.addLine(to: CGPoint(x: px, y: py))
            ctx.strokePath()
            drawDot(ctx, cx, cy, r: 4.5, fill: Pal.header)
            drawRedParticle(ctx, px, py)

        case 7:
            // 8. PWZ & Planck Monotone Corridor
            let x0 = bx + 20, x1 = bx + bw - 16, y0 = by + bh - 18, y1 = by + 18
            drawAxes(ctx, cx: x0, cy: y0, xMin: x0 - 4, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "t")
            let mapY: (Double) -> CGFloat = { v in y0 - CGFloat((v - 0.72) / 0.20) * (y0 - y1 - 8) }
            let yHi = mapY(187.0 / 216.0), yLo = mapY(0.7892)
            ctx.setFillColor(Pal.goldLight)
            ctx.fill(CGRect(x: x0, y: yHi, width: x1 - x0, height: yLo - yHi))
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.8)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: yHi)); ctx.addLine(to: CGPoint(x: x1, y: yHi))
            ctx.move(to: CGPoint(x: x0, y: yLo)); ctx.addLine(to: CGPoint(x: x1, y: yLo))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            let ratio: (Double) -> Double = { tt in (187.0/216.0) - 0.0766 * pow(tt, 0.85) }
            ctx.beginPath()
            for i in 0...80 {
                let tt = Double(i) / 80.0
                let xx = x0 + CGFloat(tt) * (x1 - x0), yy = mapY(ratio(tt))
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.strokePath()
            drawRedParticle(ctx, x0 + CGFloat(t) * (x1 - x0), mapY(ratio(t)))
            drawText(ctx, "187/216", x: x1 - 4, y: yHi - 5, font: fontSmallLbl, color: Pal.gold, align: .right)
            drawText(ctx, "0.7892", x: x1 - 4, y: yLo + 13, font: fontSmallLbl, color: Pal.gold, align: .right)

        default:
            // 9. Rank-3 Frobenius Traces (Stochastic mod-13 Distribution)
            let x0 = bx + 18, x1 = bx + bw - 16, y0 = by + bh - 18, y1 = by + 18
            drawAxes(ctx, cx: x0, cy: y0, xMin: x0 - 4, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "aₚ", lblY: "P")
            let density: (Double) -> Double = { s in
                0.85 * exp(-pow((s - 0.22) / 0.11, 2.0))
                + 1.00 * exp(-pow((s - 0.50) / 0.10, 2.0))
                + 0.85 * exp(-pow((s - 0.78) / 0.11, 2.0))
            }
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: y0))
            for i in 0...100 {
                let s = Double(i) / 100.0
                ctx.addLine(to: CGPoint(x: x0 + CGFloat(s) * (x1 - x0), y: y0 - CGFloat(density(s)) * (y0 - y1 - 8)))
            }
            ctx.addLine(to: CGPoint(x: x1, y: y0))
            ctx.closePath()
            ctx.setFillColor(Pal.blueFill)
            ctx.fillPath()
            ctx.beginPath()
            for i in 0...100 {
                let s = Double(i) / 100.0
                let xx = x0 + CGFloat(s) * (x1 - x0), yy = y0 - CGFloat(density(s)) * (y0 - y1 - 8)
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.9)
            ctx.strokePath()
            let step = floor(tau * 24.0)
            for j in 0..<40 {
                let s = hash01(Double(j) * 23.0 + step * 4.3)
                let h = hash01(Double(j) * 41.0 + step * 7.1) * density(s)
                if h > 0.06 {
                    drawDot(ctx, x0 + CGFloat(s) * (x1 - x0), y0 - CGFloat(h) * (y0 - y1 - 8), r: 2.3, fill: Pal.blueMid)
                }
            }
            let rs = 0.10 + 0.80 * hash01(step * 17.3 + 2.7)
            let ry = (0.16 + 0.74 * hash01(step * 9.9 + 6.1)) * density(rs)
            drawRedParticle(ctx, x0 + CGFloat(rs) * (x1 - x0), y0 - CGFloat(ry) * (y0 - y1 - 8))
        }

    } else {
        // ====================================================================
        // 3. FROM MÖBIUS CLOCKS TO THE CRITICAL LINE (RH)
        // ====================================================================
        let gamma = 14.13 + 35.0 * (0.5 - 0.5 * cos(2.0 * Double.pi * tau))
        let phi = atan2(-1.0, (gamma*gamma - 0.25) / gamma)

        switch idx {
        case 0:
            // 1. Cardano-Jensen Shift (Hyperbolic cubic, 3 real roots)
            let x0 = bx + 16, x1 = bx + bw - 16, yTop = by + 16, yBot = by + bh - 16
            drawAxes(ctx, cx: cx, cy: cy, xMin: x0, xMax: x1, yMin: yTop, yMax: yBot, lblX: "x")
            let mapX: (Double) -> CGFloat = { x in cx + CGFloat(x / 1.8) * (bw * 0.43) }
            let mapY: (Double) -> CGFloat = { v in cy - CGFloat(v / 2.2) * (bh * 0.42) }
            ctx.beginPath()
            for i in 0...100 {
                let x = -1.65 + 3.30 * Double(i) / 100.0
                let val = x*x*x - 1.75*x
                let xx = mapX(x), yy = mapY(val)
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.strokePath()
            let r3 = sqrt(1.75)
            for r in [-r3, 0.0, r3] {
                drawDot(ctx, mapX(r), cy, r: 5.0, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            }
            let cxVal = 1.48 * sin(2.0 * Double.pi * tau)
            drawRedParticle(ctx, mapX(cxVal), mapY(cxVal*cxVal*cxVal - 1.75*cxVal))

        case 1:
            // 2. Euler Product over Primes in the convergent half-plane Re(s) > 1
            let x0 = bx + 16, x1 = bx + bw - 16, yTop = by + 16, yBot = by + bh - 16
            let xAxisY = x0 + (x1 - x0) * 0.14
            let xOne = x0 + (x1 - x0) * 0.36
            // Shaded half-plane Re(s) > 1 where Euler product converges absolutely
            ctx.setFillColor(Pal.blueLight)
            ctx.fill(CGRect(x: xOne, y: yTop, width: x1 - xOne, height: yBot - yTop))
            drawAxes(ctx, cx: xAxisY, cy: cy, xMin: x0, xMax: x1, yMin: yTop, yMax: yBot, lblX: "σ", lblY: "t")
            // Gold dashed boundary pole-wall at sigma = 1
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(2.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: xOne, y: yTop))
            ctx.addLine(to: CGPoint(x: xOne, y: yBot))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            // Bold royal-blue analytic orbit squarely inside Re(s) > 1
            let ox = xOne + (x1 - xOne) * 0.50
            let oy = cy
            let rx = (x1 - xOne) * 0.31
            let ry = (yBot - yTop) * 0.28
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.6)
            ctx.addEllipse(in: CGRect(x: ox - rx, y: oy - ry, width: rx * 2, height: ry * 2))
            ctx.strokePath()
            // Inner gold harmonic prime-factor ring (representing 1 - p^-s factors)
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.5)
            ctx.addEllipse(in: CGRect(x: ox - rx * 0.52, y: oy - ry * 0.52, width: rx * 1.04, height: ry * 1.04))
            ctx.strokePath()
            // Four crisp prime-factor markers (p = 2, 3, 5, 7) riding smoothly on the inner ring
            for (i, p) in [2, 3, 5, 7].enumerated() {
                let pa = Double(i) * (Double.pi * 0.5) - 2.0 * Double.pi * tau
                let ppx = ox + rx * 0.52 * CGFloat(cos(pa))
                let ppy = oy - ry * 0.52 * CGFloat(sin(pa))
                drawDot(ctx, ppx, ppy, r: p == 2 ? 4.2 : 3.4, fill: p == 2 ? Pal.gold : Pal.blueMid, stroke: Pal.white, lw: 1.0)
            }
            // Crimson red dot riding cleanly ON the bold royal-blue orbit inside Re(s) > 1
            let orbA = 2.0 * Double.pi * tau + Double.pi * 0.22
            let sx = ox + rx * CGFloat(cos(orbA))
            let sy = oy - ry * CGFloat(sin(orbA))
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.6)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: ox, y: oy))
            ctx.addLine(to: CGPoint(x: sx, y: sy))
            ctx.strokePath()
            drawDot(ctx, ox, oy, r: 3.4, fill: Pal.header)
            drawRedParticle(ctx, sx, sy)
            drawText(ctx, "σ = 1", x: xOne + 6, y: yTop + 13, font: fontSmallLbl, color: Pal.gold, align: .left)
            drawText(ctx, "Re(s) > 1", x: x1 - 5, y: yTop + 13, font: fontSmallLbl, color: Pal.blue, align: .right)

        case 2:
            // 3. Simpson Alternating Strip Filter eta(s) = (1 - 2^(1-s)) zeta(s)
            let x0 = bx + 18, x1 = bx + bw - 16, yTop = by + 16, yBot = by + bh - 16
            let xStrip0 = x0 + (x1 - x0) * 0.16, xStrip1 = x0 + (x1 - x0) * 0.80
            ctx.setFillColor(Pal.goldLight)
            ctx.fill(CGRect(x: xStrip0, y: yTop, width: xStrip1 - xStrip0, height: yBot - yTop))
            drawAxes(ctx, cx: xStrip0, cy: cy, xMin: x0, xMax: x1, yMin: yTop, yMax: yBot, lblX: "σ")
            ctx.beginPath()
            for i in 0...90 {
                let s = Double(i) / 90.0
                let xx = xStrip0 + CGFloat(s) * (xStrip1 - xStrip0)
                let yy = cy - CGFloat(sin(s * Double.pi * 4.0 + 2.0 * Double.pi * tau) * exp(-0.4 * s)) * (bh * 0.28)
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.7)
            ctx.strokePath()
            let sx = (xStrip0 + xStrip1) * 0.5
            let sy = cy - CGFloat(sin(2.0 * Double.pi + 2.0 * Double.pi * tau) * exp(-0.2)) * (bh * 0.28)
            ctx.setLineDash(phase: 0, lengths: [3, 3])
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.6)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: sx, y: yTop))
            ctx.addLine(to: CGPoint(x: sx, y: yBot))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            drawRedParticle(ctx, sx, sy)

        case 3:
            // 4. Argand Critical Clock |g(1/2 + i*gamma)| = 1
            let R = min(bw, bh) * 0.375
            ctx.setFillColor(Pal.blueLight)
            ctx.addEllipse(in: CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2))
            ctx.fillPath()
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.8)
            ctx.addEllipse(in: CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2))
            ctx.strokePath()
            drawAxes(ctx, cx: cx, cy: cy, xMin: cx - R - 12, xMax: cx + R + 12, yMin: cy - R - 10, yMax: cy + R + 10)
            let ang = 2.0 * Double.pi * tau + phi
            let px = cx + R * CGFloat(cos(ang)), py = cy - R * CGFloat(sin(ang))
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(2.2)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx, y: cy))
            ctx.addLine(to: CGPoint(x: px, y: py))
            ctx.strokePath()
            drawDot(ctx, cx + R, cy, r: 4.5, fill: Pal.gold, stroke: Pal.white, lw: 1.3)
            drawRedParticle(ctx, px, py)
            drawText(ctx, "|g|=1", x: cx + R - 2, y: cy - R + 12, font: fontSmallLbl, color: Pal.blue, align: .right)

        case 4:
            // 5. Eisenstein Order-3 SL2(Z) Cycle M_g^3 = -I
            let R = min(bw, bh) * 0.365
            ctx.setStrokeColor(Pal.faint)
            ctx.setLineWidth(1.5)
            ctx.addEllipse(in: CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2))
            ctx.strokePath()
            let verts: [(CGFloat, CGFloat)] = (0..<3).map { k in
                let a = -Double.pi * 0.5 + Double(k) * (2.0 * Double.pi / 3.0)
                return (cx + R * CGFloat(cos(a)), cy + R * CGFloat(sin(a)))
            }
            ctx.beginPath()
            ctx.move(to: CGPoint(x: verts[0].0, y: verts[0].1))
            ctx.addLine(to: CGPoint(x: verts[1].0, y: verts[1].1))
            ctx.addLine(to: CGPoint(x: verts[2].0, y: verts[2].1))
            ctx.closePath()
            ctx.setFillColor(Pal.goldLight)
            ctx.fillPath()
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.6)
            ctx.strokePath()
            let seg = tau * 3.0
            let idx0 = Int(floor(seg)) % 3
            let idx1 = (idx0 + 1) % 3
            let f = CGFloat(seg - floor(seg))
            let px = verts[idx0].0 + f * (verts[idx1].0 - verts[idx0].0)
            let py = verts[idx0].1 + f * (verts[idx1].1 - verts[idx0].1)
            for v in verts {
                drawDot(ctx, v.0, v.1, r: 5.5, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            }
            drawRedParticle(ctx, px, py)
            drawText(ctx, "s", x: verts[0].0, y: verts[0].1 - 10, font: fontAxis, color: Pal.header, align: .center)
            drawText(ctx, "g(s)", x: verts[1].0 + 10, y: verts[1].1 + 8, font: fontAxis, color: Pal.header, align: .left)
            drawText(ctx, "g²(s)", x: verts[2].0 - 10, y: verts[2].1 + 8, font: fontAxis, color: Pal.header, align: .right)

        case 5:
            // 6. Riemann Circle Inversion g(1-s) = 1/g(s)
            let R = min(bw, bh) * 0.30
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(2.8)
            ctx.addEllipse(in: CGRect(x: cx - R, y: cy - R, width: R * 2, height: R * 2))
            ctx.strokePath()
            let rTest = 1.0 + 0.42 * sin(2.0 * Double.pi * tau)
            let rInv = 1.0 / rTest
            let ang = 2.0 * Double.pi * tau - Double.pi * 0.25
            let p1x = cx + R * CGFloat(rTest * cos(ang)), p1y = cy - R * CGFloat(rTest * sin(ang))
            let p2x = cx + R * CGFloat(rInv * cos(ang)), p2y = cy - R * CGFloat(rInv * sin(ang))
            ctx.setLineDash(phase: 0, lengths: [4, 4])
            ctx.setStrokeColor(Pal.gold)
            ctx.setLineWidth(1.8)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: cx, y: cy))
            ctx.addLine(to: CGPoint(x: p1x, y: p1y))
            ctx.move(to: CGPoint(x: cx, y: cy))
            ctx.addLine(to: CGPoint(x: p2x, y: p2y))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            drawDot(ctx, cx, cy, r: 4.0, fill: Pal.header)
            drawDot(ctx, p1x, p1y, r: 5.5, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            drawDot(ctx, p2x, p2y, r: 5.5, fill: Pal.blueMid, stroke: Pal.white, lw: 1.4)
            drawRedParticle(ctx, cx + R * CGFloat(cos(ang)), cy - R * CGFloat(sin(ang)))

        case 6:
            // 7. EOQ Joukowsky Blow-Up J(r) > 1
            let x0 = bx + 18, x1 = bx + bw - 18, y0 = by + bh - 18, y1 = by + 16
            drawAxes(ctx, cx: cx, cy: y0, xMin: x0, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "ln r", lblY: "J")
            let mapX: (Double) -> CGFloat = { v in cx + CGFloat(v / 1.4) * (bw * 0.42) }
            let mapY: (Double) -> CGFloat = { jv in y0 - CGFloat((jv - 0.7) / 1.7) * (y0 - y1) }
            let y1Line = mapY(1.0)
            ctx.setFillColor(Pal.goldLight)
            ctx.fill(CGRect(x: x0, y: y1Line, width: x1 - x0, height: y0 - y1Line))
            ctx.beginPath()
            for i in 0...90 {
                let v = -1.3 + 2.6 * Double(i) / 90.0
                let xx = mapX(v), yy = mapY(cosh(v))
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.strokePath()
            let offV = 0.95 * sin(2.0 * Double.pi * tau)
            drawDot(ctx, mapX(offV), mapY(cosh(offV)), r: 5.5, fill: Pal.gold, stroke: Pal.white, lw: 1.4)
            drawRedParticle(ctx, cx, y1Line)
            drawText(ctx, "σ = ½ pin", x: x0 + 6, y: y0 - 5, font: fontSmallLbl, color: Pal.red, align: .left)

        case 7:
            // 8. Zagier-Sarnak & Li Positivity lambda_n >= 0
            let x0 = bx + 20, x1 = bx + bw - 16, y0 = by + bh - 18, y1 = by + 18
            drawAxes(ctx, cx: x0, cy: y0, xMin: x0 - 4, xMax: x1, yMin: y1, yMax: y0 + 5, lblX: "n", lblY: "λₙ")
            let lam: (Double) -> Double = { n in 0.023 * n * log(n + 2.0) }
            let maxL = lam(30.0)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: y0))
            for i in 0...80 {
                let n = 1.0 + 29.0 * Double(i) / 80.0
                ctx.addLine(to: CGPoint(x: x0 + CGFloat((n - 1.0) / 29.0) * (x1 - x0), y: y0 - CGFloat(lam(n) / maxL) * (y0 - y1 - 10)))
            }
            ctx.addLine(to: CGPoint(x: x1, y: y0))
            ctx.closePath()
            ctx.setFillColor(Pal.blueFill)
            ctx.fillPath()
            ctx.beginPath()
            for i in 0...80 {
                let n = 1.0 + 29.0 * Double(i) / 80.0
                let xx = x0 + CGFloat((n - 1.0) / 29.0) * (x1 - x0), yy = y0 - CGFloat(lam(n) / maxL) * (y0 - y1 - 10)
                if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
            }
            ctx.setStrokeColor(Pal.blue)
            ctx.setLineWidth(3.0)
            ctx.strokePath()
            let curN = 1.0 + 29.0 * (0.5 - 0.5 * cos(2.0 * Double.pi * tau))
            drawRedParticle(ctx, x0 + CGFloat((curN - 1.0) / 29.0) * (x1 - x0), y0 - CGFloat(lam(curN) / maxL) * (y0 - y1 - 10))

        default:
            // 9. Mertens Critical-Strip Fluctuation Horizon (Open RH Boundary)
            let x0 = bx + 18, x1 = bx + bw - 16, yTop = by + 16, yBot = by + bh - 16
            drawAxes(ctx, cx: x0, cy: cy, xMin: x0 - 4, xMax: x1, yMin: yTop, yMax: yBot, lblX: "X", lblY: "M")
            let env: (Double) -> CGFloat = { s in CGFloat(sqrt(s)) * (bh * 0.39) }
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x0, y: cy))
            for i in 0...90 {
                let s = Double(i) / 90.0
                ctx.addLine(to: CGPoint(x: x0 + CGFloat(s) * (x1 - x0), y: cy - env(s)))
            }
            for i in stride(from: 90, through: 0, by: -1) {
                let s = Double(i) / 90.0
                ctx.addLine(to: CGPoint(x: x0 + CGFloat(s) * (x1 - x0), y: cy + env(s)))
            }
            ctx.closePath()
            ctx.setFillColor(Pal.blueFill)
            ctx.fillPath()
            for sgn: CGFloat in [-1, 1] {
                ctx.beginPath()
                for i in 0...90 {
                    let s = Double(i) / 90.0
                    let xx = x0 + CGFloat(s) * (x1 - x0), yy = cy + sgn * env(s)
                    if i == 0 { ctx.move(to: CGPoint(x: xx, y: yy)) }
                    else { ctx.addLine(to: CGPoint(x: xx, y: yy)) }
                }
                ctx.setStrokeColor(Pal.blue)
                ctx.setLineWidth(2.5)
                ctx.strokePath()
            }
            let step = floor(tau * 24.0)
            for j in 1...36 {
                let s = Double(j) / 36.0
                let mVal = CGFloat(hash01(Double(j) * 19.3 + step * 2.7) * 2.0 - 1.0) * 0.78 * env(s)
                drawDot(ctx, x0 + CGFloat(s) * (x1 - x0), cy + mVal, r: 2.3, fill: Pal.blueMid)
            }
            let rs = 0.22 + 0.72 * hash01(step * 13.7 + 1.1)
            let rm = CGFloat(hash01(step * 23.1 + 5.5) * 2.0 - 1.0) * 0.74 * env(rs)
            drawRedParticle(ctx, x0 + CGFloat(rs) * (x1 - x0), cy + rm)
        }
    }

    ctx.restoreGState()
}

// ============================================================================
// FULL 1080 x 1350 CARD FRAME RENDERER
// ============================================================================

func renderCardFrame(_ ctx: CGContext, lineage: LineageSpec, tau: Double) {
    ctx.saveGState()
    // Flip Y so (0, 0) is top-left
    ctx.translateBy(x: 0, y: CGFloat(H))
    ctx.scaleBy(x: 1, y: -1)

    // Crisp pure white background
    ctx.setFillColor(Pal.bg)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))

    // Top Editorial Header + SVH Emblem
    drawText(ctx, lineage.cardHeader, x: CGFloat(W) * 0.465, y: 78, font: fontHeader, color: Pal.header, align: .center)
    drawSVHEmblem(ctx, cx: CGFloat(W) - 82, cy: 66)

    // 3 x 3 Open Floating Grid (faithful to @matheorems!)
    let padX: CGFloat = 34
    let topY: CGFloat = 128
    let botPad: CGFloat = 30
    let cellW = (CGFloat(W) - padX * 2) / 3.0
    let cellH = (CGFloat(H) - topY - botPad) / 3.0

    for i in 0..<9 {
        let col = i % 3
        let row = i / 3
        let x = padX + CGFloat(col) * cellW
        let y = topY + CGFloat(row) * cellH
        let p = lineage.panels[i]

        // Crimson panel title + muted gray year
        drawText(ctx, p.title, x: x + cellW * 0.5, y: y + 32, font: fontTitle, color: Pal.title, align: .center)
        drawText(ctx, p.year,  x: x + cellW * 0.5, y: y + 54, font: fontYear,  color: Pal.year,  align: .center)

        // Diagram area
        let dx = x + 16
        let dy = y + 66
        let dw = cellW - 32
        let dh = cellH - 140
        drawPanelDiagram(ctx, lineageId: lineage.id, idx: i, bx: dx, by: dy, bw: dw, bh: dh, tau: tau)

        // Centered LaTeX-grade math equation underneath
        drawCenteredMath(ctx, p.eq, cx: x + cellW * 0.5, baselineY: y + cellH - 30, maxWidth: cellW - 18, baseSize: 17.0)
    }

    ctx.restoreGState()
}

// ============================================================================
// PNG KEYFRAME EXPORTER + H.264 MP4 ENCODER
// ============================================================================

func savePNG(from ctx: CGContext, to url: URL) {
    guard let img = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
        fputs("Failed to create PNG at \(url.path)\n", stderr)
        return
    }
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}

func renderVideo(lineage: LineageSpec, outDir: URL, previewDir: URL) throws {
    let mp4URL = outDir.appendingPathComponent(lineage.filename)
    try? FileManager.default.removeItem(at: mp4URL)

    let writer = try AVAssetWriter(outputURL: mp4URL, fileType: .mp4)
    let videoSettings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: W,
        AVVideoHeightKey: H,
        AVVideoCompressionPropertiesKey: [
            AVVideoAverageBitRateKey: 8_000_000,
            AVVideoMaxKeyFrameIntervalKey: 60,
            AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
        ]
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
    input.expectsMediaDataInRealTime = false

    let sourceAttrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: W,
        kCVPixelBufferHeightKey as String: H
    ]
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: sourceAttrs)
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)

    for frameIdx in 0..<TOTAL_FRAMES {
        while !input.isReadyForMoreMediaData {
            usleep(1_000)
        }
        guard let pool = adaptor.pixelBufferPool else {
            throw NSError(domain: "SVHRender", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing pixelBufferPool"])
        }
        var pbOpt: CVPixelBuffer?
        let status = CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pbOpt)
        guard status == kCVReturnSuccess, let pb = pbOpt else {
            throw NSError(domain: "SVHRender", code: 2, userInfo: [NSLocalizedDescriptionKey: "CVPixelBufferPoolCreatePixelBuffer failed: \(status)"])
        }
        CVPixelBufferLockBaseAddress(pb, [])
        defer { CVPixelBufferUnlockBaseAddress(pb, []) }

        guard let baseAddr = CVPixelBufferGetBaseAddress(pb) else { continue }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pb)
        guard let ctx = CGContext(data: baseAddr, width: W, height: H, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: colorSpace, bitmapInfo: bitmapInfo.rawValue) else {
            continue
        }
        ctx.setShouldAntialias(true)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldSmoothFonts(true)
        ctx.interpolationQuality = .high

        let tau = Double(frameIdx) / Double(TOTAL_FRAMES)
        renderCardFrame(ctx, lineage: lineage, tau: tau)

        // Export crisp t = 2.50 s figure plate directly from the exact rendered video frame
        if frameIdx == 150 {
            savePNG(from: ctx, to: previewDir.appendingPathComponent("\(lineage.previewBase).png"))
        }

        let pts = CMTime(value: CMTimeValue(frameIdx), timescale: FPS)
        adaptor.append(pb, withPresentationTime: pts)
    }

    input.markAsFinished()
    let sem = DispatchSemaphore(value: 0)
    writer.finishWriting { sem.signal() }
    sem.wait()

    if writer.status != .completed {
        throw writer.error ?? NSError(domain: "SVHRender", code: 3, userInfo: [NSLocalizedDescriptionKey: "Writer failed with status \(writer.status.rawValue)"])
    }
    print("OK rendered \(mp4URL.lastPathComponent) (\(TOTAL_FRAMES) frames @ \(FPS)fps)")
}

// ============================================================================
// MAIN
// ============================================================================

let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let outDir = cwd.appendingPathComponent("animations")
let previewDir = cwd.appendingPathComponent("figures")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: previewDir, withIntermediateDirectories: true)

let t0 = Date()
for lin in LINEAGES {
    try renderVideo(lineage: lin, outDir: outDir, previewDir: previewDir)
}
let elapsed = Date().timeIntervalSince(t0)
print(String(format: "ALL 3 VIDEOS RENDERED IN %.2f s", elapsed))
