//
//  DashboardView.swift
//  Mimik
//
//  Created by Mohammad Fayaz on 24/03/25.
//

import SwiftUI
import Factory
import Flow

struct HomeScreen: View {

  @EnvironmentObject var router: AppNavigationRouter
  @InjectedObject(\.homeViewModel) private var viewModel
  @Injected(\.importWorkspaceUsecase) private var importWorkspaceUsecase
  @Environment(\.managedObjectContext) var moc

  @State private var isImporting = false
  @State private var importError: String?
  @State private var showImportSuccess = false
  
  var body: some View {
    ScrollView {
      recentWorkspacesSection
        .navigationTitle(LocalizedStringKey("screen.home"))
        .padding(16)
    }
    .background(.white)
    .overlay {
      if let importError {
        VStack {
          Spacer()
          Text(importError)
            .font(.caption)
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(AppColors.danger)
            .cornerRadius(8)
            .padding(.bottom, 24)
        }
        .transition(.opacity)
      }
    }
    .overlay {
      Snackbar(text: "Workspace imported", show: showImportSuccess)
    }
    .onAppear {
      viewModel.fetchWorkspaces()
    }
    .onChange(of: router.currentScreen) { _, newPath in
      if newPath == .home {
        viewModel.fetchWorkspaces()
      }
    }
  }
   
  var recentWorkspacesSection: some View {
    VStack {
      HStack {
        Text("Recent Workspaces")
          .font(.title)
          .padding(.top, 16)
        Spacer()
      }.padding(0)
      
      ViewStateUIBuilder(
        state: viewModel.workspaces,
        forLoading: {
          ProgressView()
        },
        forError: { error in
          Text("Error: \(error)")
        },
        forData: { items in
          return WorkspacesList(items: items)
        },
        forNoData: {
          Text("No items found.")
        }
      ).padding(0)
    }
  }
  
  private func onAddWorkspace() {
    router.push(to: .workspace(.add))
  }

  private func onImportWorkspace() {
    importError = nil
    WorkspaceBackupFilePanels.pickImportURL { url in
      guard let url else { return }
      isImporting = true
      Task {
        do {
          let workspace = try await importWorkspaceUsecase.importFromURL(url)
          await MainActor.run {
            isImporting = false
            showImportSuccess = true
            viewModel.fetchWorkspaces()
            router.push(to: .workspace(.detail(id: workspace.id)))
          }
          try? await Task.sleep(nanoseconds: 1_600_000_000)
          await MainActor.run { showImportSuccess = false }
        } catch {
          await MainActor.run {
            isImporting = false
            importError =
              (error as? LocalizedError)?.errorDescription
              ?? "Couldn't import the workspace."
          }
          try? await Task.sleep(nanoseconds: 4_000_000_000)
          await MainActor.run { importError = nil }
        }
      }
    }
  }
  
  @ViewBuilder
  private func WorkspacesList(items: [WorkspaceDTO]) -> some View {
    VStack(alignment: .leading) {
      if items.isEmpty {
        VStack(alignment: .center) {
          Text("No items found.")
            .padding(.top, 16)
            .padding(.bottom, 16)
          HFlow(alignment: .firstTextBaseline, spacing: 16) {
            AddAppCardView(action: onAddWorkspace)
            ImportWorkspaceCardView(action: onImportWorkspace, loading: isImporting)
          }
        }
      } else {
        HStack {
          HFlow(alignment: .firstTextBaseline, spacing: 16) {
            ForEach(items, id: \.self) { item in
              WorkspaceCardView(data: item, showLastAccessed: true) { _ in
                router.push(to: .workspace(.detail(id: item.id)))
              }
            }
            AddAppCardView(action: onAddWorkspace)
            ImportWorkspaceCardView(action: onImportWorkspace, loading: isImporting)
          }
          Spacer()
        }
      }
    }.padding(0)
  }
}

#Preview {
  HomeScreen()
}
