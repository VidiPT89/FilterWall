import SwiftUI
import UniformTypeIdentifiers

/// The history of decisions as a timeline, with search, filters and CSV export.
struct LogView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var filter = LogFilter()
    @State private var period = Period.all
    @State private var isSearching = false
    @State private var isExporting = false
    @State private var export: CSVDocument?

    enum Period: String, CaseIterable {
        case all, hour, today, week

        func start(now: Date) -> Date? {
            switch self {
            case .all: nil
            case .hour: now.addingTimeInterval(-3600)
            case .today: Calendar.current.startOfDay(for: now)
            case .week: now.addingTimeInterval(-7 * 24 * 3600)
            }
        }
    }

    var body: some View {
        let entries = filteredEntries
        VStack(spacing: 0) {
            controls(count: entries.count)
            Divider()
            if model.log.entries.isEmpty {
                EmptyStateView(symbol: "clock.arrow.circlepath", title: L.logEmptyTitle.t,
                               message: model.isDemo ? L.logEmptyDemoText.t : L.logEmptyText.t)
            } else if entries.isEmpty {
                EmptyStateView(symbol: "magnifyingglass", title: L.noResultsTitle.t, message: L.noResultsText.t,
                               actionTitle: L.logClearFilters.t) {
                    filter = LogFilter()
                    period = .all
                }
            } else {
                List {
                    ForEach(sections(entries), id: \.day) { section in
                        Section(section.title) {
                            ForEach(section.entries) { entry in
                                LogRow(entry: entry)
                                    .contextMenu {
                                        Button(L.flowCreateRule.t, systemImage: "plus") { model.draftRule(from: entry) }
                                        Button(L.flowCopyHost.t, systemImage: "doc.on.doc") {
                                            NSPasteboard.general.clearContents()
                                            NSPasteboard.general.setString(entry.host, forType: .string)
                                        }
                                    }
                            }
                        }
                    }
                }
                .listStyle(.inset(alternatesRowBackgrounds: true))
                .scrollContentBackground(.hidden)
                .accessibilityIdentifier("log-list")
            }
        }
        .onAppear {
            if model.logShowsReview {
                filter.needsReview = true
                model.logShowsReview = false
            }
        }
        .searchable(text: $filter.text, isPresented: $isSearching, prompt: L.logSearch.t)
        .onChange(of: model.searchRequest) { isSearching = true }
        .fileExporter(isPresented: $isExporting, document: export, contentType: .commaSeparatedText,
                      defaultFilename: "FilterWall-log") { result in
            if case .success = result { model.notice = AppModel.Notice(text: L.logExported.t) }
            export = nil
        }
    }

    private func controls(count: Int) -> some View {
        HStack(spacing: Theme.Space.m) {
            Picker(L.connectionsVerdict.t, selection: $filter.action) {
                Text(L.filterAll.t).tag(RuleAction?.none)
                Text(L.stateAllowed.t).tag(RuleAction?.some(.allow))
                Text(L.stateBlocked.t).tag(RuleAction?.some(.block))
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .accessibilityIdentifier("log-verdict")

            Toggle(isOn: $filter.needsReview) {
                Label(L.logFilterReview.t, systemImage: "eye")
            }
            .toggleStyle(.button)
            .help(L.logReviewHelp.t)
            .accessibilityIdentifier("log-review")

            Picker(L.logPeriod.t, selection: $period) {
                Text(L.periodAll.t).tag(Period.all)
                Text(L.periodHour.t).tag(Period.hour)
                Text(L.periodToday.t).tag(Period.today)
                Text(L.periodWeek.t).tag(Period.week)
            }
            .fixedSize()
            .accessibilityIdentifier("log-period")

            Picker(L.logApp.t, selection: $filter.appKey) {
                Text(L.logAllApps.t).tag(String?.none)
                ForEach(appChoices, id: \.key) { Text($0.name).tag(String?.some($0.key)) }
            }
            .fixedSize()
            .accessibilityIdentifier("log-app")

            TextField(L.logHost.t, text: Binding(get: { filter.host ?? "" }, set: { filter.host = $0.isEmpty ? nil : $0 }),
                      prompt: Text(L.logHostPrompt.t))
                .textFieldStyle(.roundedBorder)
                .frame(width: 170)
                .accessibilityIdentifier("log-host")

            Spacer()
            Text(L.logCount.f(count))
                .lineLimit(1)
                .fixedSize()
                .font(.callout.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .contentTransition(.numericText())
            Button {
                export = CSVDocument(text: LogStore.csv(filteredEntries))
                isExporting = true
            } label: {
                Label(L.logExport.t, systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.fw(.secondary, compact: true))
            .disabled(count == 0)
            .accessibilityIdentifier("log-export")
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, Theme.Space.m)
    }

    private var filteredEntries: [LogEntry] {
        var active = filter
        active.from = period.start(now: model.now)
        return model.log.filtered(active)
    }

    private var appChoices: [(key: String, name: String)] {
        var names: [String: String] = [:]
        for entry in model.log.entries.suffix(5000) { names[entry.appKey] = entry.appName }
        return names.map { ($0.key, $0.value) }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private struct DaySection {
        let day: Date
        let title: String
        let entries: [LogEntry]
    }

    /// Groups by day and keeps the list short enough to stay fluid.
    private func sections(_ entries: [LogEntry]) -> [DaySection] {
        let calendar = Calendar.current
        var result: [DaySection] = []
        var current: [LogEntry] = []
        var currentDay: Date?
        func close() {
            guard let day = currentDay, !current.isEmpty else { return }
            let title: String = if calendar.isDateInToday(day) {
                L.logToday.t
            } else if calendar.isDateInYesterday(day) {
                L.logYesterday.t
            } else {
                day.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: Localizer.shared.locale))
            }
            result.append(DaySection(day: day, title: title, entries: current))
        }
        for entry in entries.prefix(2000) {
            let day = calendar.startOfDay(for: entry.date)
            if day != currentDay {
                close()
                current = []
                currentDay = day
            }
            current.append(entry)
        }
        close()
        return result
    }
}

private struct LogRow: View {
    let entry: LogEntry

    var body: some View {
        let state: FlowState = entry.action == .allow ? .allowed : .blocked
        HStack(spacing: Theme.Space.m) {
            // The timeline: a dot on a line, coloured by the verdict.
            ZStack {
                Rectangle().fill(Theme.stroke).frame(width: 1.5)
                Circle().fill(Theme.color(for: state)).frame(width: 9, height: 9)
            }
            .frame(width: 12)
            Text(Format.time(entry.date))
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 70, alignment: .leading)
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.appName).font(.callout.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Text(verbatim: "\(entry.host):\(entry.port) · \(entry.proto.label)")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: Theme.Space.s)
            if entry.needsReview {
                Image(systemName: "eye").font(.caption).foregroundStyle(Theme.signal)
                    .help(L.logReviewHelp.t)
                    .accessibilityLabel(L.logFilterReview.t)
            }
            Text(entry.reason.label).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
            Text(Format.bytes(entry.bytesIn + entry.bytesOut))
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 66, alignment: .trailing)
            VerdictBadge(state: state).frame(width: 96, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L.flowAccessibility.f(entry.appName, entry.host, entry.port, state.label))
        .accessibilityValue(Format.time(entry.date) + ", " + entry.reason.label)
    }
}

struct CSVDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        text = String(data: configuration.file.regularFileContents ?? Data(), encoding: .utf8) ?? ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct JSONDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
