//
//  WorkspaceSnapshotRepository.swift
//  Mimik
//

import Foundation

protocol WorkspaceSnapshotRepository {
  func importSnapshot(
    _ snapshot: WorkspaceSnapshotFile,
    resolvedName: String
  ) async throws -> WorkspaceDTO

  func replaceWorkspaceFromSnapshot(
    workspaceId: UUID,
    snapshot: WorkspaceSnapshotFile
  ) async throws -> WorkspaceDTO
}

final class WorkspaceSnapshotRepositoryImpl: WorkspaceSnapshotRepository {
  private let localSource: WorkspaceSnapshotLocalDataSource

  init(localSource: WorkspaceSnapshotLocalDataSource) {
    self.localSource = localSource
  }

  func importSnapshot(
    _ snapshot: WorkspaceSnapshotFile,
    resolvedName: String
  ) async throws -> WorkspaceDTO {
    try await localSource.importSnapshot(snapshot, resolvedName: resolvedName)
  }

  func replaceWorkspaceFromSnapshot(
    workspaceId: UUID,
    snapshot: WorkspaceSnapshotFile
  ) async throws -> WorkspaceDTO {
    try await localSource.replaceWorkspaceFromSnapshot(workspaceId: workspaceId, snapshot)
  }
}