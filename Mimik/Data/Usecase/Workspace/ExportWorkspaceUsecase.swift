//
//  ExportWorkspaceUsecase.swift
//  Mimik
//

import Foundation

final class ExportWorkspaceUsecase {
  private let workspaceRepository: WorkspaceRepository
  private let appsRepository: WSAppsRepo
  private let languagesRepository: WSLanguagesRepo
  private let translationRepository: WSTranslationRepo

  init(
    workspaceRepository: WorkspaceRepository,
    appsRepository: WSAppsRepo,
    languagesRepository: WSLanguagesRepo,
    translationRepository: WSTranslationRepo
  ) {
    self.workspaceRepository = workspaceRepository
    self.appsRepository = appsRepository
    self.languagesRepository = languagesRepository
    self.translationRepository = translationRepository
  }

  func export(workspaceId: UUID) async throws -> WorkspaceSnapshotFile {
    guard let workspaceEntity = try await workspaceRepository.getById(id: workspaceId) else {
      throw WorkspaceSnapshotError.importFailed("Workspace not found.")
    }
    let workspace = workspaceEntity.toDTO()

    let langEntities = try await languagesRepository.getByWorkspaceId(workspaceId: workspaceId)
    let languages = langEntities.map { entity in
      WorkspaceLanguageExportRecord(
        id: entity.id!,
        code: entity.code!,
        active: entity.active,
        author: entity.author ?? "",
        createdAt: entity.createdAt ?? Date(),
        updatedAt: entity.updatedAt ?? Date()
      )
    }

    let apps = try await appsRepository.getByWorkspaceId(workspaceId: workspaceId).map {
      WorkspaceAppExportRecord(
        id: $0.id,
        name: $0.name,
        description: $0.desc,
        platformId: $0.appPlatformId,
        createdAt: $0.createdAt,
        updatedAt: $0.updatedAt,
        lastAccessed: $0.lastAccessed
      )
    }

    let groups = try await translationRepository.fetchAllGroups(workspaceId: workspaceId).map {
      WorkspaceTranslationGroupExportRecord(
        id: $0.id,
        key: $0.key,
        parentGroupId: $0.parentGroupId,
        createdAt: $0.createdAt,
        updatedAt: $0.updatedAt
      )
    }

    let keys = try await translationRepository.fetchKeysByWorkspaceId(workspaceId: workspaceId)
    let keyRecords = keys.map {
      WorkspaceTranslationKeyExportRecord(
        id: $0.id,
        key: $0.key,
        author: $0.author,
        groupId: $0.groupId,
        excludedAppIds: $0.excludedApps,
        createdAt: $0.createdAt,
        updatedAt: $0.updatedAt
      )
    }

    let keyIds = keys.map(\.id)
    let values = try await translationRepository.fetchValues(forKeyIds: keyIds).map {
      WorkspaceTranslationValueExportRecord(
        id: $0.id,
        keyId: $0.keyId,
        languageCode: $0.lang,
        value: $0.value,
        approved: $0.approved,
        approvedBy: $0.approvedBy,
        translatedBy: $0.translatedBy,
        appId: $0.appId,
        createdAt: $0.createdAt,
        updatedAt: $0.updatedAt
      )
    }

    return WorkspaceSnapshotFile(
      schemaVersion: MimikWorkspaceExportSchema.currentVersion,
      format: MimikWorkspaceExportSchema.formatIdentifier,
      exportedAt: Date(),
      workspace: WorkspaceExportRecord(
        id: workspace.id,
        name: workspace.name,
        description: workspace.desc,
        defaultLanguageCode: workspace.defLang,
        createdAt: workspace.createdAt,
        updatedAt: workspace.updatedAt,
        lastAccessed: workspace.lastAccessed
      ),
      languages: languages,
      apps: apps,
      translationGroups: groups,
      translationKeys: keyRecords,
      translationValues: values
    )
  }

  func exportJSON(workspaceId: UUID) async throws -> String {
    let snapshot = try await export(workspaceId: workspaceId)
    return try WorkspaceSnapshotCodec.encodeToString(snapshot)
  }

  /// Repository export: stable `exportedAt` so Git only tracks real content changes.
  func exportForRepository(workspaceId: UUID) async throws -> WorkspaceSnapshotFile {
    let snapshot = try await export(workspaceId: workspaceId)
    return WorkspaceSnapshotFile(
      schemaVersion: snapshot.schemaVersion,
      format: snapshot.format,
      exportedAt: Date(timeIntervalSince1970: 0),
      workspace: snapshot.workspace,
      languages: snapshot.languages,
      apps: snapshot.apps,
      translationGroups: snapshot.translationGroups,
      translationKeys: snapshot.translationKeys,
      translationValues: snapshot.translationValues
    )
  }

  func suggestedFilename(for workspaceName: String) -> String {
    let sanitized =
      workspaceName
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: "/", with: "-")
      .replacingOccurrences(of: ":", with: "-")
    let base = sanitized.isEmpty ? "workspace" : sanitized
    return "\(base).\(MimikWorkspaceExportSchema.preferredFilenameExtension)"
  }
}