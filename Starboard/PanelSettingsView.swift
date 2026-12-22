import AppKit
import StarboardKit
import SwiftUI

/// Where a panel's account and size are chosen.
struct PanelSettingsView: View {
    @Bindable var model: PanelModel

    var body: some View {
        Form {
            Section(Strings.settingsAccount) {
                TextField(Strings.settingsUsername, text: $model.settings.username)
                    .onSubmit { Task { await model.reload() } }
            }
            Section(Strings.settingsRepos) {
                Stepper(Strings.settingsRepoLimit(model.settings.limit), value: $model.settings.limit, in: RepoSelection.limitRange)
                Picker(Strings.menuSortBy, selection: $model.settings.sortOrder) {
                    ForEach(RepoSortOrder.allCases, id: \.self) { order in
                        Text(Strings.sortOrder(order)).tag(order)
                    }
                }
                Toggle(Strings.menuShowForks, isOn: $model.settings.includeForks)
                if !model.settings.hiddenRepos.isEmpty {
                    HStack {
                        Text(Strings.settingsHiddenRepos(model.settings.hiddenRepos.count))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(Strings.menuRestoreHidden) {
                            model.settings.hiddenRepos.removeAll()
                        }
                    }
                }
            }
            Section(Strings.settingsPanel) {
                Picker(Strings.menuSize, selection: $model.settings.size) {
                    ForEach(PanelSettings.Size.allCases, id: \.self) { size in
                        Text(Strings.panelSize(size)).tag(size)
                    }
                }
                Toggle(Strings.menuLockPosition, isOn: $model.settings.isLocked)
            }
            Section {
                Text(Strings.settingsNote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 380)
    }
}

/// The window the settings are edited in.
@MainActor
final class PanelSettingsWindow: NSWindow, NSWindowDelegate {
    private let model: PanelModel

    init(model: PanelModel) {
        self.model = model
        let host = NSHostingView(rootView: PanelSettingsView(model: model))
        super.init(
            contentRect: NSRect(origin: .zero, size: host.fittingSize),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        title = Strings.settingsTitle
        isReleasedWhenClosed = false
        contentView = host
        delegate = self
        center()
    }

    required init?(coder: NSCoder) {
        fatalError("Starboard creates this window in code")
    }

    /// The account is asked for once the typing is over, not after every letter.
    func windowWillClose(_ notification: Notification) {
        Task { await model.reload() }
    }
}
