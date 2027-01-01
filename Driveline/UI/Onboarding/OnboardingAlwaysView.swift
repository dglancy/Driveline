//
//  OnboardingAlwaysView.swift
//  Driveline
//
//  Created by Damien Glancy on 17/06/2026.
//

import CoreLocation
import SwiftUI

struct OnboardingAlwaysView: View {

  // MARK: - Properties

  @Environment(LocationService.self) private var locationService
  @State private var hasRequestedAlways = false
  let onNext: () -> Void
  let onDismiss: () -> Void

  // MARK: - Computed Properties

  private var isGranted: Bool {
    locationService.authorizationStatus == .authorizedAlways
  }

  private var isDenied: Bool {
    locationService.authorizationStatus == .denied
    || locationService.authorizationStatus == .restricted
    || (hasRequestedAlways && !isGranted)
  }

  // MARK: - Body

  var body: some View {
    OnboardingPage(
      symbol: "infinity",
      iconFont: .system(size: 44, weight: .medium),
      title: OnboardingPresenter.alwaysTitle,
      message: OnboardingPresenter.alwaysBody1,
      instruction: isDenied ? nil : Text("On the next screen, choose **Change to Always Allow**. This is what lets a trip record start the moment you get in the car."),
      grantedLabel: isGranted ? OnboardingPresenter.alwaysGrantedLabel : nil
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
        symbol: "checkmark",
        title: OnboardingPresenter.alwaysRow1Title,
        detail: OnboardingPresenter.alwaysRow1Body
      )
      OnboardingInfoRow(
        symbol: "mappin.and.ellipse",
        title: OnboardingPresenter.alwaysRow2Title,
        detail: OnboardingPresenter.alwaysRow2Body
      )
    }
  }

  @ViewBuilder
  private var footer: some View {
    if isDenied {
      OnboardingSettingsFooter(message: OnboardingPresenter.alwaysDeniedBody, onDismiss: onDismiss)
    } else {
      OnboardingPrimaryButton(
        title: isGranted ? OnboardingPresenter.continueAction : OnboardingPresenter.enableBackgroundLocation,
        action: isGranted ? onNext : {
          hasRequestedAlways = true
          locationService.requestAlwaysAuthorization()
        }
      )
    }
  }
}
