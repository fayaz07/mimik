//
//  TranslationAISettingsViewModel.swift
//  Mimik
//

import Foundation

@Observable
final class TranslationAISettingsViewModel {
  private let aiUsecase: AITranslationUsecase

  init(aiUsecase: AITranslationUsecase) {
    self.aiUsecase = aiUsecase
    loadFromPreferences()
  }

  var isEnabled: Bool = false
  var provider: MimikTranslationAIPreferences.Provider = .ollama
  var ollamaBaseURL: String = MimikTranslationAIPreferences.defaultOllamaBaseURL
  var ollamaModel: String = ""

  var availableModels: [String] = []
  var modelsState: ViewState<String> = .idle()
  var testState: ViewState<String> = .idle()
  var statusMessage: String?

  func loadFromPreferences() {
    isEnabled = MimikTranslationAIPreferences.isEnabled
    provider = MimikTranslationAIPreferences.provider
    ollamaBaseURL = MimikTranslationAIPreferences.ollamaBaseURL
    ollamaModel = MimikTranslationAIPreferences.ollamaModel
  }

  func persist() {
    MimikTranslationAIPreferences.isEnabled = isEnabled
    MimikTranslationAIPreferences.provider = provider
    MimikTranslationAIPreferences.ollamaBaseURL = ollamaBaseURL
      .trimmingCharacters(in: .whitespacesAndNewlines)
    MimikTranslationAIPreferences.ollamaModel = ollamaModel
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func refreshModels() {
    persist()
    modelsState = .loading()
    statusMessage = nil
    Task {
      do {
        let models = try await aiUsecase.listAvailableModels()
        await MainActor.run {
          self.availableModels = models
          if !models.contains(self.ollamaModel), let first = models.first {
            self.ollamaModel = first
            MimikTranslationAIPreferences.ollamaModel = first
          }
          self.modelsState = .idle()
          self.statusMessage = models.isEmpty
            ? "Ollama responded but returned no models. Pull a model with `ollama pull <name>`."
            : "Found \(models.count) model(s)."
        }
      } catch {
        await MainActor.run {
          self.modelsState = .failure(error: error.localizedDescription)
          self.statusMessage = nil
        }
      }
    }
  }

  func testConnection() {
    persist()
    testState = .loading()
    statusMessage = nil
    Task {
      do {
        _ = try await aiUsecase.listAvailableModels()
        let sample = try await OllamaTranslationAIClient().translate(
          TranslationAIRequest(
            sourceText: "Hello",
            sourceLanguageName: "English",
            sourceLanguageCode: "en",
            targetLanguageName: "Spanish",
            targetLanguageCode: "es",
            keyName: "greeting"
          )
        )
        await MainActor.run {
          self.testState = .idle()
          self.statusMessage = "Connection OK. Sample: \"Hello\" → \"\(sample)\""
        }
      } catch {
        await MainActor.run {
          self.testState = .failure(error: error.localizedDescription)
        }
      }
    }
  }
}