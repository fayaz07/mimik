//
//  OllamaAPIModels.swift
//  Mimik
//

import Foundation

struct OllamaTagsResponse: Decodable {
  struct Model: Decodable {
    let name: String
  }
  let models: [Model]
}

struct OllamaChatRequest: Encodable {
  struct Message: Encodable {
    let role: String
    let content: String
  }

  struct Options: Encodable {
    let temperature: Double
  }

  let model: String
  let stream: Bool
  let messages: [Message]
  let options: Options
}

struct OllamaChatResponse: Decodable {
  struct Message: Decodable {
    let content: String
  }
  let message: Message
}