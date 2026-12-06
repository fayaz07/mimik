//
//  WorkspaceSnapshotValidation.swift
//  Mimik
//

import Foundation

extension WorkspaceSnapshotFile {
  func validateForImport() throws {
    guard schemaVersion >= MimikWorkspaceExportSchema.minimumImportableVersion,
          schemaVersion <= MimikWorkspaceExportSchema.currentVersion
    else {
      throw WorkspaceSnapshotError.unsupportedSchema(version: schemaVersion)
    }

    guard format == MimikWorkspaceExportSchema.formatIdentifier else {
      throw WorkspaceSnapshotError.unknownFormat(format)
    }

    let languageCodes = languages.map(\.code)
    let uniqueLangCodes = Set(languageCodes)
    guard uniqueLangCodes.count == languageCodes.count else {
      throw WorkspaceSnapshotError.duplicateLanguageCodes
    }

    if !workspace.defaultLanguageCode.isEmpty,
       !uniqueLangCodes.contains(workspace.defaultLanguageCode)
    {
      throw WorkspaceSnapshotError.invalidDefaultLanguage
    }

    let groupIds = Set(translationGroups.map(\.id))
    for group in translationGroups {
      if let parentId = group.parentGroupId, !groupIds.contains(parentId) {
        throw WorkspaceSnapshotError.brokenGroupParentReference(parentId)
      }
    }

    let appIds = Set(apps.map(\.id))
    for key in translationKeys {
      if let groupId = key.groupId, !groupIds.contains(groupId) {
        throw WorkspaceSnapshotError.brokenKeyGroupReference(groupId)
      }
      for appId in key.excludedAppIds where !appIds.contains(appId) {
        throw WorkspaceSnapshotError.brokenKeyExcludedAppReference(appId)
      }
    }

    let keyIds = Set(translationKeys.map(\.id))
    for value in translationValues {
      if !keyIds.contains(value.keyId) {
        throw WorkspaceSnapshotError.brokenValueKeyReference(value.keyId)
      }
      if let appId = value.appId, !appIds.contains(appId) {
        throw WorkspaceSnapshotError.brokenValueAppReference(appId)
      }
    }
  }
}