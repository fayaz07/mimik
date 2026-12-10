//
//  WorkspaceSnapshotMerger.swift
//  Mimik
//

import Foundation

/// Merges workspace snapshots by stable IDs so local-only and remote-only entities both survive.
///
/// Same UUID ⇒ one record wins on `updatedAt`. If timestamps tie, **remote** wins so renames and
/// other team edits on the server apply when you Sync from remote.
enum WorkspaceSnapshotMerger {
  static func merge(local: WorkspaceSnapshotFile, remote: WorkspaceSnapshotFile) -> WorkspaceSnapshotFile {
    precondition(local.workspace.id == remote.workspace.id, "Workspace id must match")

    let workspace = mergeWorkspace(local: local.workspace, remote: remote.workspace)
    let languages = mergeById(local: local.languages, remote: remote.languages, id: \.id, updatedAt: \.updatedAt)
    let apps = mergeById(local: local.apps, remote: remote.apps, id: \.id, updatedAt: \.updatedAt)
    let groups = mergeById(
      local: local.translationGroups,
      remote: remote.translationGroups,
      id: \.id,
      updatedAt: \.updatedAt
    )
    let keys = mergeById(
      local: local.translationKeys,
      remote: remote.translationKeys,
      id: \.id,
      updatedAt: \.updatedAt
    )
    let values = mergeValues(local: local.translationValues, remote: remote.translationValues)

    return WorkspaceSnapshotFile(
      schemaVersion: max(local.schemaVersion, remote.schemaVersion),
      format: local.format,
      exportedAt: Date(timeIntervalSince1970: 0),
      workspace: workspace,
      languages: languages,
      apps: apps,
      translationGroups: groups,
      translationKeys: keys,
      translationValues: values
    )
  }

  private static func mergeWorkspace(
    local: WorkspaceExportRecord,
    remote: WorkspaceExportRecord
  ) -> WorkspaceExportRecord {
    WorkspaceExportRecord(
      id: local.id,
      name: pick(local.name, remote.name, localDate: local.updatedAt, remoteDate: remote.updatedAt),
      description: pick(
        local.description,
        remote.description,
        localDate: local.updatedAt,
        remoteDate: remote.updatedAt
      ),
      defaultLanguageCode: pick(
        local.defaultLanguageCode,
        remote.defaultLanguageCode,
        localDate: local.updatedAt,
        remoteDate: remote.updatedAt
      ),
      createdAt: min(local.createdAt, remote.createdAt),
      updatedAt: max(local.updatedAt, remote.updatedAt),
      lastAccessed: max(local.lastAccessed, remote.lastAccessed)
    )
  }

  private static func mergeById<T>(
    local: [T],
    remote: [T],
    id: KeyPath<T, UUID>,
    updatedAt: KeyPath<T, Date>
  ) -> [T] {
    var byId: [UUID: T] = [:]
    for item in local {
      byId[item[keyPath: id]] = item
    }
    for item in remote {
      let itemId = item[keyPath: id]
      if let existing = byId[itemId] {
        byId[itemId] = preferredOnConflict(existing, item, updatedAt: updatedAt)
      } else {
        byId[itemId] = item
      }
    }
    return byId.values.sorted { $0[keyPath: id].uuidString < $1[keyPath: id].uuidString }
  }

  private static func mergeValues(
    local: [WorkspaceTranslationValueExportRecord],
    remote: [WorkspaceTranslationValueExportRecord]
  ) -> [WorkspaceTranslationValueExportRecord] {
    var byId: [UUID: WorkspaceTranslationValueExportRecord] = [:]
    var byNaturalKey: [String: WorkspaceTranslationValueExportRecord] = [:]

    func naturalKey(_ value: WorkspaceTranslationValueExportRecord) -> String {
      let appPart = value.appId?.uuidString ?? "—"
      return "\(value.keyId.uuidString)|\(value.languageCode)|\(appPart)"
    }

    func ingest(_ value: WorkspaceTranslationValueExportRecord) {
      byId[value.id] = value
      byNaturalKey[naturalKey(value)] = value
    }

    for value in local { ingest(value) }
    for value in remote {
      if let existing = byId[value.id] {
        let chosen =
          existing.updatedAt > value.updatedAt
            ? existing : value
        byId[value.id] = chosen
        byNaturalKey[naturalKey(chosen)] = chosen
        continue
      }
      let key = naturalKey(value)
      if let existing = byNaturalKey[key] {
        let chosen =
          existing.updatedAt > value.updatedAt
            ? existing : value
        byId.removeValue(forKey: existing.id)
        ingest(chosen)
      } else {
        ingest(value)
      }
    }

    return byId.values.sorted {
      if $0.keyId != $1.keyId { return $0.keyId.uuidString < $1.keyId.uuidString }
      if $0.languageCode != $1.languageCode { return $0.languageCode < $1.languageCode }
      return ($0.appId?.uuidString ?? "") < ($1.appId?.uuidString ?? "")
    }
  }

  /// Remote wins when `updatedAt` is equal — important for propagated renames (same group id, new name).
  private static func preferredOnConflict<T>(
    _ local: T,
    _ remote: T,
    updatedAt: KeyPath<T, Date>
  ) -> T {
    local[keyPath: updatedAt] > remote[keyPath: updatedAt] ? local : remote
  }

  private static func pick(
    _ localValue: String,
    _ remoteValue: String,
    localDate: Date,
    remoteDate: Date
  ) -> String {
    remoteDate >= localDate ? remoteValue : localValue
  }
}