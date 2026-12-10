//
//  TranslationAISettingsView.swift
//  Mimik
//

import SwiftUI
import Factory

struct TranslationAISettingsView: View {
  @State private var viewModel = TranslationAISettingsViewModel(
    aiUsecase: Container.shared.aiTranslationUsecase.resolve()
  )

  var body: some View {
    @Bindable var vm = viewModel
    Form {
      Section {
        Toggle("Enable Translation AI", isOn: $vm.isEnabled)
          .onChange(of: vm.isEnabled) { _, _ in vm.persist() }

        Picker("Provider", selection: $vm.provider) {
          ForEach(MimikTranslationAIPreferences.Provider.allCases) { provider in
            Text(provider.displayName).tag(provider)
          }
        }
        .onChange(of: vm.provider) { _, _ in vm.persist() }
      } header: {
        Text("Translation AI")
      } footer: {
        Text(
          "App-wide setting. Uses your workspace default language as the source. Model temperature is fixed at 0 for consistent results."
        )
      }

      if viewModel.isEnabled {
        Section("Ollama") {
          TextField("Base URL", text: $vm.ollamaBaseURL)
            .textFieldStyle(.roundedBorder)
            .onSubmit { vm.persist() }

          HStack {
            if viewModel.availableModels.isEmpty {
              TextField("Model name", text: $vm.ollamaModel)
                .textFieldStyle(.roundedBorder)
                .onSubmit { vm.persist() }
            } else {
              Picker("Model", selection: $vm.ollamaModel) {
                ForEach(viewModel.availableModels, id: \.self) { name in
                  Text(name).tag(name)
                }
              }
              .onChange(of: vm.ollamaModel) { _, _ in vm.persist() }
            }

            Button("Load models") {
              viewModel.refreshModels()
            }
            .disabled(viewModel.modelsState.loading)
          }

          if viewModel.modelsState.loading || viewModel.testState.loading {
            ProgressView()
          }

          if let error = viewModel.modelsState.error ?? viewModel.testState.error {
            Text(error)
              .font(.caption)
              .foregroundStyle(.red)
          }

          Button("Test connection") {
            viewModel.testConnection()
          }
          .disabled(viewModel.testState.loading)
        }

        if let status = viewModel.statusMessage {
          Section {
            Text(status)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
      }
    }
    .formStyle(.grouped)
    .frame(minWidth: 480, minHeight: 360)
    .padding()
    .navigationTitle("Translation AI")
    .onAppear {
      viewModel.loadFromPreferences()
    }
  }
}

#Preview {
  TranslationAISettingsView()
}