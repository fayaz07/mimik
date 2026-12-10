//
//  TranslationAIProvider.swift
//  Mimik
//

import Foundation

struct TranslationAIRequest: Sendable {
  let sourceText: String
  let sourceLanguageName: String
  let sourceLanguageCode: String
  let targetLanguageName: String
  let targetLanguageCode: String
  let keyName: String?
}

protocol TranslationAIClient: Sendable {
  func listModels() async throws -> [String]
  func translate(_ request: TranslationAIRequest) async throws -> String
}