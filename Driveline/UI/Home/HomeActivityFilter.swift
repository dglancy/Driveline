//
//  HomeActivityFilter.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

import SwiftUI

enum HomeActivityFilter: CaseIterable {
  case all
  case drives
  case walks

  var title: LocalizedStringResource {
    switch self {
    case .all: "All"
    case .drives: "Drives"
    case .walks: "Walks"
    }
  }

  var emptyTitle: LocalizedStringResource {
    switch self {
    case .all: "No Recordings"
    case .drives: "No Drives"
    case .walks: "No Walks"
    }
  }

  var emptyMessage: LocalizedStringResource {
    switch self {
    case .all: "Your recorded drives and walks will appear here."
    case .drives: "Your recorded drives will appear here."
    case .walks: "Your recorded walks will appear here."
    }
  }

  func includes(isWalk: Bool) -> Bool {
    switch self {
    case .all: true
    case .drives: !isWalk
    case .walks: isWalk
    }
  }
}

struct HomeActivityPicker: View {
  @Binding var selection: HomeActivityFilter

  var body: some View {
    Picker("Activity Type", selection: $selection) {
      ForEach(HomeActivityFilter.allCases, id: \.self) { filter in
        Text(filter.title).tag(filter)
      }
    }
    .pickerStyle(.segmented)
    .padding(.horizontal)
    .padding(.vertical, 8)
  }
}

struct RecordMenuActions: View {
  let onRecord: (Bool) -> Void

  var body: some View {
    Button("Start Drive", systemImage: "car") { onRecord(false) }
    Button("Start Walk", systemImage: "figure.walk") { onRecord(true) }
  }
}
