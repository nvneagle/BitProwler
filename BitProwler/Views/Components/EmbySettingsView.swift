import SwiftUI

struct EmbySettingsView: View {
    @EnvironmentObject var embyManager: EmbyLibraryManager

    @State private var urlInput: String = ""
    @State private var apiKeyInput: String = ""
    @State private var isTesting = false
    @State private var testStatusMessage: String?
    @State private var testSucceeded: Bool?
    @State private var isSaving = false

    var body: some View {
        Form {
            Section {
                TextField("Server URL (e.g. http://192.168.1.10:8096)", text: $urlInput)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                SecureField("API Key", text: $apiKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("Emby Server")
            } footer: {
                Text("Find or create an API key in Emby Dashboard → API Keys.")
            }

            Section {
                Button {
                    Task { await testConnection() }
                } label: {
                    HStack {
                        Text("Test Connection")
                        Spacer()
                        if isTesting {
                            ProgressView()
                        } else if let testSucceeded {
                            Image(systemName: testSucceeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(testSucceeded ? .green : .red)
                        }
                    }
                }
                .disabled(isTesting || urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if let testStatusMessage {
                    Text(testStatusMessage)
                        .font(.caption)
                        .foregroundColor(testSucceeded == true ? .green : .red)
                }

                Button {
                    Task {
                        isSaving = true
                        await embyManager.saveConfiguration(url: urlInput, apiKey: apiKeyInput)
                        isSaving = false
                    }
                } label: {
                    HStack {
                        Text("Save & Sync Library")
                            .fontWeight(.semibold)
                        Spacer()
                        if isSaving {
                            ProgressView()
                        }
                    }
                }
                .disabled(isSaving || urlInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if embyManager.isConfigured {
                Section("Library Index") {
                    HStack {
                        Text("Movies")
                        Spacer()
                        Text("\(embyManager.movieCount)")
                            .foregroundColor(.secondary)
                    }
                    HStack {
                        Text("TV Shows")
                        Spacer()
                        Text("\(embyManager.seriesCount)")
                            .foregroundColor(.secondary)
                    }
                    if let lastSync = embyManager.lastSyncDate {
                        HStack {
                            Text("Last Synced")
                            Spacer()
                            Text(lastSync, style: .relative)
                                .foregroundColor(.secondary)
                        }
                    }
                    if let error = embyManager.lastError {
                        Text(error)
                            .font(.caption)
                            .foregroundColor(.red)
                    }

                    Button {
                        Task { await embyManager.refreshIndex() }
                    } label: {
                        HStack {
                            Label("Refresh Library Now", systemImage: "arrow.clockwise")
                            Spacer()
                            if embyManager.isIndexing {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(embyManager.isIndexing)
                }

                Section {
                    Button(role: .destructive) {
                        embyManager.removeConfiguration()
                        urlInput = ""
                        apiKeyInput = ""
                        testStatusMessage = nil
                        testSucceeded = nil
                    } label: {
                        Label("Remove Emby Server", systemImage: "trash")
                    }
                }
            }
        }
        .navigationTitle("Emby Server")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            urlInput = embyManager.serverURL
            apiKeyInput = embyManager.apiKey
        }
    }

    private func testConnection() async {
        isTesting = true
        testStatusMessage = nil
        testSucceeded = nil
        defer { isTesting = false }

        let config = EmbyConfig(url: urlInput, apiKey: apiKeyInput)
        do {
            let totalCount = try await embyManager.service.testConnection(config: config)
            testSucceeded = true
            testStatusMessage = "Connected! Found \(totalCount) movies & TV shows."
        } catch {
            testSucceeded = false
            testStatusMessage = "Connection failed: \(error.localizedDescription)"
        }
    }
}
