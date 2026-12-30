//
//  SelectionToolbar.swift
//  Driveline
//
//  Created by Damien Glancy on 01/06/2026.
//

import SwiftUI

struct SelectionToolbar: View {

  // MARK: - Properties

  let selectionCount: Int
  let selectionCountText: String
  let onMerge: () -> Void
  var hasMixedActivityTypes = false
  let onDuplicate: () -> Void
  let onDelete: () -> Void

  // MARK: - Body

  var body: some View {
    HStack {
      Text(selectionCountText)
        .font(.footnote)
        .foregroundStyle(.secondary)

      Spacer()

      Menu {
        Button(action: onMerge) {
          Label(String(localized: "Merge", comment: "Merge selected drives button"), systemImage: Icons.Merging.merge)
        }
        .disabled(selectionCount != 2 || hasMixedActivityTypes)

        Button(action: onDuplicate) {
          Label(String(localized: "Duplicate", comment: "Duplicate selected drives menu action"), systemImage: "plus.square.on.square")
        }

        Button(role: .destructive, action: onDelete) {
          Label(String(localized: "Delete", comment: "Delete selected drives button"), systemImage: "trash")
        }
      } label: {
        Label(String(localized: "Actions", comment: "Menu for actions on selected drives"), systemImage: "ellipsis.circle")
          .font(.body.weight(.medium))
      }
      .disabled(selectionCount == 0)
    }
    .padding(.horizontal, 18)
    .padding(.vertical, 10)
    .background(.regularMaterial)
    .overlay(alignment: .top) {
      Divider()
    }
  }
}
