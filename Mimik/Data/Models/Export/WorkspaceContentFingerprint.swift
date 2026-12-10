//
//  WorkspaceContentFingerprint.swift
//  Mimik
//

import CryptoKit
import Foundation

enum WorkspaceContentFingerprint {
  static func sha256Hex(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
  }

  static func aggregateHash(fileHashes: [String: String]) -> String {
    let body =
      fileHashes
      .sorted { $0.key < $1.key }
      .map { "\($0.key)\t\($0.value)" }
      .joined(separator: "\n")
    let data = Data(body.utf8)
    return sha256Hex(data)
  }
}

struct RepositorySnapshotPlan: Sendable {
  let snapshot: WorkspaceSnapshotFile
  let fileHashes: [String: String]
  let contentHash: String

  var manifest: WorkspaceRepositoryManifest {
    WorkspaceRepositoryManifest(
      schemaVersion: snapshot.schemaVersion,
      format: snapshot.format,
      layout: MimikWorkspaceExportSchema.repositoryLayoutSplitV1,
      workspaceId: snapshot.workspace.id,
      contentHash: contentHash,
      fileHashes: fileHashes
    )
  }
}