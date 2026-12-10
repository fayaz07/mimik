//
//  TranslationAIError.swift
//  Mimik
//

import Foundation

enum TranslationAIError: LocalizedError {
  case notConfigured
  case emptySourceText
  case emptyModelResponse
  case invalidBaseURL
  case httpStatus(Int, body: String)
  case transport(Error)
  case decodingFailed

  var errorDescription: String? {
    switch self {
      case .notConfigured:
        return "Turn on Translation AI in Mimik Settings and choose a model."
      case .emptySourceText:
        return "Add a default-language translation first, then run AI translate."
      case .emptyModelResponse:
        return "The model returned an empty translation. Try again or pick another model."
      case .invalidBaseURL:
        return "Ollama base URL is invalid. Use something like http://127.0.0.1:11434"
      case .httpStatus(let code, let body):
        let snippet = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if snippet.isEmpty {
          return "Ollama request failed (HTTP \(code))."
        }
        return "Ollama request failed (HTTP \(code)): \(snippet)"
      case .transport(let error):
        return "Couldn't reach Ollama: \(error.localizedDescription)"
      case .decodingFailed:
        return "Couldn't read Ollama's response. Check that Ollama is running."
    }
  }
}