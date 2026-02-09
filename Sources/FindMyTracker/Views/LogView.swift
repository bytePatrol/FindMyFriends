import SwiftUI

struct LogView: View {
    @EnvironmentObject var appState: AppState
    @State private var autoScroll = true
    @State private var filterLevel: LogLevel? = nil

    var filteredEntries: [LogEntry] {
        guard let level = filterLevel else { return appState.logEntries }
        return appState.logEntries.filter { $0.level == level }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(filteredEntries) { entry in
                            Text(entry.displayText)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(entry.level.color)
                                .textSelection(.enabled)
                                .id(entry.id)
                        }
                    }
                    .padding(8)
                }
                .onChange(of: appState.logEntries.count) { _ in
                    if autoScroll, let last = filteredEntries.last {
                        withAnimation {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            Divider()

            // Bottom bar
            HStack {
                Button("Copy Log") {
                    let text = filteredEntries.map { $0.displayText }.joined(separator: "\n")
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }

                Button("Clear") {
                    appState.logEntries.removeAll()
                }

                Spacer()

                Toggle("Auto-scroll", isOn: $autoScroll)
                    .toggleStyle(.checkbox)

                Picker("Filter", selection: $filterLevel) {
                    Text("All").tag(nil as LogLevel?)
                    ForEach(LogLevel.allCases, id: \.self) { level in
                        Text(level.rawValue).tag(level as LogLevel?)
                    }
                }
                .frame(width: 100)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
    }
}
