//
//  ImportWorkspaceUsecase.swift
//  Mimik
//

import Foundation

final class ImportWorkspaceUsecase {
  private let workspaceRepository: WorkspaceRepository
  private let snapshotRepository: WorkspaceSnapshotRepository

  init(
    workspaceRepository: WorkspaceRepository,
    snapshotRepository: WorkspaceSnapshotRepository
  ) {
    self.workspaceRepository = workspaceRepository
    self.snapshotRepository = snapshotRepository
  }

  func importFromData(_ data: Data) async throws -> WorkspaceDTO {
    let snapshot: WorkspaceSnapshotFile
    do {
      snapshot = try WorkspaceSnapshotCodec.decode(data: data)
    } catch {
      throw WorkspaceSnapshotError.importFailed("Couldn't read the backup file. Make sure it's a valid Mimik workspace JSON.")
    }

    try snapshot.validateForImport()

    let resolvedName = try await uniqueWorkspaceName(
      preferred: snapshot.workspace.name
    )

    return try await snapshotRepository.importSnapshot(
      snapshot,
      resolvedName: resolvedName
    )
  }

  func importFromURL(_ url: URL) async throws -> WorkspaceDTO {
    let data: Data
    do {
      data = try Data(contentsOf: url)
    } catch {
      throw WorkspaceSnapshotError.importFailed("Couldn't open the selected file.")
    }
    return try await importFromData(data)
  }

  private func uniqueWorkspaceName(preferred name: String) async throws -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let base = trimmed.isEmpty ? "Imported workspace" : trimmed

    if try await workspaceRepository.findByName(name: base).isEmpty {
      return base
    }

    var index = 2
    while index < 10_000 {
      let candidate = "\(base) (\(index))"
      if try await workspaceRepository.findByName(name: candidate).isEmpty {
        return candidate
      }
      index += 1
    }

    throw WorkspaceSnapshotError.importFailed("Too many workspaces share this name. Rename the backup or delete a duplicate workspace first.")
  }
}