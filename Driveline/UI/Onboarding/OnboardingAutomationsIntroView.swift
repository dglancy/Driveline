//
//  OnboardingAutomationsIntroView.swift
//  Driveline
//
//  Created by Damien Glancy on 18/06/2026.
//

import SwiftUI

struct OnboardingAutomationsIntroView: View {

  // MARK: - Properties

  let onNext: () -> Void

  // MARK: - Body

  var body: some View {
    OnboardingPage(
      symbol: "gearshape.2.fill",
      title: OnboardingPresenter.automationsIntroTitle,
      message: OnboardingPresenter.automationsIntroBody
    ) {
      infoRows
    } footer: {
      footer
    }
  }

  // MARK: - Private Views

  private var infoRows: some View {
    VStack(alignment: .leading, spacing: 18) {
      OnboardingInfoRow(
        symbol: "point.3.filled.connected.trianglepath.dotted",
        title: OnboardingPresenter.automationsIntroRow1Title,
        detail: OnboardingPresenter.automationsIntroRow1Body
      )
      OnboardingInfoRow(
        symbol: "bolt.slash.fill",
        title: OnboardingPresenter.automationsIntroRow2Title,
        detail: OnboardingPresenter.automationsIntroRow2Body
      )
    }
  }

  private var footer: some View {
    OnboardingPrimaryButton(title: OnboardingPresenter.setUpAutomations, action: onNext)
  }
}
