//
//  MimikWorkspaceExportSchema.swift
//  Mimik
//

import Foundation

/// Single source of truth for workspace backup file versioning.
/// Bump `currentVersion` when the on-disk JSON shape changes and add a migration path in import.
enum MimikWorkspaceExportSchema {
  /// Version written into every exported file (`schemaVersion` field).
  static let currentVersion = 1

  /// Oldest export version this app can import.
  static let minimumImportableVersion = 1

  /// Identifies the payload inside a `.json` file (alongside `schemaVersion`).
  static let formatIdentifier = "mimik.workspace"

  /// Suggested extension for workspace backups (still JSON; e.g. `MyApp.mimik.json`).
  static let preferredFilenameExtension = "mimik.json"
}