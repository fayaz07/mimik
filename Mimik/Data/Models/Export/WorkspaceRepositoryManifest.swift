//
//  WorkspaceRepositoryManifest.swift
//  Mimik
//

import Foundation

struct WorkspaceRepositoryManifest: Codable, Equatable, Sendable {
  let schemaVersion: Int
  let format: String
  let layout: String
  let workspaceId: UUID
  /// SHA-256 over sorted `fileHashes` entries (quick commit / sync checks).
  let contentHash: String?
  let fileHashes: [String: String]?
}

private struct LanguagesEnvelope: Codable, Equatable {
  let languages: [WorkspaceLanguageExportRecord]
}

private struct AppsEnvelope: Codable, Equatable {
  let apps: [WorkspaceAppExportRecord]
}

private struct ValuesEnvelope: Codable, Equatable {
  let values: [WorkspaceTranslationValueExportRecord]
}

enum WorkspaceRepositorySnapshotIO {
  private static let fm = FileManager.default

  static func mimikDirectory(at repoRoot: URL) -> URL {
    repoRoot.appendingPathComponent(MimikWorkspaceExportSchema.repositoryDirectoryName, isDirectory: true)
  }

  static func plan(for snapshot: WorkspaceSnapshotFile) throws -> RepositorySnapshotPlan {
    var hashes: [String: String] = [:]
    let groupsDir = MimikWorkspaceExportSchema.repositoryGroupsDirectoryName
    let keysDir = MimikWorkspaceExportSchema.repositoryKeysDirectoryName
    let valuesDir = MimikWorkspaceExportSchema.repositoryValuesDirectoryName

    hashes[MimikWorkspaceExportSchema.repositoryWorkspaceFileName] = try hashEncoded(snapshot.workspace)
    hashes[MimikWorkspaceExportSchema.repositoryLanguagesFileName] = try hashEncoded(
      LanguagesEnvelope(languages: snapshot.languages)
    )
    hashes[MimikWorkspaceExportSchema.repositoryAppsFileName] = try hashEncoded(
      AppsEnvelope(apps: snapshot.apps)
    )

    for group in snapshot.translationGroups {
      let path = "\(groupsDir)/\(group.id.uuidString).json"
      hashes[path] = try hashEncoded(group)
    }
    for key in snapshot.translationKeys {
      let path = "\(keysDir)/\(key.id.uuidString).json"
      hashes[path] = try hashEncoded(key)
    }
    let valuesByKey = Dictionary(grouping: snapshot.translationValues, by: \.keyId)
    for (keyId, keyValues) in valuesByKey {
      let path = "\(valuesDir)/\(keyId.uuidString).json"
      hashes[path] = try hashEncoded(ValuesEnvelope(values: keyValues))
    }

    let contentHash = WorkspaceContentFingerprint.aggregateHash(fileHashes: hashes)
    return RepositorySnapshotPlan(
      snapshot: snapshot,
      fileHashes: hashes,
      contentHash: contentHash
    )
  }

  static func loadManifest(
    fromRepositoryRoot repoRoot: URL,
    gitRevision: String? = nil
  ) -> WorkspaceRepositoryManifest? {
    let relative = "\(MimikWorkspaceExportSchema.repositoryDirectoryName)/\(MimikWorkspaceExportSchema.repositoryManifestFileName)"
    if let gitRevision,
       let data = GitCommandRunner.fileContents(at: repoRoot, revision: gitRevision, path: relative)
    {
      return try? WorkspaceSnapshotCodec.decodeValue(WorkspaceRepositoryManifest.self, from: data)
    }
    let url = mimikDirectory(at: repoRoot)
      .appendingPathComponent(MimikWorkspaceExportSchema.repositoryManifestFileName)
    guard let data = try? Data(contentsOf: url) else { return nil }
    return try? WorkspaceSnapshotCodec.decodeValue(WorkspaceRepositoryManifest.self, from: data)
  }

  static func contentMatchesHead(plan: RepositorySnapshotPlan, at repoRoot: URL) -> Bool {
    guard GitCommandRunner.hasCommits(at: repoRoot) else { return false }
    if let headManifest = loadManifest(fromRepositoryRoot: repoRoot, gitRevision: "HEAD"),
       let headHash = headManifest.contentHash,
       headHash == plan.contentHash
    {
      return true
    }
    guard
      let headSnapshot = try? loadSnapshot(fromRepositoryRoot: repoRoot, gitRevision: "HEAD")
    else {
      return false
    }
    return headSnapshot.equalsIgnoringExportTimestamp(plan.snapshot)
  }

  static func matchesStoredAndWorkingTree(
    plan: RepositorySnapshotPlan,
    storedContentHash: String?,
    repoRoot: URL
  ) -> Bool {
    guard storedContentHash == plan.contentHash else { return false }
    let legacy = repoRoot.appendingPathComponent(MimikWorkspaceExportSchema.legacyRepositorySnapshotFileName)
    return diskMatchesPlan(plan, repoRoot: repoRoot) && !fm.fileExists(atPath: legacy.path)
  }

  /// Writes split layout files; returns `true` if anything on disk changed.
  @discardableResult
  static func writeSplitSnapshot(plan: RepositorySnapshotPlan, to repoRoot: URL) throws -> Bool {
    if diskMatchesPlan(plan, repoRoot: repoRoot),
       !fm.fileExists(
         atPath: repoRoot.appendingPathComponent(MimikWorkspaceExportSchema.legacyRepositorySnapshotFileName).path
       )
    {
      return false
    }

    let snapshot = plan.snapshot
    let mimikRoot = mimikDirectory(at: repoRoot)
    try fm.createDirectory(at: mimikRoot, withIntermediateDirectories: true)

    var changed = false
    changed =
      try writeJSON(snapshot.workspace, to: fileURL(mimikRoot, MimikWorkspaceExportSchema.repositoryWorkspaceFileName))
      || changed

    let langs = LanguagesEnvelope(languages: snapshot.languages)
    changed =
      try writeJSON(langs, to: fileURL(mimikRoot, MimikWorkspaceExportSchema.repositoryLanguagesFileName))
      || changed

    let apps = AppsEnvelope(apps: snapshot.apps)
    changed =
      try writeJSON(apps, to: fileURL(mimikRoot, MimikWorkspaceExportSchema.repositoryAppsFileName))
      || changed

    changed =
      try writeEntityFiles(
        snapshot.translationGroups,
        directory: mimikRoot.appendingPathComponent(MimikWorkspaceExportSchema.repositoryGroupsDirectoryName)
      ) || changed

    changed =
      try writeEntityFiles(
        snapshot.translationKeys,
        directory: mimikRoot.appendingPathComponent(MimikWorkspaceExportSchema.repositoryKeysDirectoryName)
      ) || changed

    changed =
      try writeValueFiles(
        snapshot.translationValues,
        directory: mimikRoot.appendingPathComponent(MimikWorkspaceExportSchema.repositoryValuesDirectoryName)
      ) || changed

    changed =
      try writeJSON(plan.manifest, to: fileURL(mimikRoot, MimikWorkspaceExportSchema.repositoryManifestFileName))
      || changed

    let legacy = repoRoot.appendingPathComponent(MimikWorkspaceExportSchema.legacyRepositorySnapshotFileName)
    if fm.fileExists(atPath: legacy.path) {
      try fm.removeItem(at: legacy)
      changed = true
    }

    return changed
  }

  @discardableResult
  static func writeSplitSnapshot(_ snapshot: WorkspaceSnapshotFile, to repoRoot: URL) throws -> Bool {
    try writeSplitSnapshot(plan: plan(for: snapshot), to: repoRoot)
  }

  static func loadSnapshot(fromRepositoryRoot repoRoot: URL) throws -> WorkspaceSnapshotFile {
    if usesSplitLayout(at: repoRoot) {
      return try loadSplitSnapshot(from: mimikDirectory(at: repoRoot))
    }
    return try loadLegacyMonolith(from: repoRoot)
  }

  static func loadSnapshot(fromRepositoryRoot repoRoot: URL, gitRevision: String) throws -> WorkspaceSnapshotFile {
    let splitManifestPath = "\(MimikWorkspaceExportSchema.repositoryDirectoryName)/\(MimikWorkspaceExportSchema.repositoryManifestFileName)"
    if GitCommandRunner.fileContents(at: repoRoot, revision: gitRevision, path: splitManifestPath) != nil {
      return try loadSplitSnapshot(fromGitRoot: repoRoot, revision: gitRevision)
    }
    let legacy = MimikWorkspaceExportSchema.legacyRepositorySnapshotFileName
    guard
      let data = GitCommandRunner.fileContents(at: repoRoot, revision: gitRevision, path: legacy)
    else {
      throw WorkspaceSnapshotError.importFailed("No workspace backup found in the repository.")
    }
    return try WorkspaceSnapshotCodec.decode(data: data)
  }

  static func usesSplitLayout(at repoRoot: URL) -> Bool {
    let manifest = mimikDirectory(at: repoRoot)
      .appendingPathComponent(MimikWorkspaceExportSchema.repositoryManifestFileName)
    return fm.fileExists(atPath: manifest.path)
  }

  private static func loadLegacyMonolith(from repoRoot: URL) throws -> WorkspaceSnapshotFile {
    let url = repoRoot.appendingPathComponent(MimikWorkspaceExportSchema.legacyRepositorySnapshotFileName)
    guard fm.fileExists(atPath: url.path) else {
      throw WorkspaceSnapshotError.importFailed("No workspace backup found in the repository.")
    }
    let data = try Data(contentsOf: url)
    return try WorkspaceSnapshotCodec.decode(data: data)
  }

  private static func loadSplitSnapshot(from mimikRoot: URL) throws -> WorkspaceSnapshotFile {
    let manifest: WorkspaceRepositoryManifest = try readJSON(
      from: fileURL(mimikRoot, MimikWorkspaceExportSchema.repositoryManifestFileName)
    )
    guard manifest.layout == MimikWorkspaceExportSchema.repositoryLayoutSplitV1 else {
      throw WorkspaceSnapshotError.importFailed("Unsupported repository layout \"\(manifest.layout)\".")
    }

    let workspace: WorkspaceExportRecord = try readJSON(
      from: fileURL(mimikRoot, MimikWorkspaceExportSchema.repositoryWorkspaceFileName)
    )
    let languages: LanguagesEnvelope = try readJSON(
      from: fileURL(mimikRoot, MimikWorkspaceExportSchema.repositoryLanguagesFileName)
    )
    let apps: AppsEnvelope = try readJSON(
      from: fileURL(mimikRoot, MimikWorkspaceExportSchema.repositoryAppsFileName)
    )
    let groups: [WorkspaceTranslationGroupExportRecord] = try readEntityDirectory(
      mimikRoot.appendingPathComponent(MimikWorkspaceExportSchema.repositoryGroupsDirectoryName)
    )
    let keys: [WorkspaceTranslationKeyExportRecord] = try readEntityDirectory(
      mimikRoot.appendingPathComponent(MimikWorkspaceExportSchema.repositoryKeysDirectoryName)
    )
    let values = try readValuesDirectory(
      mimikRoot.appendingPathComponent(MimikWorkspaceExportSchema.repositoryValuesDirectoryName)
    )

    return WorkspaceSnapshotFile(
      schemaVersion: manifest.schemaVersion,
      format: manifest.format,
      exportedAt: Date(timeIntervalSince1970: 0),
      workspace: workspace,
      languages: languages.languages,
      apps: apps.apps,
      translationGroups: groups,
      translationKeys: keys,
      translationValues: values
    )
  }

  private static func loadSplitSnapshot(fromGitRoot repoRoot: URL, revision: String) throws -> WorkspaceSnapshotFile {
    let prefix = MimikWorkspaceExportSchema.repositoryDirectoryName
    func gitLoad<T: Decodable>(_ path: String) throws -> T {
      guard let data = GitCommandRunner.fileContents(at: repoRoot, revision: revision, path: path) else {
        throw WorkspaceSnapshotError.importFailed("Missing \(path) at \(revision).")
      }
      return try WorkspaceSnapshotCodec.decodeValue(T.self, from: data)
    }

    let manifest: WorkspaceRepositoryManifest = try gitLoad("\(prefix)/\(MimikWorkspaceExportSchema.repositoryManifestFileName)")
    guard manifest.layout == MimikWorkspaceExportSchema.repositoryLayoutSplitV1 else {
      throw WorkspaceSnapshotError.importFailed("Unsupported repository layout \"\(manifest.layout)\".")
    }

    let workspace: WorkspaceExportRecord = try gitLoad("\(prefix)/\(MimikWorkspaceExportSchema.repositoryWorkspaceFileName)")
    let languages: LanguagesEnvelope = try gitLoad("\(prefix)/\(MimikWorkspaceExportSchema.repositoryLanguagesFileName)")
    let apps: AppsEnvelope = try gitLoad("\(prefix)/\(MimikWorkspaceExportSchema.repositoryAppsFileName)")

    let paths = GitCommandRunner.listTrackedFiles(
      at: repoRoot,
      revision: revision,
      under: prefix
    )

    var groups: [WorkspaceTranslationGroupExportRecord] = []
    var keys: [WorkspaceTranslationKeyExportRecord] = []
    var values: [WorkspaceTranslationValueExportRecord] = []

    let groupsPrefix = "\(prefix)/\(MimikWorkspaceExportSchema.repositoryGroupsDirectoryName)/"
    let keysPrefix = "\(prefix)/\(MimikWorkspaceExportSchema.repositoryKeysDirectoryName)/"
    let valuesPrefix = "\(prefix)/\(MimikWorkspaceExportSchema.repositoryValuesDirectoryName)/"

    for path in paths {
      if path.hasPrefix(groupsPrefix), path.hasSuffix(".json"),
         let data = GitCommandRunner.fileContents(at: repoRoot, revision: revision, path: path)
      {
        groups.append(try WorkspaceSnapshotCodec.decodeValue(WorkspaceTranslationGroupExportRecord.self, from: data))
      } else if path.hasPrefix(keysPrefix), path.hasSuffix(".json"),
                let data = GitCommandRunner.fileContents(at: repoRoot, revision: revision, path: path)
      {
        keys.append(try WorkspaceSnapshotCodec.decodeValue(WorkspaceTranslationKeyExportRecord.self, from: data))
      } else if path.hasPrefix(valuesPrefix), path.hasSuffix(".json"),
                let data = GitCommandRunner.fileContents(at: repoRoot, revision: revision, path: path)
      {
        let envelope = try WorkspaceSnapshotCodec.decodeValue(ValuesEnvelope.self, from: data)
        values.append(contentsOf: envelope.values)
      }
    }

    return WorkspaceSnapshotFile(
      schemaVersion: manifest.schemaVersion,
      format: manifest.format,
      exportedAt: Date(timeIntervalSince1970: 0),
      workspace: workspace,
      languages: languages.languages,
      apps: apps.apps,
      translationGroups: groups,
      translationKeys: keys,
      translationValues: values
    )
  }

  private static func fileURL(_ mimikRoot: URL, _ name: String) -> URL {
    mimikRoot.appendingPathComponent(name)
  }

  @discardableResult
  private static func writeJSON<T: Encodable>(_ value: T, to url: URL) throws -> Bool {
    let data = try WorkspaceSnapshotCodec.encodeValue(value)
    if fm.fileExists(atPath: url.path),
       let existing = try? Data(contentsOf: url),
       existing == data
    {
      return false
    }
    try data.write(to: url, options: .atomic)
    return true
  }

  private static func readJSON<T: Decodable>(from url: URL) throws -> T {
    let data = try Data(contentsOf: url)
    return try WorkspaceSnapshotCodec.decodeValue(T.self, from: data)
  }

  private static func hashEncoded<T: Encodable>(_ value: T) throws -> String {
    let data = try WorkspaceSnapshotCodec.encodeValue(value)
    return WorkspaceContentFingerprint.sha256Hex(data)
  }

  private static func diskMatchesPlan(_ plan: RepositorySnapshotPlan, repoRoot: URL) -> Bool {
    guard usesSplitLayout(at: repoRoot) else { return false }
    guard let onDiskManifest = loadManifest(fromRepositoryRoot: repoRoot),
          onDiskManifest.contentHash == plan.contentHash
    else {
      return false
    }
    let mimikRoot = mimikDirectory(at: repoRoot)
    for (relativePath, expectedHash) in plan.fileHashes {
      let url = mimikRoot.appendingPathComponent(relativePath)
      guard let data = try? Data(contentsOf: url) else { return false }
      if WorkspaceContentFingerprint.sha256Hex(data) != expectedHash {
        return false
      }
    }
    return true
  }

  private static func writeEntityFiles<T: Encodable>(
    _ entities: [T],
    directory: URL,
    id: KeyPath<T, UUID>
  ) throws -> Bool {
    try fm.createDirectory(at: directory, withIntermediateDirectories: true)
    var changed = false
    var keepNames = Set<String>()
    for entity in entities {
      let name = "\(entity[keyPath: id].uuidString).json"
      keepNames.insert(name)
      changed = try writeJSON(entity, to: directory.appendingPathComponent(name)) || changed
    }
    changed = try deleteOrphanJSONFiles(in: directory, keeping: keepNames) || changed
    return changed
  }

  private static func writeEntityFiles(
    _ entities: [WorkspaceTranslationGroupExportRecord],
    directory: URL
  ) throws -> Bool {
    try writeEntityFiles(entities, directory: directory, id: \.id)
  }

  private static func writeEntityFiles(
    _ entities: [WorkspaceTranslationKeyExportRecord],
    directory: URL
  ) throws -> Bool {
    try writeEntityFiles(entities, directory: directory, id: \.id)
  }

  private static func writeValueFiles(
    _ values: [WorkspaceTranslationValueExportRecord],
    directory: URL
  ) throws -> Bool {
    try fm.createDirectory(at: directory, withIntermediateDirectories: true)
    var changed = false
    var keepNames = Set<String>()
    let valuesByKey = Dictionary(grouping: values, by: \.keyId)
    for (keyId, keyValues) in valuesByKey {
      let name = "\(keyId.uuidString).json"
      keepNames.insert(name)
      let envelope = ValuesEnvelope(values: keyValues)
      changed = try writeJSON(envelope, to: directory.appendingPathComponent(name)) || changed
    }
    changed = try deleteOrphanJSONFiles(in: directory, keeping: keepNames) || changed
    return changed
  }

  private static func readEntityDirectory<T: Decodable>(_ directory: URL) throws -> [T] {
    guard fm.fileExists(atPath: directory.path) else { return [] }
    let urls =
      try fm
      .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "json" }
    return try urls.map { try readJSON(from: $0) as T }
  }

  private static func readValuesDirectory(_ directory: URL) throws -> [WorkspaceTranslationValueExportRecord] {
    guard fm.fileExists(atPath: directory.path) else { return [] }
    let urls =
      try fm
      .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "json" }
    return try urls.flatMap { url -> [WorkspaceTranslationValueExportRecord] in
      let envelope: ValuesEnvelope = try readJSON(from: url)
      return envelope.values
    }
  }

  @discardableResult
  private static func deleteOrphanJSONFiles(in directory: URL, keeping names: Set<String>) throws -> Bool {
    guard fm.fileExists(atPath: directory.path) else { return false }
    var changed = false
    let urls =
      try fm
      .contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "json" }
    for url in urls where !names.contains(url.lastPathComponent) {
      try fm.removeItem(at: url)
      changed = true
    }
    return changed
  }

}