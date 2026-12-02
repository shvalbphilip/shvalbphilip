import SwiftUI

@main
struct TipaApp: App {
    var body: some Scene {
        WindowGroup {
            ProbeView()
        }
    }
}

struct ProbeView: View {
    @Namespace private var ns
    @State private var on = false
    var body: some View {
        TabView {
            Tab("היום", systemImage: "drop.fill") {
                NavigationStack {
                    ScrollView {
                        VStack(spacing: 20) {
                            Text("₪152").font(.system(size: 64, weight: .bold, design: .rounded))
                                .contentTransition(.numericText(value: on ? 1 : 0))
                            GlassEffectContainer(spacing: 12) {
                                HStack {
                                    Text("טיפה").padding().glassEffect(.regular.tint(.teal).interactive(), in: .capsule)
                                        .glassEffectID("a", in: ns)
                                    Button("Glass") { on.toggle() }.buttonStyle(.glass)
                                    Button("Prominent") { on.toggle() }.buttonStyle(.glassProminent)
                                }
                            }
                        }.padding()
                    }
                    .navigationTitle("טיפה")
                    .sensoryFeedback(.impact, trigger: on)
                }
            }
            Tab("תכנון", systemImage: "calendar") { Text("Plan") }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory {
            Button { on.toggle() } label: { Label("הוספת הוצאה", systemImage: "plus") }
                .accessibilityIdentifier("quickAdd")
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}
