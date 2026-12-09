import SwiftUI
import NXCore
import NXLauncher
import NXModel
import OnlineKit

/// Next to Play while the Mac is thermally serious or worse (`DeviceHeat`): the game still starts, it may run slower.
package struct HeatWarning: View {
    @ObservedObject private var heat: DeviceHeat
    @EnvironmentObject private var loc: Localizer

    @MainActor package init(heat: DeviceHeat = .shared) {
        _heat = ObservedObject(wrappedValue: heat)
    }

    package var body: some View {
        if heat.hot {
            Label(loc.t("online.heat.short"), systemImage: "thermometer.high")
                .font(DS.Font.footnote.weight(.semibold)).foregroundStyle(DS.Color.statusWarning)
                .lineLimit(1).fixedSize()
                .help(loc.t("online.heat.note"))
                .accessibilityLabel(loc.t("online.heat.note"))
                .transition(.opacity)
        }
    }
}
