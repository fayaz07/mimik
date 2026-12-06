//
//  WorkspaceSettingsViewModel.swift
//  Mimik
//
//  Created by Fayaz Mohammad on 14/10/25.
//

import Foundation
import CoreData

@Observable
class WSSettingsViewModel {
  private let workspaceRepository: WorkspaceRepository
  private let exportUsecase: ExportWorkspaceUsecase

  init(
    workspaceRepository: WorkspaceRepository,
    exportUsecase: ExportWorkspaceUsecase
  ) {
    self.workspaceRepository = workspaceRepository
    self.exportUsecase = exportUsecase
  }

  var deleteState: ViewState<Void> = ViewState.idle()
  var exportState: ViewState<Void> = ViewState.idle()
  var events: ViewEvent<WSSettingsEvents> = .init(
    isError: false,
    data: nil
  )
  
  func deleteWorkspace(id: UUID) {
    deleteState = .loading()

    Task {
      do {
        try await workspaceRepository.delete(id: id)
        await MainActor.run {
          deleteState = .success(data: ())
          events = .push(WSSettingsEvents.deleted)
        }
      } catch {
        await MainActor.run {
          deleteState = .failure(error: "Unable to delete workspace")
        }

        try? await Task.sleep(nanoseconds: 4_000_000_000)
        await MainActor.run {
          deleteState = .idle()
        }
      }
    }
  }

  func exportJSON(workspaceId: UUID, workspaceName: String) async throws -> (json: String, filename: String) {
    await MainActor.run { exportState = .loading() }
    do {
      let json = try await exportUsecase.exportJSON(workspaceId: workspaceId)
      let filename = exportUsecase.suggestedFilename(for: workspaceName)
      await MainActor.run { exportState = .success(data: ()) }
      return (json, filename)
    } catch {
      let message = (error as? LocalizedError)?.errorDescription
        ?? "Couldn't export this workspace."
      await MainActor.run { exportState = .failure(error: message) }
      throw error
    }
  }
}
