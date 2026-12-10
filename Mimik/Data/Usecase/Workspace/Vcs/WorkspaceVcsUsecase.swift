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

  func loadRemoteSyncState(
    for workspace: WorkspaceDTO,
    fetchFromServer: Bool = false
  ) async -> GitRemoteSyncState {
    let root = WorkspaceVcsPaths.resolveRoot(storedPath: workspace.vcsRootPath, workspace: workspace)
    guard GitCommandRunner.isInsideWorkTree(at: root) else { return .noRemote }
    if fetchFromServer {
      try? GitCommandRunner.fetch(at: root)
    }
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

  /// Fetches the remote snapshot, merges it with this workspace in Core Data, rewrites the repo, and commits.
  func syncFromRemote(for workspace: WorkspaceDTO) async throws -> GitRepositoryStatus {
    let root = try repositoryRoot(for: workspace)
    try GitCommandRunner.fetch(at: root)
    let branch = GitCommandRunner.currentBranch(at: root) ?? "main"
    guard GitCommandRunner.remoteBranchExists(at: root, branch: branch) else {
      throw GitCommandError.remoteBranchNotFound
    }

    let localSnapshot = try await exportUsecase.exportForRepository(workspaceId: workspace.id)
    let remoteRevision = "origin/\(branch)"
    let remoteSnapshot = try WorkspaceRepositorySnapshotIO.loadSnapshot(
      fromRepositoryRoot: root,
      gitRevision: remoteRevision
    )

    guard remoteSnapshot.workspace.id == workspace.id else {
      throw GitCommandError.snapshotWorkspaceMismatch
    }

    let merged = WorkspaceSnapshotMerger.merge(local: localSnapshot, remote: remoteSnapshot)
    try merged.validateForImport()

    _ = try await snapshotRepository.replaceWorkspaceFromSnapshot(
      workspaceId: workspace.id,
      snapshot: merged
    )

    try GitCommandRunner.resetHardToRemote(at: root)

    let plan = try WorkspaceRepositorySnapshotIO.plan(for: merged)
    _ = try WorkspaceRepositorySnapshotIO.writeSplitSnapshot(plan: plan, to: root)
    try GitCommandRunner.stageAll(at: root)

    if try GitCommandRunner.hasStagedOrUnstagedChanges(at: root) {
      let author = try MimikAuthorPreferences.identityForCommits()
      try GitCommandRunner.commit(
        at: root,
        message: "Sync workspace with remote",
        author: author
      )
    }

    try await persistContentHash(workspaceId: workspace.id, plan: plan)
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