import SwiftUI
struct InsightsView: View { var body: some View { Text("Insights") } }
struct PlanView: View { var body: some View { Text("Plan") } }
struct SettingsView: View { var body: some View { Text("Settings") } }
struct PaywallView: View { var body: some View { Text("Paywall") } }
struct WhatIfView: View { var body: some View { Text("WhatIf") } }
struct OnboardingView: View {
    @EnvironmentObject private var settings: AppSettings
    var body: some View { Button("Start") { settings.onboarded = true } }
}
