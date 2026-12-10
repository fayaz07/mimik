//
//  DashboardStatCard.swift
//  Mimik
//

import SwiftUI

struct DashboardStatCard: View {
  let title: String
  let value: String
  let subtitle: String
  let systemImage: String
  var tint: Color = AppColors.primaryStart

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        Image(systemName: systemImage)
          .font(.body.weight(.semibold))
          .foregroundStyle(tint)
        Text(title)
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.secondary)
      }
      Text(value)
        .font(.title.weight(.bold))
        .foregroundStyle(.primary)
      Text(subtitle)
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(2)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(16)
    .background(
      RoundedRectangle(cornerRadius: 14)
        .fill(.white)
        .shadow(color: .black.opacity(0.05), radius: 8, y: 3)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .stroke(AppColors.cardBorder, lineWidth: 1)
    )
  }
}