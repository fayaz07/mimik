//
//  GitCommandRunner.swift
//  Mimik
//

import Foundation

enum GitCommandRunner {
  private static let gitExecutableURL: URL? = {
    let candidates = [
      "/opt/homebrew/bin/git",
      "/usr/local/bin/git",
      "/Library/Developer/CommandLineTools/usr/bin/git",
      "/usr/bin/git",
    ]
    let fm = FileManager.default
    for path in candidates where fm.isExecutableFile(atPath: path) {
      return URL(fileURLWithPath: path)
    }
    return nil
  }()

  private static let isoParser: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime]
    return f
  }()

  static func isInsideWorkTree(at rootURL: URL) -> Bool {
    (try? run(in: rootURL, arguments: ["rev-parse", "--is-inside-work-tree"])) == "true"
  }

  static func initRepository(at rootURL: URL) throws {
    _ = try run(in: rootURL, arguments: ["init"])
  }

  static func hasCommits(at rootURL: URL) -> Bool {
    guard isInsideWorkTree(at: rootURL) else { return false }
    return (try? run(in: rootURL, arguments: ["rev-parse", "--verify", "HEAD"])) != nil
  }

  static func currentBranch(at rootURL: URL) -> String? {
    guard isInsideWorkTree(at: rootURL) else { return nil }
    if let branch = try? run(in: rootURL, arguments: ["branch", "--show-current"]), !branch.isEmpty {
      return branch
    }
    if let symbolic = try? run(in: rootURL, arguments: ["symbolic-ref", "--short", "HEAD"]), !symbolic.isEmpty {
      return symbolic
    }
    return defaultBranchName(at: rootURL)
  }

  private static func defaultBranchName(at rootURL: URL) -> String {
    if let configured = try? run(in: rootURL, arguments: ["config", "--get", "init.defaultBranch"]),
       !configured.isEmpty
    {
      return configured
    }
    return "master"
  }

  static func changedFileCount(at rootURL: URL) -> Int {
    guard isInsideWorkTree(at: rootURL) else { return 0 }
    let output = (try? run(in: rootURL, arguments: ["status", "--porcelain"])) ?? ""
    guard !output.isEmpty else { return 0 }
    return output.split(separator: "\n").count
  }

  static func readGlobalIdentity() -> GitUserIdentity? {
    let name =
      (try? run(in: nil, arguments: ["config", "--global", "user.name"]))?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let email =
      (try? run(in: nil, arguments: ["config", "--global", "user.email"]))?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard !name.isEmpty, !email.isEmpty else { return nil }
    return GitUserIdentity(name: name, email: email)
  }

  static func stageAll(at rootURL: URL) throws {
    _ = try run(in: rootURL, arguments: ["add", "-A"])
  }

  static func commit(at rootURL: URL, message: String, author: GitUserIdentity) throws {
    _ = try run(
      in: rootURL,
      arguments: [
        "-c", "user.name=\(author.name)",
        "-c", "user.email=\(author.email)",
        "commit", "-m", message,
      ]
    )
  }

  static func hasStagedOrUnstagedChanges(at rootURL: URL) throws -> Bool {
    let porcelain = try run(in: rootURL, arguments: ["status", "--porcelain"])
    return !porcelain.isEmpty
  }

  static func log(at rootURL: URL, limit: Int = 50) -> [GitCommitSummary] {
    guard isInsideWorkTree(at: rootURL), hasCommits(at: rootURL) else { return [] }
    guard
      let output = try? run(
        in: rootURL,
        arguments: [
          "log",
          "-n",
          "\(limit)",
          "--format=%H%x1f%h%x1f%s%x1f%an%x1f%aI",
        ]
      )
    else { return [] }
    guard !output.isEmpty else { return [] }

    return output.split(separator: "\n").compactMap { line in
      let parts = String(line).split(separator: "\u{1f}", omittingEmptySubsequences: false)
      guard parts.count >= 5 else { return nil }
      let hash = String(parts[0])
      let short = String(parts[1])
      let subject = String(parts[2])
      let author = String(parts[3])
      let dateString = String(parts[4])
      let date = isoParser.date(from: dateString) ?? Date()
      return GitCommitSummary(
        id: hash,
        shortHash: short,
        subject: subject,
        authorName: author,
        authoredAt: date
      )
    }
  }

  static func remoteURL(at rootURL: URL, name: String = "origin") -> String? {
    guard isInsideWorkTree(at: rootURL) else { return nil }
    let url = try? run(in: rootURL, arguments: ["remote", "get-url", name])
    guard let url, !url.isEmpty else { return nil }
    return url
  }

  static func setRemoteOrigin(at rootURL: URL, url: String) throws {
    let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else {
      throw GitCommandError.failed(command: "remote", stderr: "Remote URL is required.")
    }
    if remoteURL(at: rootURL) != nil {
      _ = try run(in: rootURL, arguments: ["remote", "set-url", "origin", trimmed])
    } else {
      _ = try run(in: rootURL, arguments: ["remote", "add", "origin", trimmed])
    }
  }

  static func removeRemoteOrigin(at rootURL: URL) throws {
    _ = try run(in: rootURL, arguments: ["remote", "remove", "origin"])
  }

  static func remoteBranchExists(
    at rootURL: URL,
    remote: String = "origin",
    branch: String? = nil
  ) -> Bool {
    guard isInsideWorkTree(at: rootURL) else { return false }
    let branchName = branch ?? currentBranch(at: rootURL) ?? "main"
    return (try? run(in: rootURL, arguments: ["rev-parse", "--verify", "\(remote)/\(branchName)"])) != nil
  }

  private static func hasUpstream(at rootURL: URL, branch: String) -> Bool {
    let out = try? run(in: rootURL, arguments: ["rev-parse", "--abbrev-ref", "\(branch)@{upstream}"])
    guard let out, !out.isEmpty, !out.contains("fatal") else { return false }
    return true
  }

  static func push(at rootURL: URL, remote: String = "origin") throws {
    guard isInsideWorkTree(at: rootURL) else {
      throw GitCommandError.invalidRepository(rootURL)
    }
    guard hasCommits(at: rootURL) else {
      throw GitCommandError.noCommitsYet
    }
    guard remoteURL(at: rootURL, name: remote) != nil else {
      throw GitCommandError.failed(command: "push", stderr: "No remote named \"\(remote)\".")
    }
    let branch = currentBranch(at: rootURL) ?? "main"
    if hasUpstream(at: rootURL, branch: branch) {
      _ = try run(in: rootURL, arguments: ["push", remote, branch])
    } else {
      _ = try run(in: rootURL, arguments: ["push", "-u", remote, branch])
    }
  }

  static func fetch(at rootURL: URL, remote: String = "origin") throws {
    guard isInsideWorkTree(at: rootURL) else {
      throw GitCommandError.invalidRepository(rootURL)
    }
    guard remoteURL(at: rootURL, name: remote) != nil else { return }
    _ = try run(in: rootURL, arguments: ["fetch", remote])
  }

  static func remoteSyncState(at rootURL: URL, remote: String = "origin") -> GitRemoteSyncState {
    guard remoteURL(at: rootURL, name: remote) != nil else { return .noRemote }
    guard hasCommits(at: rootURL) else { return .noLocalCommits }
    let branch = currentBranch(at: rootURL) ?? "main"
    guard hasUpstream(at: rootURL, branch: branch) else { return .noUpstream }

    let ref = "\(remote)/\(branch)"
    guard
      let output = try? run(
        in: rootURL,
        arguments: ["rev-list", "--left-right", "--count", "HEAD...\(ref)"]
      )
    else {
      return .upToDate
    }

    let parts = output.split(separator: "\t").compactMap { Int($0) }
    guard parts.count == 2 else { return .upToDate }
    let ahead = parts[0]
    let behind = parts[1]
    if ahead == 0 && behind == 0 { return .upToDate }
    if ahead == 0 { return .teamHasUpdates(behind: behind) }
    if behind == 0 { return .youHaveUpdatesToShare(ahead: ahead) }
    return .bothChanged(localAhead: ahead, teamBehind: behind)
  }

  static func listTrackedFiles(at rootURL: URL, revision: String, under prefix: String) -> [String] {
    guard isInsideWorkTree(at: rootURL) else { return [] }
    let trimmed = prefix.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard
      let output = try? run(
        in: rootURL,
        arguments: ["ls-tree", "-r", "--name-only", revision, trimmed]
      )
    else {
      return []
    }
    return output.split(separator: "\n").map(String.init).filter { !$0.isEmpty }
  }

  static func fileContents(
    at rootURL: URL,
    revision: String,
    path: String
  ) -> Data? {
    guard let text = try? run(in: rootURL, arguments: ["show", "\(revision):\(path)"]) else {
      return nil
    }
    return text.data(using: .utf8)
  }

  static func resetHardToRemote(at rootURL: URL, remote: String = "origin") throws {
    guard isInsideWorkTree(at: rootURL) else {
      throw GitCommandError.invalidRepository(rootURL)
    }
    let branch = currentBranch(at: rootURL) ?? "main"
    try fetch(at: rootURL, remote: remote)
    _ = try run(in: rootURL, arguments: ["reset", "--hard", "\(remote)/\(branch)"])
  }

  static func forcePushWithLease(at rootURL: URL, remote: String = "origin") throws {
    guard isInsideWorkTree(at: rootURL) else {
      throw GitCommandError.invalidRepository(rootURL)
    }
    guard hasCommits(at: rootURL) else {
      throw GitCommandError.noCommitsYet
    }
    let branch = currentBranch(at: rootURL) ?? "main"
    _ = try run(in: rootURL, arguments: ["push", "--force-with-lease", remote, branch])
  }

  static func pull(at rootURL: URL, remote: String = "origin") throws {
    guard isInsideWorkTree(at: rootURL) else {
      throw GitCommandError.invalidRepository(rootURL)
    }
    guard hasCommits(at: rootURL) else {
      throw GitCommandError.noCommitsYet
    }
    guard remoteURL(at: rootURL, name: remote) != nil else {
      throw GitCommandError.failed(command: "pull", stderr: "No remote named \"\(remote)\".")
    }
    let branch = currentBranch(at: rootURL) ?? "main"
    _ = try run(in: rootURL, arguments: ["pull", "--ff-only", remote, branch])
  }

  static func pullRebase(at rootURL: URL, remote: String = "origin") throws {
    guard isInsideWorkTree(at: rootURL) else {
      throw GitCommandError.invalidRepository(rootURL)
    }
    guard hasCommits(at: rootURL) else {
      throw GitCommandError.noCommitsYet
    }
    guard remoteURL(at: rootURL, name: remote) != nil else {
      throw GitCommandError.failed(command: "pull", stderr: "No remote named \"\(remote)\".")
    }
    let branch = currentBranch(at: rootURL) ?? "main"
    _ = try run(in: rootURL, arguments: ["pull", "--rebase", remote, branch])
  }

  static func repositoryStatus(rootURL: URL) -> GitRepositoryStatus {
    let isRepo = isInsideWorkTree(at: rootURL)
    let committed = isRepo ? hasCommits(at: rootURL) : false
    let branch = isRepo ? currentBranch(at: rootURL) : nil
    let changes = isRepo ? changedFileCount(at: rootURL) : 0
    let origin = isRepo ? remoteURL(at: rootURL) : nil
    return GitRepositoryStatus(
      rootURL: rootURL,
      isGitRepository: isRepo,
      branch: branch,
      isDirty: changes > 0,
      changedFileCount: changes,
      identity: MimikAuthorPreferences.storedIdentity,
      remoteOriginURL: origin,
      hasCommits: committed
    )
  }

  @discardableResult
  private static func run(in directory: URL?, arguments: [String]) throws -> String {
    guard let gitExecutableURL else {
      throw GitCommandError.gitNotAvailable
    }

    let process = Process()
    process.executableURL = gitExecutableURL
    process.arguments = arguments
    if let directory {
      process.currentDirectoryURL = directory
    }
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    process.environment = env

    let stdout = Pipe()
    let stderr = Pipe()
    process.standardOutput = stdout
    process.standardError = stderr

    do {
      try process.run()
    } catch {
      throw GitCommandError.gitNotAvailable
    }

    process.waitUntilExit()

    let outData = stdout.fileHandleForReading.readDataToEndOfFile()
    let errData = stderr.fileHandleForReading.readDataToEndOfFile()
    let out = String(data: outData, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let err = String(data: errData, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

    guard process.terminationStatus == 0 else {
      if err.contains("cannot be used within an App sandbox") {
        throw GitCommandError.sandboxBlocked
      }
      if err.contains("nothing to commit") {
        throw GitCommandError.nothingToCommit
      }
      if err.contains("CONFLICT")
        || err.contains("could not apply")
        || err.contains("Merge conflict")
        || err.contains("fix conflicts")
      {
        throw GitCommandError.rebaseConflict(stderr: err)
      }
      throw GitCommandError.failed(command: arguments.joined(separator: " "), stderr: err)
    }
    return out
  }
}