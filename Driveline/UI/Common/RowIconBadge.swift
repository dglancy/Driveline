//
//  RowIconBadge.swift
//  Driveline
//
//  Created by Damien Glancy on 01/01/2027.
//

import SwiftUI

struct RowIconBadge: View {

  // MARK: - Properties

  let systemName: String

  static func fuelStop(for kind: FuelKind?) -> Self {
    Self(systemName: kind == .electricity ? "ev.charging.plug.fill" : "fuelpump.fill")
  }

  // MARK: - Body

  var body: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 11)
        .fill(.tint.opacity(0.14))
        .frame(width: 38, height: 38)
      Image(systemName: systemName)
        .font(.title3)
        .foregroundStyle(.tint)
        .dynamicTypeSize(.xSmall ... .large)
    }
    .accessibilityHidden(true)
  }
}
