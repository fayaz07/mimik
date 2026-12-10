//
//  AITranslationUsecase.swift
//  Mimik
//

import Foundation

enum AITranslationFillMode: Sendable {
  /// Skip langs that already have non-empty shared default text.
  case missingOnly
  /// Re-translate every active non-default language.
  case allTargets
}

struct AITranslationBatchResult: Sendable {
  let translatedCount: Int
  let skippedCount: Int
}

final class AITranslationUsecase {
  private let client: TranslationAIClient
  private let repo: WSTranslationRepo
  private let getWorkspaceUsecase: GetWorkspaceUsecase
  private let langUsecase: AddLanguageUsecase
  private let valueUsecase: TranslationValueUsecase

  init(
    client: TranslationAIClient,
    repo: WSTranslationRepo,
    getWorkspaceUsecase: GetWorkspaceUsecase,
    langUsecase: AddLanguageUsecase,
    valueUsecase: TranslationValueUsecase
  ) {
    self.client = client
    self.repo = repo
    self.getWorkspaceUsecase = getWorkspaceUsecase
    self.langUsecase = langUsecase
    self.valueUsecase = valueUsecase
  }

  func listAvailableModels() async throws -> [String] {
    guard MimikTranslationAIPreferences.isEnabled else {
      throw TranslationAIError.notConfigured
    }
    guard MimikTranslationAIPreferences.normalizedOllamaBaseURL() != nil else {
      throw TranslationAIError.invalidBaseURL
    }
    return try await client.listModels()
  }

  /// Fills in-memory strings for one key; does not persist.
  func proposeForKey(
    workspaceId: UUID,
    keyName: String,
    defaultLangCode: String,
    sourceText: String,
    existingValuesByLang: [String: String],
    mode: AITranslationFillMode
  ) async throws -> [String: String] {
    try ensureConfigured()
    let context = try await workspaceLanguageContext(workspaceId: workspaceId)
    guard defaultLangCode == context.defaultLangCode else { return [:] }

    let sourceName = context.name(for: defaultLangCode)
    var result: [String: String] = [:]

    for lang in context.activeLangs where lang.code != context.defaultLangCode {
      let existing = existingValuesByLang[lang.code] ?? ""
      if mode == .missingOnly, !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        continue
      }
      let translated = try await client.translate(
        TranslationAIRequest(
          sourceText: sourceText,
          sourceLanguageName: sourceName,
          sourceLanguageCode: defaultLangCode,
          targetLanguageName: lang.name,
          targetLanguageCode: lang.code,
          keyName: keyName
        )
      )
      result[lang.code] = translated
    }
    return result
  }

  /// Persists shared default translations (not per-app overrides) for one key.
  func translateAndSaveKey(
    workspaceId: UUID,
    key: TranslationKeyDTO,
    mode: AITranslationFillMode
  ) async throws -> AITranslationBatchResult {
    try ensureConfigured()
    let context = try await workspaceLanguageContext(workspaceId: workspaceId)
    let values = try await valueUsecase.getValues(forKeyId: key.id)
    let shared = Dictionary(
      values.filter { $0.appId == nil }.map { ($0.lang, $0.value) },
      uniquingKeysWith: { _, latest in latest }
    )
    guard let source = shared[context.defaultLangCode]?
      .trimmingCharacters(in: .whitespacesAndNewlines),
      !source.isEmpty
    else { throw TranslationAIError.emptySourceText }

    let provenance = currentProvenanceJSON()
    var translated = 0
    var skipped = 0

    for lang in context.activeLangs where lang.code != context.defaultLangCode {
      let existing = shared[lang.code] ?? ""
      if mode == .missingOnly, !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        skipped += 1
        continue
      }
      let text = try await client.translate(
        TranslationAIRequest(
          sourceText: source,
          sourceLanguageName: context.name(for: context.defaultLangCode),
          sourceLanguageCode: context.defaultLangCode,
          targetLanguageName: lang.name,
          targetLanguageCode: lang.code,
          keyName: key.key
        )
      )
      _ = try await valueUsecase.save(
        keyId: key.id,
        lang: lang.code,
        value: text,
        translatedBy: provenance
      )
      translated += 1
    }
    return AITranslationBatchResult(translatedCount: translated, skippedCount: skipped)
  }

  /// All keys in `groupId` and nested subgroups.
  func translateAndSaveGroup(
    workspaceId: UUID,
    groupId: UUID,
    mode: AITranslationFillMode
  ) async throws -> AITranslationBatchResult {
    try ensureConfigured()
    let keys = try await keysInGroupSubtree(workspaceId: workspaceId, groupId: groupId)
    var translated = 0
    var skipped = 0
    for key in keys {
      let result = try await translateAndSaveKey(workspaceId: workspaceId, key: key, mode: mode)
      translated += result.translatedCount
      skipped += result.skippedCount
    }
    return AITranslationBatchResult(translatedCount: translated, skippedCount: skipped)
  }

  // MARK: - Internals

  private struct WorkspaceLanguageContext {
    let defaultLangCode: String
    let activeLangs: [WSLangDTO]

    func name(for code: String) -> String {
      activeLangs.first(where: { $0.code == code })?.name ?? code
    }
  }

  private func ensureConfigured() throws {
    guard MimikTranslationAIPreferences.isConfigured else {
      throw TranslationAIError.notConfigured
    }
  }

  private func currentProvenanceJSON() -> String {
    switch MimikTranslationAIPreferences.provider {
      case .ollama:
        return TranslationProvenance.ollama(
          model: MimikTranslationAIPreferences.ollamaModel
        ).jsonString()
    }
  }

  private func workspaceLanguageContext(workspaceId: UUID) async throws -> WorkspaceLanguageContext {
    async let workspaceTask = getWorkspaceUsecase.get(id: workspaceId)
    async let langsTask = langUsecase.getAddedLanguages(workspaceId: workspaceId)
    let (workspace, added) = try await (workspaceTask, langsTask)
    let active = added.values
      .filter { $0.active }
      .sorted { $0.name < $1.name }
    return WorkspaceLanguageContext(defaultLangCode: workspace.defLang, activeLangs: active)
  }

  private func keysInGroupSubtree(workspaceId: UUID, groupId: UUID) async throws -> [TranslationKeyDTO] {
    let groups = try await repo.fetchAllGroups(workspaceId: workspaceId)
    let subtreeGroupIds = descendantGroupIds(rootId: groupId, groups: groups)
    let allKeys = try await repo.fetchKeysByWorkspaceId(workspaceId: workspaceId)
    return allKeys.filter { key in
      guard let groupId = key.groupId else { return false }
      return subtreeGroupIds.contains(groupId)
    }
  }

  private func descendantGroupIds(rootId: UUID, groups: [TranslationGroupDTO]) -> Set<UUID> {
    var ids: Set<UUID> = [rootId]
    var frontier = [rootId]
    while let parentId = frontier.popLast() {
      let children = groups.filter { $0.parentGroupId == parentId }
      for child in children where !ids.contains(child.id) {
        ids.insert(child.id)
        frontier.append(child.id)
      }
    }
    return ids
  }
}