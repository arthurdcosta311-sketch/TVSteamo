//
//  ImportView.swift
//  TVSteamo
//

import SwiftUI
import UniformTypeIdentifiers

struct ImportView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Mode = .files
    @State private var link = ""
    @State private var showFolderPicker = false
    @State private var showFilePicker = false

    enum Mode: String, CaseIterable {
        case files = "Files"
        case link = "Link"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(spacing: 16) {
                        Picker("Source", selection: $mode) {
                            ForEach(Mode.allCases, id: \.self) { mode in
                                Text(mode.rawValue).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.bottom, 4)

                        if mode == .files {
                            filesSection
                        } else {
                            linkSection
                        }

                        if store.isWorking {
                            HStack(spacing: 10) {
                                ProgressView()
                                    .tint(Theme.lilac)
                                Text("Importing…")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 8)
                        }
                    }
                    .padding(16)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("Add playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .tint(Theme.violet)
                }
            }
            .fileImporter(
                isPresented: $showFilePicker,
                allowedContentTypes: filePickerTypes,
                allowsMultipleSelection: true
            ) { result in
                handlePickerResult(result)
            }
            .fileImporter(
                isPresented: $showFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                handlePickerResult(result)
            }
        }
        .presentationDetents([.large])
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    private var filesSection: some View {
        VStack(spacing: 12) {
            importCard(
                icon: "folder",
                title: "Import a folder",
                subtitle: "Every .m3u and .m3u8 file in the folder and its sub-folders is added as its own playlist.",
                buttonTitle: "Choose folder"
            ) {
                showFolderPicker = true
            }

            importCard(
                icon: "doc.text",
                title: "Import files",
                subtitle: "Pick one or several playlist files at once.",
                buttonTitle: "Choose files"
            ) {
                showFilePicker = true
            }
        }
    }

    private var linkSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Playlist address")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            TextField("https://example.com/playlist.m3u", text: $link)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .font(.subheadline)
                .padding(14)
                .card(cornerRadius: 14)

            Button {
                store.importRemote(link)
                link = ""
            } label: {
                Text("Add from link")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(link.trimmingCharacters(in: .whitespaces).isEmpty)

            Text("The playlist is downloaded once. Use Refresh in Playlists later to update it.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 2)
        }
        .padding(.top, 4)
    }

    private func importCard(
        icon: String,
        title: String,
        subtitle: String,
        buttonTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.lilac)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.surfaceElevated))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button(buttonTitle, action: action)
                .buttonStyle(SecondaryButtonStyle())
        }
        .padding(16)
        .card()
    }

    // MARK: - Picking

    private var filePickerTypes: [UTType] {
        var types: [UTType] = []
        if let m3u = UTType(filenameExtension: "m3u") { types.append(m3u) }
        if let m3u8 = UTType(filenameExtension: "m3u8") { types.append(m3u8) }
        types.append(contentsOf: [.plainText, .text, .data])
        return types
    }

    private func handlePickerResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            store.importPicked(urls: urls)
            dismiss()
        case .failure(let error):
            store.errorMessage = error.localizedDescription
        }
    }
}
