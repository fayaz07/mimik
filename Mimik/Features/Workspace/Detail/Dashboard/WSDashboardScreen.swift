//
//  WorkspaceDashboardScreen.swift
//  Mimik
//
//  Created by Fayaz Mohammad on 14/10/25.
//

import SwiftUI
import Factory

struct WSDashboardScreen: View {
  let data: WorkspaceDTO

  @State private var viewModel: WSDashboardViewModel

  init(data: WorkspaceDTO) {
    self.data = data
    self._viewModel = State(wrappedValue: Container.shared.wsDashboardViewModel.resolve())
  }

  private let statColumns = [
    GridItem(.adaptive(minimum: 200, maximum: 280), spacing: 16),
  ]

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        headerSection

        ViewStateUIBuilder(state: viewModel.statsState) {
          ProgressView()
            .frame(maxWidth: .infinity, minHeight: 200)
        } forError: { error in
          Text(error)
            .foregroundStyle(AppColors.danger)
        } forData: { stats in
          statsContent(stats)
        } forNoData: {
          EmptyView()
        }
      }
      .padding(20)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(AppColors.canvasBackground)
    .navigationTitle("Dashboard")
    .onAppear {
      viewModel.load(workspaceId: data.id)
    }
  }

  private var headerSection: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(data.name)
        .font(.title2.bold())
      if !data.desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        Text(data.desc)
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }
      Text("Default language: \(data.defLang.uppercased())")
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder
  private func statsContent(_ stats: WorkspaceDashboardStats) -> some View {
    coverageCard(stats)

    LazyVGrid(columns: statColumns, spacing: 16) {
      DashboardStatCard(
        title: "Apps",
        value: "\(stats.appCount)",
        subtitle: stats.appCount == 1 ? "Target in this workspace" : "Export targets",
        systemImage: "apps.iphone"
      )
      DashboardStatCard(
        title: "Languages",
        value: "\(stats.activeLanguageCount)",
        subtitle: "Active locales",
        systemImage: "globe"
      )
      DashboardStatCard(
        title: "Groups",
        value: "\(stats.groupCount)",
        subtitle: "Translation folders",
        systemImage: "folder.fill"
      )
      DashboardStatCard(
        title: "Keys",
        value: "\(stats.keyCount)",
        subtitle: "String entries",
        systemImage: "character.book.closed.fill"
      )
    }

    insightsSection(stats)
    statusSection(stats)
  }

  private func coverageCard(_ stats: WorkspaceDashboardStats) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        VStack(alignment: .leading, spacing: 4) {
          Text("Translation coverage")
            .font(.headline)
          Text("Shared default values across all active languages")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        Spacer()
        Text("\(stats.coveragePercent)%")
          .font(.system(size: 36, weight: .bold, design: .rounded))
          .foregroundStyle(coverageColor(stats))
      }

      GeometryReader { geo in
        ZStack(alignment: .leading) {
          Capsule()
            .fill(Color.gray.opacity(0.15))
          Capsule()
            .fill(coverageColor(stats))
            .frame(width: geo.size.width * stats.coverageFraction)
        }
      }
      .frame(height: 10)

      Text(
        "\(stats.filledTranslationSlots) of \(stats.totalTranslationSlots) language slots filled"
      )
      .font(.caption)
      .foregroundStyle(.secondary)
    }
    .padding(20)
    .background(
      RoundedRectangle(cornerRadius: 16)
        .fill(.white)
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 16)
        .stroke(AppColors.cardBorder, lineWidth: 1)
    )
  }

  private func insightsSection(_ stats: WorkspaceDashboardStats) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("At a glance")
        .font(.headline)

      insightRow(
        icon: "checkmark.circle.fill",
        tint: AppColors.success,
        title: "Fully translated keys",
        detail: "\(stats.fullyTranslatedKeyCount) of \(stats.keyCount)"
      )
      insightRow(
        icon: "exclamationmark.circle.fill",
        tint: AppColors.warning,
        title: "Missing default text",
        detail: "\(stats.keysMissingDefaultCount) key(s) need \(stats.defaultLanguageCode.uppercased())"
      )
    }
    .padding(16)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: 14)
        .fill(.white)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .stroke(AppColors.cardBorder, lineWidth: 1)
    )
  }

  private func statusSection(_ stats: WorkspaceDashboardStats) -> some View {
    HStack(spacing: 12) {
      statusChip(
        title: "Git",
        on: stats.hasGitRepository,
        onLabel: "Repository linked",
        offLabel: "Not set up"
      )
      statusChip(
        title: "AI translate",
        on: stats.aiTranslateConfigured,
        onLabel: "Ollama ready",
        offLabel: "Configure in Settings"
      )
    }
  }

  private func insightRow(icon: String, tint: Color, title: String, detail: String) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon)
        .foregroundStyle(tint)
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.subheadline.weight(.medium))
        Text(detail)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      Spacer()
    }
  }

  private func statusChip(
    title: String,
    on: Bool,
    onLabel: String,
    offLabel: String
  ) -> some View {
    HStack(spacing: 8) {
      Circle()
        .fill(on ? AppColors.success : Color.gray.opacity(0.35))
        .frame(width: 8, height: 8)
      VStack(alignment: .leading, spacing: 2) {
        Text(title)
          .font(.caption.weight(.semibold))
        Text(on ? onLabel : offLabel)
          .font(.caption2)
          .foregroundStyle(.secondary)
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .background(
      RoundedRectangle(cornerRadius: 10)
        .fill(.white)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 10)
        .stroke(AppColors.cardBorder, lineWidth: 1)
    )
  }

  private func coverageColor(_ stats: WorkspaceDashboardStats) -> Color {
    if stats.totalTranslationSlots == 0 { return .secondary }
    if stats.coverageFraction >= 1 { return AppColors.success }
    if stats.coverageFraction >= 0.5 { return AppColors.warning }
    return AppColors.danger
  }
}

#Preview {
  WSDashboardScreen(
    data: WorkspaceDTO(
      id: UUID(),
      name: "Demo",
      desc: "Sample workspace",
      defLang: "en",
      createdAt: Date(),
      updatedAt: Date(),
      lastAccessed: Date(),
      vcsRootPath: nil,
      vcsLastCommittedContentHash: nil
    )
  )
}