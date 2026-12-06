//
//  AddedLanguages.swift
//  Mimik
//
//  Created by Fayaz Mohammad on 26/11/25.
//

import SwiftUI
import CoreData
import Flow

private let _columns : [GridItem] = [
  GridItem(.fixed(30), alignment: .trailing),
  GridItem(.fixed(50), alignment: .leading),
  GridItem(.flexible(minimum: 100), alignment: .leading),
  GridItem(.flexible(minimum: 40), alignment: .leading),
  GridItem(.flexible(minimum: 40), alignment: .leading),
  GridItem(.flexible(minimum: 160), alignment: .center)
]

struct AddedLanguages: View {
  let data: [String: WSLangDTO]
  let defLang: String
  let onToggleActiveStatus: (UUID) -> Void
  let onSwitchDefault: (String) -> Void
  
  var body: some View {
    let list = Array(data.values)
    
    if list.isEmpty {
      VStack {
        Text("No languages added yet. Start by adding a language!")
      }
    } else {
      VStack(spacing: 0) {
        // Header
        LazyVGrid(columns: _columns, spacing: 0) {
          Text("#").bold().padding(.vertical, 5)
          Text("Code").bold().padding(.vertical, 5)
          Text("Name").bold().padding(.vertical, 5)
          Text("Direction").bold().padding(.vertical, 5)
          Text("Author").bold().padding(.vertical, 5)
          Text("Actions")
            .bold()
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 5)
        }
        Divider()
        
        // Rows
        ForEach(0..<list.count, id: \.self) { index in
          langRow(index: index, item: list[index])
        }
      }
      .padding()
    }
  }

  func langRow(index: Int, item: WSLangDTO) -> some View {
    let isDefault = item.code == defLang
    
    return LazyVGrid(columns: _columns, spacing: 0) {
      Text("\(index + 1)").padding(.vertical, 5)
      Text(item.code).padding(.vertical, 5)
      HStack {
        Text(item.name).padding(.vertical, 5)
        if isDefault {
          Text("Default")
            .font(.caption)
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.green)
            .clipShape(Capsule())
        }
      }
      Text(item.rtl ? "Right to Left" : "Left to Right")
        .padding(.vertical, 5)
      Text(ParseAuthorDTO(from: item.author).name)
        .padding(.vertical, 5)
      
      if !isDefault {
        HFlow(
          horizontalAlignment: .center,
          verticalAlignment: .center,
          horizontalSpacing: 8,
          verticalSpacing: 8
        ) {
          Button(item.active ? "Disable" : "Enable") {
            onToggleActiveStatus(item.id)
          }
          .buttonStyle(.bordered)
          .tint(item.active ? .red : .green)

          Button("Set as Default") {
            onSwitchDefault(item.code)
          }
          .buttonStyle(.bordered)
          .tint(.blue)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 5)
      } else {
        Color.clear
          .frame(maxWidth: .infinity, minHeight: 1)
          .padding(.vertical, 5)
      }
    }
    .background(index.isMultiple(of: 2)
                ? Color.white
                : Color.gray.opacity(0.06))
  }
}
