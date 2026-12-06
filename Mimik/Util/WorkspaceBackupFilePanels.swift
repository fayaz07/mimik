//
//  WorkspaceBackupFilePanels.swift
//  Mimik
//

import AppKit
import UniformTypeIdentifiers

enum WorkspaceBackupFilePanels {
  static func pickImportURL(completion: @escaping (URL?) -> Void) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    panel.canCreateDirectories = false
    panel.title = "Import Workspace"
    panel.prompt = "Import"
    panel.allowedContentTypes = allowedImportTypes()

    panel.begin { response in
      completion(response == .OK ? panel.url : nil)
    }
  }

  static func saveExport(
    json: String,
    suggestedFilename: String,
    completion: @escaping (Result<Void, Error>) -> Void
  ) {
    let panel = NSSavePanel()
    panel.title = "Export Workspace"
    panel.prompt = "Export"
    panel.nameFieldStringValue = suggestedFilename
    panel.canCreateDirectories = true
    panel.isExtensionHidden = false
    panel.allowedContentTypes = allowedImportTypes()

    panel.begin { response in
      guard response == .OK, let url = panel.url else { return }
      do {
        try json.write(to: url, atomically: true, encoding: .utf8)
        completion(.success(()))
      } catch {
        completion(.failure(error))
      }
    }
  }

  private static func allowedImportTypes() -> [UTType] {
    var types: [UTType] = [.json]
    if let mimikType = UTType(filenameExtension: MimikWorkspaceExportSchema.preferredFilenameExtension) {
      types.append(mimikType)
    }
    return types
  }
}