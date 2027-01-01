//
//  OnboardingAutomationDetailView.swift
//  Driveline
//
//  Created by Damien Glancy on 18/06/2026.
//

import SwiftUI

struct OnboardingAutomationDetailView: View {

  // MARK: - Types

  enum Kind { case start, finish }

  // MARK: - Properties

  let kind: Kind
  var finishTitle: String?
  let onNext: () -> Void

  @Environment(\.openURL) private var openURL

  // MARK: - Computed Properties

  private var isStart: Bool { kind == .start }
  private var heroSymbol: String { isStart ? "play.fill" : "stop.fill" }

  private var title: String {
    isStart ? OnboardingPresenter.automationStartTitle : OnboardingPresenter.automationFinishTitle
  }

  private var body1: String {
    isStart ? OnboardingPresenter.automationStartBody : OnboardingPresenter.automationFinishBody
  }
  
  private var steps: [String] {
    isStart
      ? [
        OnboardingPresenter.automationStartStep1,
        OnboardingPresenter.automationStartStep2,
        OnboardingPresenter.automationStartStep3,
        OnboardingPresenter.automationStartStep4,
        OnboardingPresenter.automationStartStep5,
        OnboardingPresenter.automationStartStep6,
        OnboardingPresenter.automationStartStep7
      ]
      : [
        OnboardingPresenter.automationFinishStep1,
        OnboardingPresenter.automationFinishStep2,
        OnboardingPresenter.automationFinishStep3,
        OnboardingPresenter.automationFinishStep4,
        OnboardingPresenter.automationFinishStep5,
        OnboardingPresenter.automationFinishStep6,
        OnboardingPresenter.automationFinishStep7
      ]
  }
  
  private var primaryLabel: String {
    isStart ? OnboardingPresenter.continueAction : (finishTitle ?? OnboardingPresenter.startUsingDriveline)
  }

  // MARK: - Body

  var body: some View {
    OnboardingPage(
      symbol: heroSymbol,
      title: title,
      message: body1
    ) {
      stepsList
    } footer: {
      footer
    }
  }

  // MARK: - Private Views

  private var stepsList: some View {
    VStack(alignment: .leading, spacing: 14) {
      ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
        OnboardingStepRow(number: index + 1, text: step)
      }
    }
  }

  private var footer: some View {
    VStack(spacing: 12) {
      Button(OnboardingPresenter.openShortcuts) {
        if let url = URL(string: "shortcuts://") {
          openURL(url)
        }
      }
      .buttonStyle(.bordered)
      .controlSize(.extraLarge)
      .clipShape(RoundedRectangle(cornerRadius: 15))
      .frame(maxWidth: .infinity)

      OnboardingPrimaryButton(title: primaryLabel, action: onNext)
    }
  }
}

// MARK: - Step Row

private struct OnboardingStepRow: View {

  // MARK: - Properties

  let number: Int
  let text: String

  // MARK: - Body

  var body: some View {
    HStack(alignment: .top, spacing: 14) {
      Text("\(number)")
        .font(.footnote.weight(.bold))
        .foregroundStyle(.white)
        .frame(width: 24, height: 24)
        .background(Color.accentColor, in: Circle())
        .accessibilityHidden(true)
      Text(.init(text))
        .font(.body)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
