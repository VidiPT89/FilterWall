import SwiftUI
import UniformTypeIdentifiers

/// Lists of hosts that are blocked for every app. Imported from a file or dropped on the window.
struct BlocklistsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isImporting = false
    @State private var isDropTarget = false
    @State private var renaming: Blocklist?
    @State private var name = ""

    private static let types: [UTType] = [.plainText, .text, .data]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L.blocklistsHeader.t).font(.fwHeadline).foregroundStyle(Theme.text)
                    Text(L.blocklistsSubtitle.t).font(.callout).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button {
                    isImporting = true
                } label: {
                    Label(L.blocklistsImport.t, systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.fw(.primary, compact: true))
                .accessibilityIdentifier("blocklists-import")
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, Theme.Space.m)
            Divider()

            if model.blocklists.isEmpty {
                EmptyStateView(symbol: "hand.raised.fill", title: L.blocklistsEmptyTitle.t, message: L.blocklistsEmptyText.t,
                               actionTitle: L.blocklistsImport.t) { isImporting = true }
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: Theme.Space.l)], spacing: Theme.Space.l) {
                        ForEach(model.blocklists) { list in
                            card(list).transition(.fwRise(reduceMotion))
                        }
                    }
                    .padding(Theme.Space.xl)
                    .animation(.fw(reduceMotion), value: model.blocklists.map(\.id))
                }
            }
        }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: Theme.Radius.large, style: .continuous)
                    .strokeBorder(Theme.brand, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                    .background(Theme.brand.opacity(0.08))
                    .overlay {
                        Label(L.blocklistsDropHint.t, systemImage: "square.and.arrow.down.fill")
                            .font(.fwTitle)
                            .foregroundStyle(Theme.brand)
                    }
                    .padding(Theme.Space.l)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTarget) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in model.importBlocklist(from: url) }
                }
            }
            return !providers.isEmpty
        }
        .fileImporter(isPresented: $isImporting, allowedContentTypes: Self.types, allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            for url in urls { model.importBlocklist(from: url) }
        }
        .alert(L.blocklistRename.t, isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(L.blocklistName.t, text: $name)
            Button(L.save.t) {
                if let renaming { model.renameBlocklist(renaming.id, to: name) }
                renaming = nil
            }
            Button(L.cancel.t, role: .cancel) { renaming = nil }
        }
    }

    private func card(_ list: Blocklist) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack(alignment: .top) {
                Image(systemName: "list.bullet.rectangle.portrait.fill")
                    .font(.title2)
                    .foregroundStyle(list.isEnabled ? Theme.brand : Theme.inactive)
                VStack(alignment: .leading, spacing: 2) {
                    Text(list.name).font(.fwHeadline).foregroundStyle(Theme.text).lineLimit(1)
                    Text(L.blocklistImportedOn.f(Format.dateTime(list.importedAt))).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Toggle(L.blocklistEnabled.t, isOn: Binding(get: { list.isEnabled }, set: { model.setBlocklist(list.id, enabled: $0) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .accessibilityLabel(L.blocklistEnabled.t)
            }
            HStack(spacing: Theme.Space.xl) {
                metric(Format.count(list.hosts.count), L.blocklistEntries.t)
                metric(Format.count(model.saved.blocklistHits[list.id] ?? 0), L.blocklistBlocked.t)
            }
            HStack {
                Chip(text: list.isEnabled ? L.on.t : L.off.t, symbol: list.isEnabled ? "checkmark.circle.fill" : "pause.circle.fill",
                     color: list.isEnabled ? Theme.allowed : Theme.inactive)
                Spacer()
                Button {
                    name = list.name
                    renaming = list
                } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(.fw(.quiet, compact: true))
                .help(L.blocklistRename.t)
                .accessibilityLabel(L.blocklistRename.t)
                Button(role: .destructive) {
                    model.deleteBlocklist(list.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.fw(.quiet, compact: true))
                .help(L.delete.t)
                .accessibilityLabel(L.delete.t)
            }
        }
        .padding(Theme.Space.l)
        .fwCard()
        .fwHoverLift()
        .opacity(list.isEnabled ? 1 : 0.7)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(list.name)
    }

    private func metric(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.text)
                .contentTransition(.numericText())
            Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}
