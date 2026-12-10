//
//  TranslationAIContainerDI.swift
//  Mimik
//

import Factory

extension Container {
  var translationAIClient: Factory<TranslationAIClient> {
    self { OllamaTranslationAIClient() }
      .scope(.singleton)
  }

  var aiTranslationUsecase: Factory<AITranslationUsecase> {
    self {
      AITranslationUsecase(
        client: self.translationAIClient(),
        repo: self.trslnRepo(),
        getWorkspaceUsecase: self.getUsecase(),
        langUsecase: self.addLangUsecase(),
        valueUsecase: self.trslnValueUsecase()
      )
    }
  }
}