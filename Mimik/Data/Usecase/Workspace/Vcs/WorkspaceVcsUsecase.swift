//
//  WorkspaceVcsUsecase.swift
//  Mimik
//

import Foundation

final class WorkspaceVcsUsecase {
  private let workspaceRepository: WorkspaceRepository
  private let exportUsecase: ExportWorkspaceUsecase
  private let snapshotRepository: WorkspaceSnapshotRepository

  init(
    workspaceRepository: WorkspaceRepository,
    exportUsecase: ExportWorkspaceUsecase,
    snapshotRepository: WorkspaceSnapshotRepository
  ) {
    self.workspaceRepository = workspaceRepository
    self.exportUsecase = exportUsecase
    self.snapshotRepository = snapshotRepository
  }

  func loadStatus(for workspace: WorkspaceDTO) async -> GitRepositoryStatus {
    let root = WorkspaceVcsPaths.resolveRoot(storedPath: workspace.vcsRootPath, workspace: workspace)
    return GitCommandRunner.repositoryStatus(rootURL: root)
  }

  func loadRemoteSyncState(for workspace: WorkspaceDTO) async -> GitRemoteSyncState {
    let root = WorkspaceVcsPaths.resolveRoot(storedPath: workspace.vcsRootPath, workspace: workspace)
    guard GitCommandRunner.isInsideWorkTree(at: root) else { return .noRemote }
    _ = try? GitCommandRunner.fetch(at: root)
    return GitCommandRunner.remoteSyncState(at: root)
  }

  func initializeRepository(for workspace: WorkspaceDTO) async throws -> GitRepositoryStatus {
    let root = WorkspaceVcsPaths.resolveRoot(storedPath: workspace.vcsRootPath, workspace: workspace)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

    let plan = try await repositoryExportPlan(workspaceId: workspace.id)
    _ = try WorkspaceRepositorySnapshotIO.writeSplitSnapshot(plan: plan, to: root)

    if !GitCommandRunner.isInsideWorkTree(at: root) {
      try GitCommandRunner.initRepository(at: root)
    }
    try GitCommandRunner.stageAll(at: root)

    try await workspaceRepository.setVcsRootPath(id: workspace.id, path: root.path)
    return GitCommandRunner.repositoryStatus(rootURL: root)
  }

  func commit(
    workspace: WorkspaceDTO,
    message: String
  ) async throws -> GitRepositoryStatus {
    let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      throw GitCommandError.failed(command: "commit", stderr: "Commit message is required.")
    }

    let root = WorkspaceVcsPaths.resolveRoot(storedPath: workspace.vcsRootPath, workspace: workspace)
    guard GitCommandRunner.isInsideWorkTree(at: root) else {
      throw GitCommandError.invalidRepository(root)
    }

    let plan = try await repositoryExportPlan(workspaceId: workspace.id)
    try validateCommitWouldChange(plan: plan, workspace: workspace, root: root)
    guard try WorkspaceRepositorySnapshotIO.writeSplitSnapshot(plan: plan, to: root) else {
      throw GitCommandError.nothingToCommit
    }
    try GitCommandRunner.stageAll(at: root)

    let author = try MimikAuthorPreferences.identityForCommits()
    try GitCommandRunner.commit(at: root, message: trimmed, author: author)
    try await persistContentHash(workspaceId: workspace.id, plan: plan)
    return GitCommandRunner.repositoryStatus(rootURL: root)
  }

  /// Fast-forward from the server, then load repository files into this workspace.
  func getTeamChanges(for workspace: WorkspaceDTO) async throws -> GitRepositoryStatus {
    let root = try repositoryRoot(for: workspace)
    try GitCommandRunner.fetch(at: root)
    let sync = GitCommandRunner.remoteSyncState(at: root)
    if sync.needsPickAWinner {
      throw GitCommandError.syncVersionsDiverged
    }

    if case .teamHasUpdates = sync {
      try GitCommandRunner.pull(at: root)
    }
    try await applyRepositorySnapshot(to: workspace, root: root)
    return GitCommandRunner.repositoryStatus(rootURL: root)
  }

  func useTeamVersion(for workspace: WorkspaceDTO) async throws -> GitRepositoryStatus {
    let root = try repositoryRoot(for: workspace)
    try GitCommandRunner.resetHardToRemote(at: root)
    try await applyRepositorySnapshot(to: workspace, root: root)
    return GitCommandRunner.repositoryStatus(rootURL: root)
  }

  /// Export the app, commit if needed, then overwrite the server copy when histories diverged.
  func keepMyVersionOnServer(
    for workspace: WorkspaceDTO,
    commitMessage: String
  ) async throws -> GitRepositoryStatus {
    let root = try repositoryRoot(for: workspace)
    let plan = try await repositoryExportPlan(workspaceId: workspace.id)

    do {
      try validateCommitWouldChange(plan: plan, workspace: workspace, root: root)
      if try WorkspaceRepositorySnapshotIO.writeSplitSnapshot(plan: plan, to: root) {
        try GitCommandRunner.stageAll(at: root)
        let author = try MimikAuthorPreferences.identityForCommits()
        let trimmed = commitMessage.trimmingCharacters(in: .whitespacesAndNewlines)
        let message = trimmed.isEmpty ? "Update workspace snapshot" : trimmed
        try GitCommandRunner.commit(at: root, message: message, author: author)
        try await persistContentHash(workspaceId: workspace.id, plan: plan)
      }
    } catch GitCommandError.nothingToCommit {
      // Latest commit already matches the app; still allow replacing the server below.
    }

    try GitCommandRunner.fetch(at: root)
    let sync = GitCommandRunner.remoteSyncState(at: root)
    switch sync {
    case .bothChanged, .teamHasUpdates:
      try GitCommandRunner.forcePushWithLease(at: root)
    default:
      try GitCommandRunner.push(at: root)
    }
    return GitCommandRunner.repositoryStatus(rootURL: root)
  }

  func listCommits(for workspace: WorkspaceDTO, limit: Int = 50) async -> [GitCommitSummary] {
    let root = WorkspaceVcsPaths.resolveRoot(storedPath: workspace.vcsRootPath, workspace: workspace)
    guard GitCommandRunner.isInsideWorkTree(at: root) else { return [] }
    return GitCommandRunner.log(at: root, limit: limit)
  }

  func setRemoteOrigin(workspace: WorkspaceDTO, url: String) async throws -> GitRepositoryStatus {
    let root = try repositoryRoot(for: workspace)
    try GitCommandRunner.setRemoteOrigin(at: root, url: url)
    return GitCommandRunner.repositoryStatus(rootURL: root)
  }

  func push(workspace: WorkspaceDTO) async throws -> GitRepositoryStatus {
    let root = try repositoryRoot(for: workspace)
    try GitCommandRunner.fetch(at: root)
    let sync = GitCommandRunner.remoteSyncState(at: root)
    if sync.needsPickAWinner {
      throw GitCommandError.syncVersionsDiverged
    }
    if case .teamHasUpdates = sync {
      throw GitCommandError.failed(
        command: "push",
        stderr: "The server has newer saves. Use Get team changes first, or choose which version to keep below."
      )
    }
    try GitCommandRunner.push(at: root)
    return GitCommandRunner.repositoryStatus(rootURL: root)
  }

  private func repositoryRoot(for workspace: WorkspaceDTO) throws -> URL {
    let root = WorkspaceVcsPaths.resolveRoot(storedPath: workspace.vcsRootPath, workspace: workspace)
    guard GitCommandRunner.isInsideWorkTree(at: root) else {
      throw GitCommandError.invalidRepository(root)
    }
    return root
  }

  private func repositoryExportPlan(workspaceId: UUID) async throws -> RepositorySnapshotPlan {
    let snapshot = try await exportUsecase.exportForRepository(workspaceId: workspaceId)
    return try WorkspaceRepositorySnapshotIO.plan(for: snapshot)
  }

  private func validateCommitWouldChange(
    plan: RepositorySnapshotPlan,
    workspace: WorkspaceDTO,
    root: URL
  ) throws {
    if WorkspaceRepositorySnapshotIO.contentMatchesHead(plan: plan, at: root) {
      throw GitCommandError.nothingToCommit
    }
    if WorkspaceRepositorySnapshotIO.matchesStoredAndWorkingTree(
      plan: plan,
      storedContentHash: workspace.vcsLastCommittedContentHash,
      repoRoot: root
    ) {
      throw GitCommandError.nothingToCommit
    }
  }

  private func persistContentHash(workspaceId: UUID, plan: RepositorySnapshotPlan) async throws {
    _ = try await workspaceRepository.setVcsLastCommittedContentHash(
      id: workspaceId,
      hash: plan.contentHash
    )
  }

  private func applyRepositorySnapshot(to workspace: WorkspaceDTO, root: URL) async throws {
    let snapshot: WorkspaceSnapshotFile
    do {
      snapshot = try WorkspaceRepositorySnapshotIO.loadSnapshot(fromRepositoryRoot: root)
    } catch {
      snapshot = try WorkspaceRepositorySnapshotIO.loadSnapshot(
        fromRepositoryRoot: root,
        gitRevision: "HEAD"
      )
    }
    guard snapshot.workspace.id == workspace.id else {
      throw GitCommandError.snapshotWorkspaceMismatch
    }
    try snapshot.validateForImport()
    _ = try await snapshotRepository.replaceWorkspaceFromSnapshot(
      workspaceId: workspace.id,
      snapshot: snapshot
    )
    if let manifest = WorkspaceRepositorySnapshotIO.loadManifest(fromRepositoryRoot: root),
       let hash = manifest.contentHash
    {
      _ = try await workspaceRepository.setVcsLastCommittedContentHash(id: workspace.id, hash: hash)
    } else if let plan = try? WorkspaceRepositorySnapshotIO.plan(for: snapshot) {
      _ = try await workspaceRepository.setVcsLastCommittedContentHash(id: workspace.id, hash: plan.contentHash)
    }
  }
}