import SwiftUI
import Combine

struct WidgetStudioPage: View {
    @State private var target = "Library"
    @State private var purple = false
    private let choices = ["Library", "Search", "Explore", "PixelWrapped"]
    private let symbols = ["music.note.list", "magnifyingglass", "dot.radiowaves.left.and.right", "sparkles"]
    var body: some View {
        Form {
            Section("Shortcut preview") {
                VStack(alignment: .leading, spacing: 8) {
                    Label("PixelMusic", systemImage: "waveform").font(.caption.bold())
                    Spacer()
                    Image(systemName: symbols[choices.firstIndex(of: target) ?? 0]).font(.largeTitle)
                    Text(target).font(.headline)
                }.padding().frame(width: 168, height: 168, alignment: .leading)
                .foregroundStyle(.white)
                .background(LinearGradient(colors: [purple ? .purple : .teal, .black], startPoint: .topLeading, endPoint: .bottomTrailing))
                .clipShape(RoundedRectangle(cornerRadius: 26)).frame(maxWidth: .infinity)
                Picker("Open", selection: $target) {
                    ForEach(choices, id: \.self) { Text($0) }
                }
                Toggle("Use purple", isOn: $purple)
            }
            if #available(iOS 17, *) {
                Text("Add PixelMusic shortcut from the Home Screen widget gallery. Touch and hold the installed widget, choose Edit Widget, then match these preview settings.")
            } else { Text("The shortcut widget requires iOS 17 or later.") }
        }
    }
}

struct PulseGame: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var bricks = Set(0..<32)
    @State private var ball = CGPoint(x: 150, y: 335)
    @State private var velocity = CGVector(dx: 2, dy: -3)
    @State private var paddle: CGFloat = 150
    @State private var started = false
    @State private var lost = false
    private let timer = Timer.publish(every: 1.0/60, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Pulse · \(32 - bricks.count)/32").font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }
            }.padding(.horizontal)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 18).fill(Color.black)
                ForEach(bricks.sorted(), id: \.self) { index in
                    Capsule().fill(Color(hue: 0.42 + Double(index / 8) * 0.09, saturation: 0.64, brightness: 1))
                        .frame(width: 31, height: 14).position(center(index))
                }
                Circle().fill(.white).frame(width: 12, height: 12).position(ball)
                Capsule().fill(.mint).frame(width: 76, height: 12).position(x: paddle, y: 385)
            }.frame(width: 300, height: 410)
            .gesture(DragGesture(minimumDistance: 0).onChanged { paddle = min(262, max(38, $0.location.x)) })
            Text(bricks.isEmpty ? "All clear!" : lost ? "Try another round" : "Drag to move the paddle")
            Button(started ? "Pause" : "Play") {
                if lost || bricks.isEmpty {
                    bricks = Set(0..<32)
                    ball = CGPoint(x: 150, y: 335)
                    velocity = CGVector(dx: 2, dy: -3)
                    lost = false
                    paddle = 150
                }
                started.toggle()
            }.buttonStyle(.borderedProminent)
        }.onReceive(timer) { _ in if started && phase == .active { step() } }
    }
    private func center(_ index: Int) -> CGPoint {
        CGPoint(x: 24 + (index % 8) * 36, y: 48 + (index / 8) * 24)
    }
    private func step() {
        ball.x += velocity.dx
        ball.y += velocity.dy
        if ball.x < 6 || ball.x > 294 { velocity.dx *= -1; ball.x = min(294, max(6, ball.x)) }
        if ball.y < 6 { velocity.dy = abs(velocity.dy) }
        if velocity.dy > 0 && (373...381).contains(ball.y) && abs(ball.x - paddle) <= 42 {
            velocity.dy = -3
            velocity.dx = (ball.x - paddle) / 13
        }
        if let hit = bricks.first(where: { abs(center($0).x - ball.x) < 20 && abs(center($0).y - ball.y) < 12 }) {
            bricks.remove(hit)
            velocity.dy *= -1
        }
        lost = ball.y > 410
        if bricks.isEmpty || lost { started = false }
    }
}
