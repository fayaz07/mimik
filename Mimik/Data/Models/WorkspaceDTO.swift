//
//  WorkspaceDTO.swift
//  Mimik
//
//  Created by Fayaz Mohammad on 16/10/25.
//

import Foundation

struct WorkspaceDTO: Identifiable, Sendable, Hashable {
  let id: UUID
  let name: String
  let desc: String
  let defLang: String
  let createdAt: Date
  let updatedAt: Date
  let lastAccessed: Date
  /// Absolute path to the on-disk project folder used for Git (if configured).
  let vcsRootPath: String?
  /// Last `contentHash` written to the Git repo (skips redundant exports when unchanged).
  let vcsLastCommittedContentHash: String?
}

extension WorkspaceEntity {
  func toDTO() -> WorkspaceDTO {
    WorkspaceDTO(
      id: id!,
      name: name!,
      desc: desc!,
      defLang: defLang ?? "",
      createdAt: createdAt!,
      updatedAt: updatedAt ?? createdAt!,
      lastAccessed: lastAccessed!,
      vcsRootPath: vcsRootPath,
      vcsLastCommittedContentHash: vcsLastCommittedContentHash
    )
  }
}
