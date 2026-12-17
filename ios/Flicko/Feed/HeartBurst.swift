import SwiftUI

struct HeartBurst: Identifiable, Equatable {
    let id: UUID = UUID()
    let location: CGPoint
    let angle: Double
}

/// ชั้นแสดงหัวใจตอนแตะสองครั้ง (ไม่รับการแตะ)
struct HeartBurstLayer: View {
    let bursts: [HeartBurst]

    var body: some View {
        ZStack {
            ForEach(bursts) { burst in
                HeartBurstView(burst: burst)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }
}

struct HeartBurstView: View {
    let burst: HeartBurst

    @State private var scale: CGFloat = 0.3
    @State private var opacity: Double = 1.0
    @State private var lift: CGFloat = 0

    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 96, weight: .regular))
            .foregroundStyle(Theme.likeGradient)
            .shadow(color: Color.black.opacity(0.25), radius: 6, x: 0, y: 3)
            .rotationEffect(.degrees(burst.angle))
            .scaleEffect(scale)
            .opacity(opacity)
            .offset(y: lift)
            .position(burst.location)
            .onAppear(perform: animate)
    }

    private func animate() {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.5)) {
            scale = 1.0
        }
        withAnimation(.easeIn(duration: 0.4).delay(0.5)) {
            scale = 1.7
            opacity = 0
            lift = -90
        }
    }
}
