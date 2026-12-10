//
//  TranslationProvenance.swift
//  Mimik
//

import Foundation

struct TranslationProvenance: Codable, Sendable {
  let provider: String
  let model: String
  let name: String

  static func ollama(model: String) -> TranslationProvenance {
    TranslationProvenance(provider: "ollama", model: model, name: "Ollama")
  }

  func jsonString() -> String {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    guard let data = try? encoder.encode(self),
          let string = String(data: data, encoding: .utf8)
    else { return "{\"name\":\"Ollama\"}" }
    return string
  }
}