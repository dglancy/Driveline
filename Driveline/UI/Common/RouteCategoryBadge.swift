//
//  RouteCategoryBadge.swift
//  Driveline
//
//  Created by Damien Glancy on 30/12/2026.
//

import SwiftUI

struct RouteCategoryBadge: View {
  let label: String

  var body: some View {
    Text(label)
      .font(.caption.weight(.semibold))
      .foregroundStyle(.primary)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(.tint.opacity(0.14), in: Capsule())
  }
}
