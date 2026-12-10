//
//  MimikTranslationAIPreferences.swift
//  Mimik
//

import Foundation

/// App-wide translation AI settings (not per workspace).
enum MimikTranslationAIPreferences {
  static let defaultOllamaBaseURL = "http://127.0.0.1:11434"
  static let translationTemperature: Double = 0

  private static let enabledKey = "mimik.translationAI.enabled"
  private static let providerKey = "mimik.translationAI.provider"
  private static let ollamaBaseURLKey = "mimik.translationAI.ollama.baseURL"
  private static let ollamaModelKey = "mimik.translationAI.ollama.model"

  enum Provider: String, CaseIterable, Identifiable {
    case ollama

    var id: String { rawValue }

    var displayName: String {
      switch self {
        case .ollama:
          return "Ollama (local)"
      }
    }
  }

  static var isEnabled: Bool {
    get { UserDefaults.standard.bool(forKey: enabledKey) }
    set { UserDefaults.standard.set(newValue, forKey: enabledKey) }
  }

  static var provider: Provider {
    get {
      guard let raw = UserDefaults.standard.string(forKey: providerKey),
            let value = Provider(rawValue: raw)
      else { return .ollama }
      return value
    }
    set { UserDefaults.standard.set(newValue.rawValue, forKey: providerKey) }
  }

  static var ollamaBaseURL: String {
    get {
      let stored = UserDefaults.standard.string(forKey: ollamaBaseURLKey) ?? ""
      let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
      return trimmed.isEmpty ? defaultOllamaBaseURL : trimmed
    }
    set { UserDefaults.standard.set(newValue, forKey: ollamaBaseURLKey) }
  }

  static var ollamaModel: String {
    get { UserDefaults.standard.string(forKey: ollamaModelKey) ?? "" }
    set { UserDefaults.standard.set(newValue, forKey: ollamaModelKey) }
  }

  static var isConfigured: Bool {
    guard isEnabled else { return false }
    switch provider {
      case .ollama:
        return !ollamaModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
  }

  static func normalizedOllamaBaseURL() -> URL? {
    let trimmed = ollamaBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    var withScheme = trimmed
    if !withScheme.contains("://") {
      withScheme = "http://\(withScheme)"
    }
    guard var components = URLComponents(string: withScheme) else { return nil }
    if components.host == nil { return nil }
    components.path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    return components.url
  }
}