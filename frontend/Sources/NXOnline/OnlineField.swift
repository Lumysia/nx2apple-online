import SwiftUI
import NXLauncher

struct OnlineField: View {
    let placeholder: String
    @Binding var text: String
    var label: String = ""
    var monospaced = false
    var secure = false
    var onSubmit: () -> Void = {}
    var onLeave: () -> Void = {}
    @FocusState private var focused: Bool

    var body: some View {
        field
            .textFieldStyle(.plain)
            .font(monospaced ? .system(size: 13, design: .monospaced) : DS.Font.body)
            .foregroundStyle(DS.Color.textPrimary)
            .padding(.horizontal, DS.Space.s)
            .frame(height: LauncherControl.height)
            .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(focused ? DS.Color.accent : DS.Color.separator))
            .focused($focused)
            .onSubmit(onSubmit)
            .onChange(of: focused) { focused in if !focused { onLeave() } }
            .accessibilityLabel(label.isEmpty ? placeholder : label)
    }

    @ViewBuilder private var field: some View {
        if secure { SecureField(placeholder, text: $text) } else { TextField(placeholder, text: $text) }
    }
}

struct OnlineTextArea: View {
    @Binding var text: String
    let label: String
    @FocusState private var focused: Bool

    var body: some View {
        TextEditor(text: $text)
            .font(DS.Font.body)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, DS.Space.xs).padding(.vertical, DS.Space.xs)
            .frame(height: 72)
            .background(DS.Color.surfaceRaised, in: RoundedRectangle(cornerRadius: DS.Radius.chip))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.chip).strokeBorder(focused ? DS.Color.accent : DS.Color.separator))
            .focused($focused)
            .accessibilityLabel(label)
    }
}
