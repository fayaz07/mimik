//
//  WorkspaceDetailSideRoutes.swift
//  Mimik
//
//  Created by Fayaz Mohammad on 13/10/25.
//

enum WorkspaceDetailRoute: Hashable {
  case dashboard
  case apps
  case variables
  case languages
  case translations
  case versionControl
  case users
  case settings
}

extension WorkspaceDetailRoute {
  /// When `false`, the route stays wired in the detail `switch` but is omitted from the sidebar.
  var showsInSidebar: Bool {
    switch self {
    case .variables, .users:
      return false
    default:
      return true
    }
  }

  func title() -> String {
    switch self {
      case .dashboard:
        return "Dashboard"
      case .apps:
        return "Apps"
      case .variables:
        return "Variables"
      case .languages:
        return "Languages"
      case .translations:
        return "Translations"
      case .versionControl:
        return "Version Control"
      case .users:
        return "Users"
      case .settings:
        return "Settings"
    }
  }
  
  func iconName() -> String {
    switch self {
      case .dashboard:
        return "house"
      case .apps:
        return "apps.iphone"
      case .variables:
        return "text.bubble"
      case .languages:
        return "globe"
      case .translations:
        return "translate"
      case .versionControl:
        return "arrow.triangle.branch"
      case .users:
        return "person.2"
      case .settings:
        return "gearshape"
    }
  }
}
