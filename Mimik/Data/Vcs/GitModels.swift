//
//  GitModels.swift
//  Mimik
//

import Foundation

struct GitCommitSummary: Identifiable, Hashable, Sendable {
  let id: String
  let shortHash: String
  let subject: String
  let authorName: String
  let authoredAt: Date
}

struct GitUserIdentity: Hashable, Sendable {
  let name: String
  let email: String
}

struct GitRepositoryStatus: Hashable, Sendable {
  let rootURL: URL
  let isGitRepository: Bool
  let branch: String?
  let isDirty: Bool
  let changedFileCount: Int
  let identity: GitUserIdentity?
  /// `origin` fetch URL when configured.
  let remoteOriginURL: String?
  /// False right after `git init` before the first commit.
  let hasCommits: Bool
}

enum GitRemoteSyncState: Equatable, Sendable {
  case noRemote
  case noUpstream
  case noLocalCommits
  case upToDate
  case teamHasUpdates(behind: Int)
  case youHaveUpdatesToShare(ahead: Int)
  case bothChanged(localAhead: Int, teamBehind: Int)

  var needsPickAWinner: Bool {
    if case .bothChanged = self { return true }
    return false
  }

  var summary: String {
    switch self {
    case .noRemote:
      return "Add a remote to sync with your team."
    case .noUpstream:
      return "Share once to connect this branch to the server."
    case .noLocalCommits:
      return "Create your first commit before syncing."
    case .upToDate:
      return "In sync with the server."
    case .teamHasUpdates(let behind):
      return "The team saved \(behind) update\(behind == 1 ? "" : "s") you don't have yet."
    case .youHaveUpdatesToShare(let ahead):
      return "You have \(ahead) commit\(ahead == 1 ? "" : "s") to share on the server."
    case .bothChanged(let ahead, let behind):
      return
        "You and the team both saved changes (\(ahead) yours, \(behind) on the server). Pick which version to keep."
    }
  }
}

enum GitCommandError: LocalizedError {
  case gitNotAvailable
  case failed(command: String, stderr: String)
  case invalidRepository(URL)
  case nothingToCommit
  case missingAuthor
  case sandboxBlocked
  case noCommitsYet
  case syncVersionsDiverged
  case snapshotWorkspaceMismatch

  var errorDescription: String? {
    switch self {
    case .gitNotAvailable:
      return "Git isn't available on this Mac. Install Xcode Command Line Tools or Git."
    case .failed(_, let stderr):
      return stderr.isEmpty ? "A Git command failed." : stderr
    case .invalidRepository(let url):
      return "Not a Git repository at \(url.path)."
    case .nothingToCommit:
      return "Nothing to commit — workspace snapshot matches the last commit."
    case .missingAuthor:
      return "Set your name and email under Author below before committing."
    case .sandboxBlocked:
      return "Git can't run while the app is sandboxed. Rebuild Mimik with App Sandbox disabled (required for Version Control)."
    case .noCommitsYet:
      return "Create your first commit with Save & Commit before pushing or pulling."
    case .syncVersionsDiverged:
      return "You and the team both saved different versions. Choose \"Use team version\" or \"Keep my version\" below."
    case .snapshotWorkspaceMismatch:
      return "The backup in the repository doesn't match this workspace."
    }
  }
}

enum WorkspaceVcsPaths {
  static func defaultRoot(for workspace: WorkspaceDTO) -> URL {
    let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
    let slug = sanitize(workspace.name)
    let shortId = workspace.id.uuidString.prefix(8)
    return docs
      .appendingPathComponent("Mimik/Workspaces", isDirectory: true)
      .appendingPathComponent("\(slug)-\(shortId)", isDirectory: true)
  }

  static func resolveRoot(storedPath: String?, workspace: WorkspaceDTO) -> URL {
    if let storedPath, !storedPath.isEmpty {
      return URL(fileURLWithPath: storedPath, isDirectory: true)
    }
    return defaultRoot(for: workspace)
  }

  private static func sanitize(_ name: String) -> String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let fallback = trimmed.isEmpty ? "workspace" : trimmed
    let cleaned =
      fallback
      .replacingOccurrences(of: "/", with: "-")
      .replacingOccurrences(of: ":", with: "-")
    return cleaned.isEmpty ? "workspace" : cleaned
  }
}