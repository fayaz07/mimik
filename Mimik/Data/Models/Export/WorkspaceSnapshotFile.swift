//
//  WorkspaceSnapshotFile.swift
//  Mimik
//

import Foundation

struct WorkspaceSnapshotFile: Codable, Sendable, Equatable {
  let schemaVersion: Int
  let format: String
  let exportedAt: Date
  let workspace: WorkspaceExportRecord
  let languages: [WorkspaceLanguageExportRecord]
  let apps: [WorkspaceAppExportRecord]
  let translationGroups: [WorkspaceTranslationGroupExportRecord]
  let translationKeys: [WorkspaceTranslationKeyExportRecord]
  let translationValues: [WorkspaceTranslationValueExportRecord]
}

extension WorkspaceSnapshotFile {
  /// Same workspace payload; ignores export timestamp noise in Git commits.
  func equalsIgnoringExportTimestamp(_ other: WorkspaceSnapshotFile) -> Bool {
    workspace == other.workspace
      && languages == other.languages
      && apps == other.apps
      && translationGroups == other.translationGroups
      && translationKeys == other.translationKeys
      && translationValues == other.translationValues
  }
}

struct WorkspaceExportRecord: Codable, Sendable, Equatable {
  let id: UUID
  let name: String
  let description: String
  let defaultLanguageCode: String
  let createdAt: Date
  let updatedAt: Date
  let lastAccessed: Date
}

struct WorkspaceLanguageExportRecord: Codable, Sendable, Equatable {
  let id: UUID
  let code: String
  let active: Bool
  let author: String
  let createdAt: Date
  let updatedAt: Date
}

struct WorkspaceAppExportRecord: Codable, Sendable, Equatable {
  let id: UUID
  let name: String
  let description: String
  let platformId: String
  let createdAt: Date
  let updatedAt: Date
  let lastAccessed: Date
}

struct WorkspaceTranslationGroupExportRecord: Codable, Sendable, Equatable {
  let id: UUID
  let key: String
  let parentGroupId: UUID?
  let createdAt: Date
  let updatedAt: Date
}

struct WorkspaceTranslationKeyExportRecord: Codable, Sendable, Equatable {
  let id: UUID
  let key: String
  let author: String
  let groupId: UUID?
  let excludedAppIds: [UUID]
  let createdAt: Date
  let updatedAt: Date
}

struct WorkspaceTranslationValueExportRecord: Codable, Sendable, Equatable {
  let id: UUID
  let keyId: UUID
  let languageCode: String
  let value: String
  let approved: Bool
  let approvedBy: String
  let translatedBy: String
  let appId: UUID?
  let createdAt: Date
  let updatedAt: Date
}

enum WorkspaceSnapshotCodec {
  private static let encoder: JSONEncoder = {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    return encoder
  }()

  private static let decoder: JSONDecoder = {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    return decoder
  }()

  static func encode(_ snapshot: WorkspaceSnapshotFile) throws -> Data {
    try encoder.encode(snapshot)
  }

  static func decode(data: Data) throws -> WorkspaceSnapshotFile {
    try decoder.decode(WorkspaceSnapshotFile.self, from: data)
  }

  static func encodeToString(_ snapshot: WorkspaceSnapshotFile) throws -> String {
    let data = try encode(snapshot)
    guard let text = String(data: data, encoding: .utf8) else {
      throw WorkspaceSnapshotError.invalidUTF8
    }
    return text
  }

  static func encodeValue<T: Encodable>(_ value: T) throws -> Data {
    try encoder.encode(value)
  }

  static func decodeValue<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
    try decoder.decode(type, from: data)
  }
}

enum WorkspaceSnapshotError: LocalizedError {
  case invalidUTF8
  case unsupportedSchema(version: Int)
  case unknownFormat(String)
  case missingWorkspace
  case duplicateLanguageCodes
  case invalidDefaultLanguage
  case brokenGroupParentReference(UUID)
  case brokenKeyGroupReference(UUID)
  case brokenKeyExcludedAppReference(UUID)
  case brokenValueKeyReference(UUID)
  case brokenValueAppReference(UUID)
  case importFailed(String)

  var errorDescription: String? {
    switch self {
    case .invalidUTF8:
      return "The file isn't valid UTF-8 text."
    case .unsupportedSchema(let version):
      return "This backup uses schema version \(version), which this app can't import. Try updating Mimik."
    case .unknownFormat(let format):
      return "Unrecognized backup format \"\(format)\"."
    case .missingWorkspace:
      return "The backup doesn't contain workspace data."
    case .duplicateLanguageCodes:
      return "The backup lists the same language code more than once."
    case .invalidDefaultLanguage:
      return "The workspace default language isn't included in the backup's languages."
    case .brokenGroupParentReference:
      return "The backup has a translation group pointing to a missing parent."
    case .brokenKeyGroupReference:
      return "The backup has a translation key pointing to a missing group."
    case .brokenKeyExcludedAppReference:
      return "The backup has a key exclusion pointing to a missing app."
    case .brokenValueKeyReference:
      return "The backup has a translation value pointing to a missing key."
    case .brokenValueAppReference:
      return "The backup has a per-app override pointing to a missing app."
    case .importFailed(let message):
      return message
    }
  }
}