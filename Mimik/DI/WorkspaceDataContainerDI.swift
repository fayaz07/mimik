//
//  WorkspaceDataContainerDI.swift
//  Mimik
//
//  Created by Fayaz Mohammad on 24/11/25.
//

import Factory
import CoreData

extension Container {
  var workspaceLocalSource: Factory<WorkspaceLocalDataSource> {
    self { WorkspaceLocalDataSource(context: self.managedObjectContext()) }
  }
  
  var workspaceRepository: Factory<WorkspaceRepository> {
    self {
      WorkspaceRepositoryImpl(
        localSource: self.workspaceLocalSource(),
        langRepo: self.langRepo(),
      )
    }
  }
  
  var createUsecase: Factory<CreateWorkspaceUsecase> {
    self { CreateWorkspaceUsecase(repo: self.workspaceRepository()) }
  }
  
  var getUsecase: Factory<GetWorkspaceUsecase> {
    self { GetWorkspaceUsecase(repo: self.workspaceRepository()) }
  }

  var workspaceDashboardStatsUsecase: Factory<WorkspaceDashboardStatsUsecase> {
    self {
      WorkspaceDashboardStatsUsecase(
        translationRepo: self.trslnRepo(),
        listAppsUsecase: self.listWorkspaceAppsUsecase(),
        langUsecase: self.addLangUsecase(),
        getWorkspaceUsecase: self.getUsecase()
      )
    }
  }
  
  var switchDefLangUsecase: Factory<SwitchDefaultLanguageUsecase> {
    self { SwitchDefaultLanguageUsecase(repo: self.workspaceRepository()) }
  }

  var workspaceSnapshotLocalSource: Factory<WorkspaceSnapshotLocalDataSource> {
    self { WorkspaceSnapshotLocalDataSource(context: self.managedObjectContext()) }
  }

  var workspaceSnapshotRepository: Factory<WorkspaceSnapshotRepository> {
    self {
      WorkspaceSnapshotRepositoryImpl(localSource: self.workspaceSnapshotLocalSource())
    }
  }

  var exportWorkspaceUsecase: Factory<ExportWorkspaceUsecase> {
    self {
      ExportWorkspaceUsecase(
        workspaceRepository: self.workspaceRepository(),
        appsRepository: self.appsRepository(),
        languagesRepository: self.workspaceLangRepo(),
        translationRepository: self.trslnRepo()
      )
    }
  }

  var workspaceVcsUsecase: Factory<WorkspaceVcsUsecase> {
    self {
      WorkspaceVcsUsecase(
        workspaceRepository: self.workspaceRepository(),
        exportUsecase: self.exportWorkspaceUsecase(),
        snapshotRepository: self.workspaceSnapshotRepository()
      )
    }
  }

  var importWorkspaceUsecase: Factory<ImportWorkspaceUsecase> {
    self {
      ImportWorkspaceUsecase(
        workspaceRepository: self.workspaceRepository(),
        snapshotRepository: self.workspaceSnapshotRepository()
      )
    }
  }
}
