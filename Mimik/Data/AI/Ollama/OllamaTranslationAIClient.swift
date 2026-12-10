//
//  OllamaTranslationAIClient.swift
//  Mimik
//

import Foundation

final class OllamaTranslationAIClient: TranslationAIClient, @unchecked Sendable {
  private let session: URLSession

  init(session: URLSession = .shared) {
    self.session = session
  }

  func listModels() async throws -> [String] {
    let base = try baseURL()
    let url = base.appendingPathComponent("api/tags")
    let data = try await data(for: URLRequest(url: url))
    let decoded = try JSONDecoder().decode(OllamaTagsResponse.self, from: data)
    return decoded.models.map(\.name).sorted()
  }

  func translate(_ request: TranslationAIRequest) async throws -> String {
    let trimmedSource = request.sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedSource.isEmpty else { throw TranslationAIError.emptySourceText }

    let model = MimikTranslationAIPreferences.ollamaModel
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !model.isEmpty else { throw TranslationAIError.notConfigured }

    let base = try baseURL()
    let url = base.appendingPathComponent("api/chat")
    var urlRequest = URLRequest(url: url)
    urlRequest.httpMethod = "POST"
    urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")

    let body = OllamaChatRequest(
      model: model,
      stream: false,
      messages: [
        .init(role: "system", content: TranslationAIPromptBuilder.systemPrompt()),
        .init(role: "user", content: TranslationAIPromptBuilder.userPrompt(for: request)),
      ],
      options: .init(temperature: MimikTranslationAIPreferences.translationTemperature)
    )
    urlRequest.httpBody = try JSONEncoder().encode(body)

    let data = try await data(for: urlRequest)
    let decoded = try JSONDecoder().decode(OllamaChatResponse.self, from: data)
    let text = sanitizeModelOutput(decoded.message.content)
    guard !text.isEmpty else { throw TranslationAIError.emptyModelResponse }
    return text
  }

  private func baseURL() throws -> URL {
    guard let url = MimikTranslationAIPreferences.normalizedOllamaBaseURL() else {
      throw TranslationAIError.invalidBaseURL
    }
    return url
  }

  private func data(for request: URLRequest) async throws -> Data {
    do {
      let (data, response) = try await session.data(for: request)
      guard let http = response as? HTTPURLResponse else {
        throw TranslationAIError.decodingFailed
      }
      guard (200 ... 299).contains(http.statusCode) else {
        let body = String(data: data, encoding: .utf8) ?? ""
        throw TranslationAIError.httpStatus(http.statusCode, body: body)
      }
      return data
    } catch let error as TranslationAIError {
      throw error
    } catch {
      throw TranslationAIError.transport(error)
    }
  }

  private func sanitizeModelOutput(_ raw: String) -> String {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.hasPrefix("```") {
      let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
      if lines.count >= 2 {
        let inner = lines.dropFirst().drop(while: { $0.isEmpty })
        if let last = inner.last, last.hasPrefix("```") {
          text = inner.dropLast().joined(separator: "\n")
        } else {
          text = inner.joined(separator: "\n")
        }
      }
    }
    if text.hasPrefix("\""), text.hasSuffix("\""), text.count >= 2 {
      text = String(text.dropFirst().dropLast())
    }
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
  }
}