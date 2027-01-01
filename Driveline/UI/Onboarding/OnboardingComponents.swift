//
//  OnboardingComponents.swift
//  Driveline
//
//  Created by Damien Glancy on 20/06/2026.
//

import SwiftUI

struct OnboardingPrimaryButton: View {

  // MARK: - Properties

  let title: String
  let action: () -> Void

  // MARK: - Body

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.body.weight(.semibold))
        .frame(maxWidth: .infinity)
    }
    .buttonStyle(.borderedProminent)
    .controlSize(.extraLarge)
    .clipShape(RoundedRectangle(cornerRadius: 15))
  }
}

struct OnboardingInfoRow: View {

  // MARK: - Properties

  let symbol: String
  let title: String
  let detail: String

  // MARK: - Body

  var body: some View {
    HStack(alignment: .top, spacing: 15) {
      Image(systemName: symbol)
        .font(.title2)
        .foregroundStyle(.tint)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(title)
          .font(.callout.weight(.semibold))
        Text(detail)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }
}

struct OnboardingGrantedPill: View {

  // MARK: - Properties

  let label: String

  // MARK: - Body

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "checkmark.circle.fill")
        .foregroundStyle(.white, .green)
        .font(.system(size: 22))
        .accessibilityHidden(true)
      Text(label)
        .font(.subheadline.weight(.semibold))
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 13)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 13))
    .accessibilityLabel(label)
  }
}

struct OnboardingPage<Content: View, Footer: View>: View {

  // MARK: - Properties

  let symbol: String
  var iconFont: Font = .system(size: 42, weight: .medium)
  let title: String
  let message: String
  var instruction: Text?
  var grantedLabel: String?
  @ViewBuilder let content: Content
  @ViewBuilder let footer: Footer

  // MARK: - Body

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 26) {
          ZStack {
            RoundedRectangle(cornerRadius: 28)
              .fill(Color.accentColor)
              .frame(width: 96, height: 96)
              .shadow(color: .accentColor.opacity(0.36), radius: 15, y: 8)
            Image(systemName: symbol)
              .font(iconFont)
              .foregroundStyle(.white)
              .accessibilityHidden(true)
          }
          VStack(alignment: .leading, spacing: 14) {
            Text(title)
              .font(.system(size: 28, weight: .bold))
              .tracking(-0.5)
              .fixedSize(horizontal: false, vertical: true)
            Group {
              Text(message)
              instruction
            }
            .font(.body)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
          }
          content
          if let grantedLabel {
            OnboardingGrantedPill(label: grantedLabel)
              .transition(.opacity.combined(with: .move(edge: .top)))
          }
        }
        .padding(28)
        .animation(.easeInOut(duration: 0.3), value: grantedLabel != nil)
      }
      footer
        .padding(.horizontal, 28)
        .padding(.bottom, 40)
    }
  }
}

struct OnboardingSettingsFooter: View {

  // MARK: - Properties

  @Environment(\.openURL) private var openURL
  let message: String
  let onDismiss: () -> Void

  // MARK: - Body

  var body: some View {
    VStack(spacing: 12) {
      Text(message)
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
      OnboardingPrimaryButton(title: OnboardingPresenter.openSettingsAction) {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          openURL(url)
        }
      }
      Button(OnboardingPresenter.closeAction, action: onDismiss)
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
  }
}
