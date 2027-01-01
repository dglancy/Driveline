//
//  OnboardingLocationView.swift
//  Driveline
//
//  Created by Damien Glancy on 17/06/2026.
//

import CoreLocation
import SwiftUI

struct OnboardingLocationView: View {

  // MARK: - Properties

  @Environment(LocationService.self) private var locationService
  let onNext: () -> Void
  let onDismiss: () -> Void

  // MARK: - Computed Properties

  private var isGranted: Bool {
    locationService.authorizationStatus == .authorizedWhenInUse
    || locationService.authorizationStatus == .authorizedAlways
  }

  private var isDenied: Bool {
    locationService.authorizationStatus == .denied
    || locationService.authorizationStatus == .restricted
  }

  // MARK: - Body

  var body: some View {
    OnboardingPage(
      symbol: "mappin.and.ellipse",
      iconFont: .system(size: 48),
      title: OnboardingPresenter.locationTitle,
      message: OnboardingPresenter.locationBody1,
      instruction: isDenied ? nil : Text("On the next screen, choose **Allow While Using App** to continue."),
      grantedLabel: isGranted ? OnboardingPresenter.locationGrantedLabel : nil
    ) {
      EmptyView()
    } footer: {
      footer
    }
  }

  // MARK: - Private Views

  @ViewBuilder
  private var footer: some View {
    if isDenied {
      OnboardingSettingsFooter(message: OnboardingPresenter.locationDeniedBody, onDismiss: onDismiss)
    } else {
      OnboardingPrimaryButton(
        title: isGranted ? OnboardingPresenter.continueAction : OnboardingPresenter.allowLocationAccess,
        action: isGranted ? onNext : { locationService.requestWhenInUseAuthorization() }
      )
    }
  }
}
