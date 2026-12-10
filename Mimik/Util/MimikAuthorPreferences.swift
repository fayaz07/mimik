//
//  MimikAuthorPreferences.swift
//  Mimik
//

import Foundation

/// App-wide identity used for Git commits and shown in Version Control.
enum MimikAuthorPreferences {
  private static let nameKey = "mimik.author.name"
  private static let emailKey = "mimik.author.email"

  static var name: String {
    get { UserDefaults.standard.string(forKey: nameKey) ?? "" }
    set { UserDefaults.standard.set(newValue, forKey: nameKey) }
  }

  static var email: String {
    get { UserDefaults.standard.string(forKey: emailKey) ?? "" }
    set { UserDefaults.standard.set(newValue, forKey: emailKey) }
  }

  static var storedIdentity: GitUserIdentity? {
    let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedName.isEmpty, !trimmedEmail.isEmpty else { return nil }
    return GitUserIdentity(name: trimmedName, email: trimmedEmail)
  }

  static var isConfigured: Bool {
    storedIdentity != nil
  }

  /// App settings first, then global Git config as a fallback for display only.
  static func effectiveIdentityForDisplay() -> GitUserIdentity? {
    if let stored = storedIdentity { return stored }
    return GitCommandRunner.readGlobalIdentity()
  }

  static func identityForCommits() throws -> GitUserIdentity {
    guard let identity = storedIdentity else {
      throw GitCommandError.missingAuthor
    }
    return identity
  }
}