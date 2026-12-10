//
//  WSDashboardViewModel.swift
//  Mimik
//

import Foundation

@Observable
final class WSDashboardViewModel {
  private let statsUsecase: WorkspaceDashboardStatsUsecase

  init(statsUsecase: WorkspaceDashboardStatsUsecase) {
    self.statsUsecase = statsUsecase
  }

  var statsState: ViewState<WorkspaceDashboardStats> = .idle()

  func load(workspaceId: UUID) {
    statsState = .loading()
    Task {
      do {
        let stats = try await statsUsecase.load(workspaceId: workspaceId)
        await MainActor.run {
          statsState = .success(data: stats)
        }
      } catch {
        await MainActor.run {
          statsState = .failure(error: "Couldn't load workspace stats.")
        }
      }
    }
  }
}