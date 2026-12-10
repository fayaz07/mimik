//
//  WSVersionControlScreen.swift
//  Mimik
//

import SwiftUI
import AppKit
import Factory
import Flow

struct WSVersionControlScreen: View {
  let data: WorkspaceDTO

  @State private var viewModel: WSVersionControlViewModel
  @State private var isEditingAuthor = false
  @State private var isEditingRemote = false
  @State private var confirmUseTeam = false
  @State private var confirmKeepMine = false

  init(data: WorkspaceDTO) {
    self.data = data
    self._viewModel = State(
      wrappedValue: WSVersionControlViewModel(
        vcsUsecase: Container.shared.workspaceVcsUsecase.resolve(),
        getWorkspaceUsecase: Container.shared.getUsecase.resolve()
      )
    )
  }

  private var hasGitRepository: Bool {
    viewModel.status?.isGitRepository == true
  }

  private var isAuthorConfigured: Bool {
    MimikAuthorPreferences.isConfigured
  }

  var body: some View {
    @Bindable var vm = viewModel
    return ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        headerSection

        if let error = viewModel.errorMessage {
          banner(text: error, color: AppColors.danger)
        }
        if let success = viewModel.successMessage {
          banner(text: success, color: .green)
        }

        if viewModel.isLoading {
          ProgressView()
            .frame(maxWidth: .infinity)
        } else if viewModel.status != nil {
          if !hasGitRepository {
            setupSection
          } else if !isAuthorConfigured || isEditingAuthor {
            authorSetupSection(name: $vm.authorName, email: $vm.authorEmail)
          } else if let status = viewModel.status {
            statusSection(status)
            if status.remoteOriginURL == nil || isEditingRemote {
              remoteSection(remoteURL: $vm.remoteURL)
            }
            if viewModel.hasRemoteConfigured, let sync = viewModel.remoteSync {
              teamSyncSection(sync)
            }
            commitSection(message: $vm.commitMessage)
            historySection
            editAuthorFooter
          }
        }
      }
      .padding(20)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.white)
    .navigationTitle("Version Control — \(data.name)")
    .onAppear {
      viewModel.refresh(workspaceId: data.id)
    }
    .alert("Use team version?", isPresented: $confirmUseTeam) {
      Button("Cancel", role: .cancel) {}
      Button("Use team version", role: .destructive) {
        viewModel.useTeamVersion(workspaceId: data.id)
      }
    } message: {
      Text("Your unsaved work in this app will be replaced by the copy on the server.")
    }
    .alert("Keep my version?", isPresented: $confirmKeepMine) {
      Button("Cancel", role: .cancel) {}
      Button("Replace server", role: .destructive) {
        viewModel.keepMyVersionOnServer(workspaceId: data.id)
      }
    } message: {
      Text("The server copy will be replaced with what you have in Mimik. Teammates may lose their latest saves.")
    }
  }

  private var headerSection: some View {
    HStack(alignment: .center) {
      VStack(alignment: .leading, spacing: 4) {
        Text("Version Control")
          .font(.title2.bold())
        Text(headerSubtitle)
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      Spacer()
      if hasGitRepository && isAuthorConfigured {
        Button(action: { viewModel.refresh(workspaceId: data.id) }) {
          Label("Refresh", systemImage: "arrow.clockwise")
        }
        .buttonStyle(.bordered)
        .disabled(viewModel.isLoading || viewModel.isSubmitting)
      }
    }
  }

  private var headerSubtitle: String {
    if !hasGitRepository {
      return "Step 1 of 2 — Create a local Git repository for this workspace."
    }
    if !isAuthorConfigured || isEditingAuthor {
      return "Step 2 of 2 — Choose the name and email shown on your commits."
    }
    return "Save workspace snapshots and browse commit history."
  }

  private var setupSection: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Local Git repository")
        .font(.headline)
      Text(
        "Mimik will create a private project folder on this Mac, export your workspace snapshot, and initialize Git. You’ll set your author details on the next screen."
      )
      .font(.subheadline)
      .foregroundStyle(.secondary)

      FilledButton(
        text: "Create local Git repository",
        loading: viewModel.isSubmitting,
        onTap: { viewModel.initializeRepository(workspaceId: data.id) }
      )
    }
    .padding(16)
    .background(cardBackground)
  }

  private func authorSetupSection(name: Binding<String>, email: Binding<String>) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      if hasGitRepository {
        Label("Git repository is ready", systemImage: "checkmark.circle.fill")
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.green)
      }

      Text("Your author identity")
        .font(.headline)
      Text("Stored on this Mac and used whenever you commit from Mimik.")
        .font(.subheadline)
        .foregroundStyle(.secondary)

      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text("Name").font(.caption).foregroundStyle(.secondary)
          TextField("Your name", text: name)
            .textFieldStyle(.roundedBorder)
        }
        VStack(alignment: .leading, spacing: 4) {
          Text("Email").font(.caption).foregroundStyle(.secondary)
          TextField("you@example.com", text: email)
            .textFieldStyle(.roundedBorder)
        }
      }

      HStack(spacing: 12) {
        FilledButton(
          text: "Continue",
          loading: false,
          onTap: {
            viewModel.saveAuthor()
            isEditingAuthor = false
          }
        )
        .disabled(!viewModel.isAuthorValid)

        if isEditingAuthor && isAuthorConfigured {
          Button("Cancel") {
            viewModel.loadAuthorFromPreferences()
            isEditingAuthor = false
          }
          .buttonStyle(.bordered)
        }
      }

      if !viewModel.isAuthorValid {
        Text("Both fields are required.")
          .font(.caption)
          .foregroundStyle(AppColors.danger)
      }
    }
    .padding(16)
    .background(cardBackground)
  }

  private func remoteSection(remoteURL: Binding<String>) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Remote")
        .font(.headline)
      Text("Link this repository to GitHub, GitLab, or another Git host (`origin`).")
        .font(.subheadline)
        .foregroundStyle(.secondary)

      TextField("https://github.com/you/your-repo.git", text: remoteURL)
        .textFieldStyle(.roundedBorder)

      HFlow(
        horizontalAlignment: .leading,
        verticalAlignment: .center,
        horizontalSpacing: 10,
        verticalSpacing: 10
      ) {
        Button("Save remote") {
          viewModel.saveRemote(workspaceId: data.id) { success in
            if success { isEditingRemote = false }
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(
          viewModel.isSubmitting
            || remoteURL.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )

        if isEditingRemote, viewModel.status?.remoteOriginURL != nil {
          Button("Cancel") {
            viewModel.remoteURL = viewModel.status?.remoteOriginURL ?? ""
            isEditingRemote = false
          }
          .buttonStyle(.bordered)
        }
      }
    }
    .padding(16)
    .background(cardBackground)
  }

  private func statusSection(_ status: GitRepositoryStatus) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Repository")
        .font(.headline)

      HStack(spacing: 12) {
        statusChip(
          title: "Git enabled",
          tint: .green
        )
        statusChip(
          title: status.isDirty ? "\(status.changedFileCount) change(s)" : "Clean",
          tint: status.isDirty ? .orange : .green
        )
        if let branch = status.branch {
          statusChip(title: branch, tint: AppColors.primaryStart)
        }
        if let remote = status.remoteOriginURL {
          statusChip(title: "origin", tint: .blue)
            .help(remote)
        }
        if status.isGitRepository && !status.hasCommits {
          statusChip(title: "No commits yet", tint: .orange)
        }
      }

      if let identity = status.identity {
        Label(
          "Commits use \(identity.name) <\(identity.email)>",
          systemImage: "person.crop.circle"
        )
        .font(.caption)
        .foregroundStyle(.secondary)
      }

      HStack(spacing: 16) {
        Button("Show in Finder") {
          NSWorkspace.shared.activateFileViewerSelecting([status.rootURL])
        }
        .buttonStyle(.link)

        if status.remoteOriginURL != nil && !isEditingRemote {
          Button("Change remote…") {
            isEditingRemote = true
            viewModel.remoteURL = status.remoteOriginURL ?? viewModel.remoteURL
          }
          .buttonStyle(.link)
        }
      }
    }
    .padding(16)
    .background(cardBackground)
  }

  private func teamSyncSection(_ sync: GitRemoteSyncState) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Team sync")
        .font(.headline)
      Text(sync.summary)
        .font(.subheadline)
        .foregroundStyle(sync.needsPickAWinner ? AppColors.danger : .secondary)

      if sync.needsPickAWinner {
        Text(
          "Mimik won't merge two backups automatically. Choose one full version — like picking the newest save file, not blending them."
        )
        .font(.caption)
        .foregroundStyle(.secondary)

        HFlow(
          horizontalAlignment: .leading,
          verticalAlignment: .center,
          horizontalSpacing: 10,
          verticalSpacing: 10
        ) {
          Button("Use team version…") {
            confirmUseTeam = true
          }
          .buttonStyle(.borderedProminent)
          .disabled(viewModel.isSubmitting)

          Button("Keep my version…") {
            confirmKeepMine = true
          }
          .buttonStyle(.bordered)
          .disabled(viewModel.isSubmitting)
        }
      }
    }
    .padding(16)
    .background(cardBackground)
  }

  private var editAuthorFooter: some View {
    Button("Change author…") {
      isEditingAuthor = true
    }
    .buttonStyle(.link)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func commitSection(message: Binding<String>) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Save / Commit")
        .font(.headline)
      Text(
        "Exports the latest workspace snapshot, then commits all changes. Use a short message describing what changed."
      )
      .font(.subheadline)
      .foregroundStyle(.secondary)

      TextField("Commit message", text: message, axis: .vertical)
        .textFieldStyle(.roundedBorder)
        .lineLimit(2...4)

      HFlow(
        horizontalAlignment: .leading,
        verticalAlignment: .center,
        horizontalSpacing: 10,
        verticalSpacing: 10
      ) {
        FilledButton(
          text: "Save & Commit",
          loading: viewModel.isSubmitting,
          onTap: { viewModel.saveAndCommit(workspaceId: data.id) }
        )
        .disabled(
          viewModel.commitMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )

        Button("Get team changes") {
          viewModel.getTeamChanges(workspaceId: data.id)
        }
        .buttonStyle(.bordered)
        .disabled(
          viewModel.isSubmitting
            || !viewModel.hasRemoteConfigured
            || viewModel.status?.hasCommits != true
            || !canLoadTeamChanges(viewModel.remoteSync)
        )

        Button("Share on server") {
          viewModel.push(workspaceId: data.id)
        }
        .buttonStyle(.bordered)
        .disabled(
          viewModel.isSubmitting
            || !viewModel.hasRemoteConfigured
            || viewModel.status?.hasCommits != true
            || !canShareOnServer(viewModel.remoteSync)
        )
      }

      if viewModel.hasRemoteConfigured {
        Text(
          "Save & Commit updates Git on this Mac. Get team changes loads the server backup into Mimik. Auth uses your system's Git credentials."
        )
        .font(.caption)
        .foregroundStyle(.secondary)
      }
    }
    .padding(16)
    .background(cardBackground)
  }

  private var historySection: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("History")
        .font(.headline)

      if viewModel.commits.isEmpty {
        Text("No commits yet — save your first snapshot above.")
          .foregroundStyle(.secondary)
      } else {
        VStack(spacing: 0) {
          ForEach(viewModel.commits) { commit in
            HStack(alignment: .top, spacing: 12) {
              Text(commit.shortHash)
                .font(.system(.caption, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .leading)
              VStack(alignment: .leading, spacing: 2) {
                Text(commit.subject)
                  .font(.body)
                Text("\(commit.authorName) · \(commit.authoredAt.formatted(date: .abbreviated, time: .shortened))")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
              Spacer()
            }
            .padding(.vertical, 8)
            if commit.id != viewModel.commits.last?.id {
              Divider()
            }
          }
        }
      }
    }
    .padding(16)
    .background(cardBackground)
  }

  private var cardBackground: some View {
    RoundedRectangle(cornerRadius: 12)
      .fill(Color.white)
      .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
  }

  private func statusChip(title: String, tint: Color) -> some View {
    Text(title)
      .font(.caption.weight(.semibold))
      .padding(.horizontal, 10)
      .padding(.vertical, 4)
      .background(tint.opacity(0.15))
      .foregroundStyle(tint)
      .clipShape(Capsule())
  }

  private func canLoadTeamChanges(_ sync: GitRemoteSyncState?) -> Bool {
    guard let sync else { return false }
    switch sync {
    case .teamHasUpdates, .upToDate:
      return true
    default:
      return false
    }
  }

  private func canShareOnServer(_ sync: GitRemoteSyncState?) -> Bool {
    guard let sync else { return false }
    switch sync {
    case .youHaveUpdatesToShare, .upToDate, .noUpstream:
      return true
    default:
      return false
    }
  }

  private func banner(text: String, color: Color) -> some View {
    Text(text)
      .font(.subheadline)
      .foregroundColor(.white)
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(color)
      .cornerRadius(8)
  }
}

#Preview {
  WSVersionControlScreen(
    data: WorkspaceDTO(
      id: UUID(),
      name: "Demo",
      desc: "",
      defLang: "en",
      createdAt: Date(),
      updatedAt: Date(),
      lastAccessed: Date(),
      vcsRootPath: nil,
      vcsLastCommittedContentHash: nil
    )
  )
}