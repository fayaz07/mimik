//
//  WorkspaceDashboardStats.swift
//  Mimik
//

import Foundation

struct WorkspaceDashboardStats: Sendable, Equatable {
  let appCount: Int
  let activeLanguageCount: Int
  let defaultLanguageCode: String
  /// User-visible groups (excludes the internal root group).
  let groupCount: Int
  let keyCount: Int
  let filledTranslationSlots: Int
  let totalTranslationSlots: Int
  let fullyTranslatedKeyCount: Int
  let keysMissingDefaultCount: Int
  let hasGitRepository: Bool
  let aiTranslateConfigured: Bool

  var coverageFraction: Double {
    guard totalTranslationSlots > 0 else { return 0 }
    return Double(filledTranslationSlots) / Double(totalTranslationSlots)
  }

  var coveragePercent: Int {
    Int((coverageFraction * 100).rounded())
  }
}