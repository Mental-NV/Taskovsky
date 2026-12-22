import SwiftUI

/// The four personal project states from Shell.xaml. The drawings are
/// original SwiftUI paths at the common 200-point size.
struct AccountEmptyList: View {
    enum Kind { case inbox, list, notes, completed }
    let kind: Kind
    let ru: Bool
    var availableHeight: CGFloat = 300

    private var heading: String {
        switch kind {
        case .notes: ru ? "Нет заметок" : "No notes"
        case .completed: ru ? "Все задачи выполнены" : "All tasks are completed"
        default: ru ? "Нет задач" : "No tasks"
        }
    }

    private var hint: String {
        switch kind {
        case .inbox: ru ? "Запишите здесь моменты вдохновения" : "Captures all your tasks and ideas"
        case .list: ru ? "Нажмите на поле ввода, чтобы добавить" : "Click the input box to add"
        case .notes: ru ? "Записывай вдохновение и время здесь" : "Record inspiration and time here"
        case .completed: ru ? "Расслабьтесь" : "Take it easy"
        }
    }

    var body: some View {
        // Keep the hint above the account footer in a short window.
        let side = min(200, max(96, availableHeight - 80))
        VStack(spacing: 0) {
            AccountEmptyDrawing(kind: kind).frame(width: side, height: side).accessibilityHidden(true)
            Text(heading).font(.system(size: 14)).frame(minHeight: 20).padding(.top, 2)
                .accessibilityIdentifier("EmptyInboxHeading")
            Text(hint).font(.system(size: 12)).foregroundStyle(.secondary)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 17).padding(.top, 4).padding(.horizontal, 10)
                .accessibilityIdentifier("EmptyInboxHint")
        }.allowsHitTesting(false)
    }
}

private struct AccountEmptyDrawing: View {
    let kind: AccountEmptyList.Kind
    @Environment(\.colorScheme) private var scheme
    private let blue = Color(hex: "#4772FA")
    private let ink = Color(hex: "#1B225E")

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 200, y: size.height / 200)
            let dark = scheme == .dark
            let accent = dark ? Color(hex: "#B7C7FF") : ink
            let wash = dark ? Color.white.opacity(0.06) : Color.black.opacity(0.03)
            let pale = Color(hex: "#E6EBF8")
            func line(_ p: Path, _ color: Color, _ width: CGFloat = 1) {
                context.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            }
            func paint(_ p: Path, _ color: Color, edge: Color? = nil) {
                context.fill(p, with: .color(color))
                if let edge { line(p, edge) }
            }
            func shape(_ points: [(CGFloat, CGFloat)], close: Bool = true) -> Path {
                Path { p in
                    for (i, pair) in points.enumerated() {
                        let point = CGPoint(x: pair.0, y: pair.1)
                        if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
                    }
                    if close { p.closeSubpath() }
                }
            }
            func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat = 2) -> Path {
                Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
            }
            func sparkle(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: Color) {
                let ray: [(CGFloat, CGFloat)] = [(-1,-0.6),(-0.2,-0.4),(0.5,-1),(0.4,-0.1),
                                                (1,0.6),(0.15,0.4),(-0.55,1),(-0.4,0.1)]
                paint(shape(ray.map { (x + size * $0.0, y + size * $0.1) }), color)
            }
            paint(Path { p in
                p.move(to: CGPoint(x: 24, y: 112))
                p.addCurve(to: CGPoint(x: 132, y: 29), control1: CGPoint(x: 5, y: 74), control2: CGPoint(x: 94, y: 35))
                p.addCurve(to: CGPoint(x: 153, y: 81), control1: CGPoint(x: 188, y: 20), control2: CGPoint(x: 119, y: 72))
                p.addCurve(to: CGPoint(x: 151, y: 132), control1: CGPoint(x: 197, y: 90), control2: CGPoint(x: 182, y: 112))
                p.addCurve(to: CGPoint(x: 54, y: 155), control1: CGPoint(x: 123, y: 151), control2: CGPoint(x: 47, y: 197))
                p.addCurve(to: CGPoint(x: 24, y: 112), control1: CGPoint(x: 61, y: 117), control2: CGPoint(x: 38, y: 137))
            }, wash)
            if kind == .notes || kind == .list {
                let y: CGFloat = kind == .notes ? 87 : 82
                paint(box(141, y, 7, 47, radius: 1), blue)
                line(shape([(143, y+1), (143, y+42)], close: false), .white)
                line(shape([(141, y+43), (148, y+43)], close: false), .white)
                paint(shape([(141,y), (144.5,y-7), (148,y)]), .white)
                paint(shape([(143,y-4), (144.5,y-7), (146,y-4)]), blue)
            }
            switch kind {
            case .inbox:
                sparkle(125, 48, 6, accent)
                sparkle(160, 113, 4, accent)
                var trail = Path()
                trail.move(to: CGPoint(x: 81, y: 39))
                trail.addCurve(to: CGPoint(x: 85, y: 69), control1: CGPoint(x: 48, y: 67), control2: CGPoint(x: 89, y: 82))
                trail.addCurve(to: CGPoint(x: 64, y: 97), control1: CGPoint(x: 78, y: 35), control2: CGPoint(x: 37, y: 73))
                trail.addQuadCurve(to: CGPoint(x: 95, y: 104), control: CGPoint(x: 74, y: 107))
                context.stroke(trail, with: .color(accent), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, dash: [1, 3]))
                paint(shape([(56,110),(73,77),(128,77),(146,110),(142,138),(60,138)]), .white, edge: ink)
                paint(shape([(64,111),(78,83),(124,83),(138,111)]), pale)
                paint(shape([(56,110),(86,110),(90,117),(112,117),(116,110),(146,110),(142,138),(60,138)]), .white, edge: ink)
                paint(box(89, 122, 24, 6, radius: 3), ink)
                paint(shape([(83,88),(121,79),(110,107),(101,100),(93,106),(93,95)]), blue)
                paint(shape([(93,95),(121,79),(98,99),(93,106)]), ink)
            case .list:
                sparkle(44, 60, 6, blue)
                sparkle(128, 45, 5, accent)
                sparkle(43, 107, 3.5, accent)
                line(Path(ellipseIn: CGRect(x: 87, y: 149, width: 3, height: 3)), accent)
                paint(shape([(54,74),(111,57),(128,125),(70,143)]), .white, edge: ink)
                paint(shape([(63,69),(119,64),(125,134),(68,140)]), .white, edge: ink)
                for i in 0..<2 {
                    let y = CGFloat(85 + i * 17)
                    line(shape([(75,y),(82,y-1),(83,y+6),(76,y+7)]), blue, 1.6)
                    line(shape([(90,y+2),(109-CGFloat(i*4),y)], close: false), pale, 5)
                }
            case .notes:
                sparkle(84, 153, 5, accent)
                sparkle(164, 103, 3, accent)
                line(Path(ellipseIn: CGRect(x: 123, y: 48, width: 4, height: 4)), accent)
                paint(box(48, 67, 78, 62), ink)
                paint(box(51, 65, 73, 61), .white, edge: ink)
                paint(shape([(60,54),(86,66),(86,126),(60,113)]), .white, edge: ink)
                paint(shape([(91,125),(97,125),(102,137),(96,137)]), blue)
                for y: CGFloat in [79, 87, 95, 103, 111] {
                    paint(Path(ellipseIn: CGRect(x: 93, y: y-1, width: 3, height: 3)), blue)
                    line(shape([(100,y),(116,y)], close: false), blue, 1.2)
                }
            case .completed:
                sparkle(100, 43, 6, blue)
                sparkle(148, 112, 5, accent)
                sparkle(64, 135, 3, accent)
                line(Path(ellipseIn: CGRect(x: 57, y: 97, width: 4, height: 4)), accent)
                for pair: [(CGFloat, CGFloat)] in [[(85,33),(92,38)],[(126,73),(135,65)],[(68,55),(77,66)]] {
                    line(shape(pair, close: false), accent, 2)
                }
                paint(Path { p in
                    p.move(to: CGPoint(x: 84, y: 146))
                    p.addCurve(to: CGPoint(x: 87, y: 96), control1: CGPoint(x: 81, y: 128), control2: CGPoint(x: 61, y: 104))
                    p.addCurve(to: CGPoint(x: 99, y: 92), control1: CGPoint(x: 75, y: 49), control2: CGPoint(x: 93, y: 45))
                    p.addCurve(to: CGPoint(x: 109, y: 92), control1: CGPoint(x: 111, y: 38), control2: CGPoint(x: 131, y: 47))
                    p.addCurve(to: CGPoint(x: 115, y: 149), control1: CGPoint(x: 135, y: 97), control2: CGPoint(x: 114, y: 125))
                    p.closeSubpath()
                }, .white, edge: ink)
                paint(shape([(82,141),(118,147),(117,156),(83,171)]), blue)
            }
        }
    }
}
