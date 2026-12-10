//
//  WorkspaceSettingsScreen.swift
//  Mimik
//
//  Created by Fayaz Mohammad on 14/10/25.
//

import SwiftUI
import Factory

struct WSSettingsScreen: View {
  var data: WorkspaceDTO
  
  @EnvironmentObject var router: AppNavigationRouter
  @State private var viewModel: WSSettingsViewModel
  
  init(data: WorkspaceDTO) {
    self.data = data
    self._viewModel = State(
      wrappedValue: WSSettingsViewModel(
        workspaceRepository: Container.shared.workspaceRepository.resolve(),
        exportUsecase: Container.shared.exportWorkspaceUsecase.resolve()
      )
    )
  }
  
  var body: some View {
    VStack {
      content
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.white)
    .navigationTitle("Settings - \(data.name)")
  }
  
  @State private var showExportSuccess = false

  var content: some View {
    ZStack {
      VStack(alignment: .leading, spacing: 32) {
        backupView()
        deleteView()
        Spacer()
      }

      if viewModel.deleteState.hasError {
        Snackbar(text: viewModel.deleteState.error!, show: true)
      }
      Snackbar(text: "Workspace exported", show: showExportSuccess)
    }
    .padding(16)
  }

  func backupView() -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Backup")
        .font(.title)
      Text(
        "Export a JSON snapshot of this workspace (schema version \(MimikWorkspaceExportSchema.currentVersion)) to back up or move it to another Mac."
      )
      .font(.body)
      .foregroundStyle(.secondary)

      if let error = viewModel.exportState.error, viewModel.exportState.hasError {
        Text(error)
          .font(.caption)
          .foregroundColor(AppColors.danger)
      }

      FilledButton(
        text: "Export workspace…",
        loading: viewModel.exportState.loading,
        onTap: exportWorkspace
      )
    }
  }

  private func exportWorkspace() {
    Task {
      do {
        let payload = try await viewModel.exportJSON(
          workspaceId: data.id,
          workspaceName: data.name
        )
        WorkspaceBackupFilePanels.saveExport(
          json: payload.json,
          suggestedFilename: payload.filename
        ) { result in
          switch result {
          case .success:
            showExportSuccess = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
              showExportSuccess = false
            }
          case .failure:
            viewModel.exportState = .failure(error: "Couldn't save the file.")
          }
        }
      } catch {
        // exportState updated in view model
      }
    }
  }
  
  func deleteView() -> some View {
    return VStack(alignment: .leading) {
      Text("Delete")
        .font(.title)
        .padding(.bottom, 8)
      
      HStack {
        VStack(alignment: .leading) {
          Text("Delete Workspace")
            .font(.title2)
          Text(
            "Once you delete a workspace, there is no going back. Please be certain."
          )
          .font(.body)
        }
        
        Spacer(minLength: 16)
        
        FilledButton(
          text: "Delete",
          loading: viewModel.deleteState.loading,
          bgColor: Color.red,
          onTap: onDeleteWorkspace
        )
      }
      .onChange(of: viewModel.events) { _, event in
          guard let eventData = event.data else { return }
          
          switch eventData {
          case .deleted:
              router.pop()
              
          case .deleteFailed(let message):
              // Show toast/snackbar maybe
              print("Deletion failed: \(message)")

          case .nameChanged:
              // Ignore or handle if needed
              break
          }
      }
    }
  }

  private func onDeleteWorkspace() {
    viewModel.deleteWorkspace(id: data.id)
  }
}

#Preview {
  let workspace = WorkspaceDTO(
    id: UUID(),
    name: "Workspace 1",
    desc: "Workspace 1 Description",
    defLang: "en",
    createdAt: Date(),
    updatedAt: Date(),
    lastAccessed: Date(),
    vcsRootPath: nil,
    vcsLastCommittedContentHash: nil
  )

  VStack {
    WSSettingsScreen(data: workspace)
  }
}
