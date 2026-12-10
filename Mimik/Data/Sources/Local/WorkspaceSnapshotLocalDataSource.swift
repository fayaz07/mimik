//
//  WorkspaceSnapshotLocalDataSource.swift
//  Mimik
//

@preconcurrency import CoreData

final class WorkspaceSnapshotLocalDataSource {
  private let context: NSManagedObjectContext

  init(context: NSManagedObjectContext) {
    self.context = context
  }

  func importSnapshot(
    _ snapshot: WorkspaceSnapshotFile,
    resolvedName: String
  ) async throws -> WorkspaceDTO {
    var dto: WorkspaceDTO?

    try await context.perform { [weak self] in
      guard let context = self?.context else { return }

      let newWorkspaceId = UUID()

      var appIdMap: [UUID: UUID] = [:]
      for app in snapshot.apps {
        appIdMap[app.id] = UUID()
      }

      var groupIdMap: [UUID: UUID] = [:]
      for group in snapshot.translationGroups {
        groupIdMap[group.id] = UUID()
      }

      var keyIdMap: [UUID: UUID] = [:]
      for key in snapshot.translationKeys {
        keyIdMap[key.id] = UUID()
      }

      let workspace = WorkspaceEntity(context: context)
      workspace.id = newWorkspaceId
      workspace.name = resolvedName
      workspace.desc = snapshot.workspace.description
      workspace.defLang = snapshot.workspace.defaultLanguageCode
      workspace.createdAt = snapshot.workspace.createdAt
      workspace.updatedAt = snapshot.workspace.updatedAt
      workspace.lastAccessed = Date()

      for lang in snapshot.languages {
        let entity = WorkspaceLangEntity(context: context)
        entity.id = UUID()
        entity.workspaceId = newWorkspaceId
        entity.code = lang.code
        entity.active = lang.active
        entity.author = lang.author
        entity.createdAt = lang.createdAt
        entity.updatedAt = lang.updatedAt
      }

      for app in snapshot.apps {
        guard let mappedId = appIdMap[app.id] else { continue }
        let entity = AppEntity(context: context)
        entity.id = mappedId
        entity.workspaceId = newWorkspaceId
        entity.name = app.name
        entity.desc = app.description
        entity.appPlatformId = app.platformId
        entity.createdAt = app.createdAt
        entity.updatedAt = app.updatedAt
        entity.lastAccessed = app.lastAccessed
      }

      let sortedGroups = Self.sortGroupsForInsert(snapshot.translationGroups)
      for group in sortedGroups {
        guard let mappedId = groupIdMap[group.id] else { continue }
        let entity = TranslationGroupEntity(context: context)
        entity.id = mappedId
        entity.workspaceId = newWorkspaceId
        entity.key = group.key
        entity.parentGroupId = group.parentGroupId.flatMap { groupIdMap[$0] }
        entity.createdAt = group.createdAt
        entity.updatedAt = group.updatedAt
      }

      for key in snapshot.translationKeys {
        guard let mappedId = keyIdMap[key.id] else { continue }
        let entity = TranslationKeyEntity(context: context)
        entity.id = mappedId
        entity.workspaceId = newWorkspaceId
        entity.key = key.key
        entity.author = key.author
        entity.groupId = key.groupId.flatMap { groupIdMap[$0] }
        entity.createdAt = key.createdAt
        entity.updatedAt = key.updatedAt
        entity.excludedAppsArray = key.excludedAppIds.compactMap { appIdMap[$0] }
      }

      for value in snapshot.translationValues {
        guard let mappedKeyId = keyIdMap[value.keyId] else { continue }
        let entity = TranslationValueEntity(context: context)
        entity.id = UUID()
        entity.keyId = mappedKeyId
        entity.lang = value.languageCode
        entity.value = value.value
        entity.approved = value.approved
        entity.approvedBy = value.approvedBy
        entity.translatedBy = value.translatedBy
        entity.appId = value.appId.flatMap { appIdMap[$0] }
        entity.createdAt = value.createdAt
        entity.updatedAt = value.updatedAt
      }

      try context.save()
      dto = workspace.toDTO()
    }

    guard let dto else {
      throw WorkspaceSnapshotError.importFailed("Couldn't finish importing the workspace.")
    }
    return dto
  }

  /// Replaces translation content in an existing workspace from a repo snapshot (same IDs as the JSON).
  func replaceWorkspaceFromSnapshot(
    workspaceId: UUID,
    _ snapshot: WorkspaceSnapshotFile
  ) async throws -> WorkspaceDTO {
    guard snapshot.workspace.id == workspaceId else {
      throw WorkspaceSnapshotError.importFailed(
        "The repository backup belongs to a different workspace."
      )
    }
    try snapshot.validateForImport()

    var dto: WorkspaceDTO?

    try await context.perform { [weak self] in
      guard let context = self?.context else { return }

      let workspaceRequest = NSFetchRequest<WorkspaceEntity>(entityName: "WorkspaceEntity")
      workspaceRequest.predicate = NSPredicate(format: "id == %@", workspaceId as CVarArg)
      guard let workspace = try context.fetch(workspaceRequest).first else {
        throw WorkspaceSnapshotError.importFailed("Workspace not found.")
      }

      try Self.deleteWorkspaceContent(workspaceId: workspaceId, in: context)

      workspace.name = snapshot.workspace.name
      workspace.desc = snapshot.workspace.description
      workspace.defLang = snapshot.workspace.defaultLanguageCode
      workspace.updatedAt = snapshot.workspace.updatedAt
      workspace.lastAccessed = Date()

      for lang in snapshot.languages {
        let entity = WorkspaceLangEntity(context: context)
        entity.id = lang.id
        entity.workspaceId = workspaceId
        entity.code = lang.code
        entity.active = lang.active
        entity.author = lang.author
        entity.createdAt = lang.createdAt
        entity.updatedAt = lang.updatedAt
      }

      for app in snapshot.apps {
        let entity = AppEntity(context: context)
        entity.id = app.id
        entity.workspaceId = workspaceId
        entity.name = app.name
        entity.desc = app.description
        entity.appPlatformId = app.platformId
        entity.createdAt = app.createdAt
        entity.updatedAt = app.updatedAt
        entity.lastAccessed = app.lastAccessed
      }

      for group in Self.sortGroupsForInsert(snapshot.translationGroups) {
        let entity = TranslationGroupEntity(context: context)
        entity.id = group.id
        entity.workspaceId = workspaceId
        entity.key = group.key
        entity.parentGroupId = group.parentGroupId
        entity.createdAt = group.createdAt
        entity.updatedAt = group.updatedAt
      }

      for key in snapshot.translationKeys {
        let entity = TranslationKeyEntity(context: context)
        entity.id = key.id
        entity.workspaceId = workspaceId
        entity.key = key.key
        entity.author = key.author
        entity.groupId = key.groupId
        entity.createdAt = key.createdAt
        entity.updatedAt = key.updatedAt
        entity.excludedAppsArray = key.excludedAppIds
      }

      for value in snapshot.translationValues {
        let entity = TranslationValueEntity(context: context)
        entity.id = value.id
        entity.keyId = value.keyId
        entity.lang = value.languageCode
        entity.value = value.value
        entity.approved = value.approved
        entity.approvedBy = value.approvedBy
        entity.translatedBy = value.translatedBy
        entity.appId = value.appId
        entity.createdAt = value.createdAt
        entity.updatedAt = value.updatedAt
      }

      try context.save()
      dto = workspace.toDTO()
    }

    guard let dto else {
      throw WorkspaceSnapshotError.importFailed("Couldn't apply the repository backup to this workspace.")
    }
    return dto
  }

  private static func deleteWorkspaceContent(
    workspaceId: UUID,
    in context: NSManagedObjectContext
  ) throws {
    let keysRequest = NSFetchRequest<TranslationKeyEntity>(entityName: "TranslationKeyEntity")
    keysRequest.predicate = NSPredicate(format: "workspaceId == %@", workspaceId as CVarArg)
    let keys = try context.fetch(keysRequest)
    let keyIds = keys.compactMap(\.id)

    if !keyIds.isEmpty {
      let valuesRequest = NSFetchRequest<TranslationValueEntity>(entityName: "TranslationValueEntity")
      valuesRequest.predicate = NSPredicate(format: "keyId IN %@", keyIds)
      try context.fetch(valuesRequest).forEach { context.delete($0) }
    }

    keys.forEach { context.delete($0) }

    let groupsRequest = NSFetchRequest<TranslationGroupEntity>(entityName: "TranslationGroupEntity")
    groupsRequest.predicate = NSPredicate(format: "workspaceId == %@", workspaceId as CVarArg)
    try context.fetch(groupsRequest).forEach { context.delete($0) }

    let appsRequest = NSFetchRequest<AppEntity>(entityName: "AppEntity")
    appsRequest.predicate = NSPredicate(format: "workspaceId == %@", workspaceId as CVarArg)
    try context.fetch(appsRequest).forEach { context.delete($0) }

    let langsRequest = NSFetchRequest<WorkspaceLangEntity>(entityName: "WorkspaceLangEntity")
    langsRequest.predicate = NSPredicate(format: "workspaceId == %@", workspaceId as CVarArg)
    try context.fetch(langsRequest).forEach { context.delete($0) }
  }

  private static func sortGroupsForInsert(
    _ groups: [WorkspaceTranslationGroupExportRecord]
  ) -> [WorkspaceTranslationGroupExportRecord] {
    let byId = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0) })
    var depthCache: [UUID: Int] = [:]

    func depth(for id: UUID) -> Int {
      if let cached = depthCache[id] { return cached }
      guard let group = byId[id] else { return 0 }
      if let parentId = group.parentGroupId, byId[parentId] != nil {
        let value = depth(for: parentId) + 1
        depthCache[id] = value
        return value
      }
      depthCache[id] = 0
      return 0
    }

    return groups.sorted { depth(for: $0.id) < depth(for: $1.id) }
  }
}