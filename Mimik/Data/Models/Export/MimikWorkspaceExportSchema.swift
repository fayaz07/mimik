//
//  MimikWorkspaceExportSchema.swift
//  Mimik
//

import Foundation

/// Single source of truth for workspace backup file versioning.
/// Bump `currentVersion` when the on-disk JSON shape changes and add a migration path in import.
enum MimikWorkspaceExportSchema {
  /// Version written into every exported file (`schemaVersion` field).
  static let currentVersion = 2

  /// Oldest export version this app can import.
  static let minimumImportableVersion = 1

  /// Identifies the payload inside a `.json` file (alongside `schemaVersion`).
  static let formatIdentifier = "mimik.workspace"

  /// Suggested extension for workspace backups (still JSON; e.g. `MyApp.mimik.json`).
  static let preferredFilenameExtension = "mimik.json"

  /// Legacy single-file repo snapshot (import still supported).
  static let legacyRepositorySnapshotFileName = "workspace.mimik.json"

  /// Root folder inside a workspace Git repository (`mimik/...`).
  static let repositoryDirectoryName = "mimik"

  /// Layout tag stored in `mimik/manifest.json`.
  static let repositoryLayoutSplitV1 = "split-v1"

  static let repositoryManifestFileName = "manifest.json"
  static let repositoryWorkspaceFileName = "workspace.json"
  static let repositoryLanguagesFileName = "languages.json"
  static let repositoryAppsFileName = "apps.json"
  static let repositoryGroupsDirectoryName = "groups"
  static let repositoryKeysDirectoryName = "keys"
  static let repositoryValuesDirectoryName = "values"
}