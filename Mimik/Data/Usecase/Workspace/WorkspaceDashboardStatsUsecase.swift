//
//  WorkspaceDashboardStatsUsecase.swift
//  Mimik
//

import Foundation

final class WorkspaceDashboardStatsUsecase {
  private let translationRepo: WSTranslationRepo
  private let listAppsUsecase: ListWorkspaceAppsUsecase
  private let langUsecase: AddLanguageUsecase
  private let getWorkspaceUsecase: GetWorkspaceUsecase

  init(
    translationRepo: WSTranslationRepo,
    listAppsUsecase: ListWorkspaceAppsUsecase,
    langUsecase: AddLanguageUsecase,
    getWorkspaceUsecase: GetWorkspaceUsecase
  ) {
    self.translationRepo = translationRepo
    self.listAppsUsecase = listAppsUsecase
    self.langUsecase = langUsecase
    self.getWorkspaceUsecase = getWorkspaceUsecase
  }

  func load(workspaceId: UUID) async throws -> WorkspaceDashboardStats {
    async let workspaceTask = getWorkspaceUsecase.get(id: workspaceId)
    async let appsTask = listAppsUsecase.list(workspaceId: workspaceId)
    async let langsTask = langUsecase.getAddedLanguages(workspaceId: workspaceId)
    async let groupsTask = translationRepo.fetchAllGroups(workspaceId: workspaceId)
    async let keysTask = translationRepo.fetchKeysByWorkspaceId(workspaceId: workspaceId)

    let (workspace, apps, addedLangs, groups, keys) = try await (
      workspaceTask, appsTask, langsTask, groupsTask, keysTask
    )

    let activeLangCodes = addedLangs.values
      .filter { $0.active }
      .map(\.code)

    let keyIds = keys.map(\.id)
    let values = keyIds.isEmpty
      ? []
      : try await translationRepo.fetchValues(forKeyIds: keyIds)

    let valuesByKey = Dictionary(grouping: values, by: \.keyId)
    var filledSlots = 0
    var fullyTranslatedKeys = 0
    var missingDefaultKeys = 0

    for key in keys {
      let keyValues = (valuesByKey[key.id] ?? []).filter { $0.appId == nil }
      let byLang = Dictionary(
        keyValues.map { ($0.lang, $0.value) },
        uniquingKeysWith: { _, latest in latest }
      )
      let defaultText = byLang[workspace.defLang] ?? ""
      if defaultText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        missingDefaultKeys += 1
      }
      var translatedForKey = 0
      for code in activeLangCodes {
        let text = byLang[code] ?? ""
        if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          filledSlots += 1
          translatedForKey += 1
        }
      }
      if !activeLangCodes.isEmpty, translatedForKey == activeLangCodes.count {
        fullyTranslatedKeys += 1
      }
    }

    let userGroups = groups.filter { $0.key != DEFAULT_KEY_ROOT_TRANSLATION_GROUP }
    let totalSlots = keys.count * activeLangCodes.count

    let gitPath = workspace.vcsRootPath?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

    return WorkspaceDashboardStats(
      appCount: apps.count,
      activeLanguageCount: activeLangCodes.count,
      defaultLanguageCode: workspace.defLang,
      groupCount: userGroups.count,
      keyCount: keys.count,
      filledTranslationSlots: filledSlots,
      totalTranslationSlots: totalSlots,
      fullyTranslatedKeyCount: fullyTranslatedKeys,
      keysMissingDefaultCount: missingDefaultKeys,
      hasGitRepository: !gitPath.isEmpty,
      aiTranslateConfigured: MimikTranslationAIPreferences.isConfigured
    )
  }
}