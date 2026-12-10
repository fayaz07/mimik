//
//  WSVersionControlViewModel.swift
//  Mimik
//

import Foundation

@Observable
final class WSVersionControlViewModel {
  private let vcsUsecase: WorkspaceVcsUsecase
  private let getWorkspaceUsecase: GetWorkspaceUsecase

  init(
    vcsUsecase: WorkspaceVcsUsecase,
    getWorkspaceUsecase: GetWorkspaceUsecase
  ) {
    self.vcsUsecase = vcsUsecase
    self.getWorkspaceUsecase = getWorkspaceUsecase
  }

  var workspace: WorkspaceDTO?
  var status: GitRepositoryStatus?
  var remoteSync: GitRemoteSyncState?
  var commits: [GitCommitSummary] = []
  var commitMessage: String = ""
  var remoteURL: String = ""
  var authorName: String = MimikAuthorPreferences.name
  var authorEmail: String = MimikAuthorPreferences.email
  var isLoading = false
  var isSubmitting = false
  var errorMessage: String?
  var successMessage: String?

  private var messageDismissTask: Task<Void, Never>?

  private func presentSuccess(_ message: String) {
    messageDismissTask?.cancel()
    errorMessage = nil
    successMessage = message
    messageDismissTask = scheduleMessageDismiss()
  }

  private func presentError(_ message: String) {
    messageDismissTask?.cancel()
    successMessage = nil
    errorMessage = message
    messageDismissTask = scheduleMessageDismiss()
  }

  private func scheduleMessageDismiss() -> Task<Void, Never> {
    Task {
      try? await Task.sleep(for: .seconds(4))
      guard !Task.isCancelled else { return }
      await MainActor.run {
        successMessage = nil
        errorMessage = nil
      }
    }
  }

  func loadAuthorFromPreferences() {
    authorName = MimikAuthorPreferences.name
    authorEmail = MimikAuthorPreferences.email
  }

  func saveAuthor() {
    let wasConfigured = MimikAuthorPreferences.isConfigured
    MimikAuthorPreferences.name = authorName.trimmingCharacters(in: .whitespacesAndNewlines)
    MimikAuthorPreferences.email = authorEmail.trimmingCharacters(in: .whitespacesAndNewlines)
    presentSuccess(
      wasConfigured
        ? "Author updated."
        : "Author saved. You can commit workspace snapshots now."
    )
    if let workspace {
      Task {
        let updated = await vcsUsecase.loadStatus(for: workspace)
        await MainActor.run { status = updated }
      }
    }
  }

  var isAuthorValid: Bool {
    let name = authorName.trimmingCharacters(in: .whitespacesAndNewlines)
    let email = authorEmail.trimmingCharacters(in: .whitespacesAndNewlines)
    return !name.isEmpty && !email.isEmpty
  }

  func refresh(workspaceId: UUID) {
    isLoading = true
    errorMessage = nil
    loadAuthorFromPreferences()
    Task {
      do {
        let ws = try await getWorkspaceUsecase.get(id: workspaceId)
        let repoStatus = await vcsUsecase.loadStatus(for: ws)
        let sync = await vcsUsecase.loadRemoteSyncState(for: ws)
        let history =
          repoStatus.isGitRepository
          ? await vcsUsecase.listCommits(for: ws)
          : []
        await MainActor.run {
          workspace = ws
          status = repoStatus
          remoteSync = sync
          commits = history
          remoteURL = repoStatus.remoteOriginURL ?? remoteURL
          errorMessage = nil
          isLoading = false
        }
      } catch {
        await MainActor.run {
          presentError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
          isLoading = false
        }
      }
    }
  }

  func initializeRepository(workspaceId: UUID) {
    guard let workspace else { return }
    isSubmitting = true
    errorMessage = nil
    successMessage = nil
    Task {
      do {
        let repoStatus = try await vcsUsecase.initializeRepository(for: workspace)
        let ws = try await getWorkspaceUsecase.get(id: workspaceId)
        await MainActor.run {
          self.workspace = ws
          status = repoStatus
          commits = []
          isSubmitting = false
          presentSuccess("Git repository created. Set your author details next.")
        }
      } catch {
        await MainActor.run {
          presentError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
          isSubmitting = false
        }
      }
    }
  }

  func saveAndCommit(workspaceId: UUID) {
    guard let workspace else { return }
    saveAuthorSilently()
    isSubmitting = true
    errorMessage = nil
    successMessage = nil
    Task {
      do {
        let repoStatus = try await vcsUsecase.commit(
          workspace: workspace,
          message: commitMessage
        )
        await finishWorkspaceAction(
          workspaceId: workspaceId,
          repoStatus: repoStatus,
          success: "Committed workspace snapshot."
        )
        await MainActor.run {
          commitMessage = ""
          isSubmitting = false
        }
      } catch {
        await MainActor.run {
          presentError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
          isSubmitting = false
        }
      }
    }
  }

  func saveRemote(workspaceId: UUID, onComplete: ((Bool) -> Void)? = nil) {
    guard let workspace else { return }
    isSubmitting = true
    errorMessage = nil
    successMessage = nil
    Task {
      do {
        let repoStatus = try await vcsUsecase.setRemoteOrigin(
          workspace: workspace,
          url: remoteURL
        )
        await MainActor.run {
          status = repoStatus
          remoteURL = repoStatus.remoteOriginURL ?? remoteURL
          isSubmitting = false
          presentSuccess("Remote saved.")
          onComplete?(true)
        }
      } catch {
        await MainActor.run {
          presentError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
          isSubmitting = false
          onComplete?(false)
        }
      }
    }
  }

  func push(workspaceId: UUID) {
    guard let workspace else { return }
    isSubmitting = true
    errorMessage = nil
    successMessage = nil
    Task {
      do {
        let repoStatus = try await vcsUsecase.push(workspace: workspace)
        await finishWorkspaceAction(
          workspaceId: workspaceId,
          repoStatus: repoStatus,
          success: "Shared on the server."
        )
        await MainActor.run { isSubmitting = false }
      } catch {
        await MainActor.run {
          presentError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
          isSubmitting = false
        }
      }
    }
  }

  func getTeamChanges(workspaceId: UUID) {
    guard let workspace else { return }
    isSubmitting = true
    errorMessage = nil
    successMessage = nil
    Task {
      do {
        let repoStatus = try await vcsUsecase.getTeamChanges(for: workspace)
        await finishWorkspaceAction(
          workspaceId: workspaceId,
          repoStatus: repoStatus,
          success: "Loaded the team's version into this workspace."
        )
        await MainActor.run { isSubmitting = false }
      } catch {
        await MainActor.run {
          presentError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
          isSubmitting = false
        }
      }
    }
  }

  func useTeamVersion(workspaceId: UUID) {
    guard let workspace else { return }
    isSubmitting = true
    errorMessage = nil
    successMessage = nil
    Task {
      do {
        let repoStatus = try await vcsUsecase.useTeamVersion(for: workspace)
        await finishWorkspaceAction(
          workspaceId: workspaceId,
          repoStatus: repoStatus,
          success: "This workspace now matches the team copy on the server."
        )
        await MainActor.run { isSubmitting = false }
      } catch {
        await MainActor.run {
          presentError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
          isSubmitting = false
        }
      }
    }
  }

  func keepMyVersionOnServer(workspaceId: UUID) {
    guard let workspace else { return }
    isSubmitting = true
    errorMessage = nil
    successMessage = nil
    Task {
      do {
        let repoStatus = try await vcsUsecase.keepMyVersionOnServer(
          for: workspace,
          commitMessage: commitMessage
        )
        await finishWorkspaceAction(
          workspaceId: workspaceId,
          repoStatus: repoStatus,
          success: "Your version is now on the server."
        )
        await MainActor.run { isSubmitting = false }
      } catch {
        await MainActor.run {
          presentError((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
          isSubmitting = false
        }
      }
    }
  }

  var hasRemoteConfigured: Bool {
    let trimmed = remoteURL.trimmingCharacters(in: .whitespacesAndNewlines)
    return !trimmed.isEmpty || status?.remoteOriginURL != nil
  }

  private func saveAuthorSilently() {
    MimikAuthorPreferences.name = authorName.trimmingCharacters(in: .whitespacesAndNewlines)
    MimikAuthorPreferences.email = authorEmail.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private func finishWorkspaceAction(
    workspaceId: UUID,
    repoStatus: GitRepositoryStatus,
    success: String
  ) async {
    guard let workspace else { return }
    let sync = await vcsUsecase.loadRemoteSyncState(for: workspace)
    let history = await vcsUsecase.listCommits(for: workspace)
    let ws = try? await getWorkspaceUsecase.get(id: workspaceId)
    await MainActor.run {
      if let ws { self.workspace = ws }
      status = repoStatus
      remoteSync = sync
      commits = history
      presentSuccess(success)
    }
  }
}