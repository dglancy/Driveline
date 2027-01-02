![Driveline](hero.png)

# Driveline

[![Build & Test](https://github.com/dglancy/Driveline/actions/workflows/ios.yml/badge.svg)](https://github.com/dglancy/Driveline/actions/workflows/ios.yml)

Driveline is an iOS app for recording drives and walks, exporting routes as GPX files, maps, or videos, and keeping a fuel log. Start and finish drives automatically with Shortcuts or from your car’s CarPlay display.

## Background

Driveline grew out of a personal need. I run [Targa Trips](https://www.targatrips.com), a travel blog about driving a Porsche 911 Targa across Europe. Every post benefits from a clear, accurate route map — and the tools I tried either did too much, locked exports behind subscriptions, or produced maps that looked nothing like what I wanted. Driveline is what I built instead: a focused recorder that gets out of the way during the drive and produces clean GPX files and map images I can drop straight into a post.

## What it does

### Main features

- **Automatic recording** via Apple Shortcuts and App Intents. Set up start and finish actions for Bluetooth or CarPlay connection automations, and Driveline records in the background.
- **Native CarPlay interface** lets you start and end a drive from the car display and see live distance, driving time, average and top speed, elevation, and GPS accuracy while recording. Location points identify whether they came from the phone or a CarPlay accessory.
- **Manual walk recording** from the Home record menu. Choose **Start Walk**, then tap **Finish Walk** in the app or on the Live Activity.
- **Route list** showing drives and walks grouped by date, with start and end place names, distance, and duration at a glance. Use **All**, **Drives**, or **Walks** on Home or in the iPhone Duo list panel. Search queries apply within the selected filter.
- **Route map** that plots the full drive with pinch-to-zoom once a route is finished.
- **GPX export** with timestamped track points for mapping tools such as Strava and Komoot or for geotagging photos with ExifTool. Driveline includes the route category in the track’s `<drv:category>` extension.
- **PNG export** that renders a clean map snapshot with the route drawn on it, suitable for sharing.
- **MP4 video export** animates the journey across an Apple Maps snapshot at 24 fps. Its distance-based cinematic timeline trims stationary time at the beginning and end, compresses stops, and scales longer journeys without imposing a fixed duration cap.
- **Fuel log** for tracking fill-ups and electric charging stops, including quantity, unit price, and odometer readings. Log in the local currency, view costs in your home currency when an exchange rate is available, and export selected stops as CSV.

### Secondary features

- **Fuel pump photo scanning** uses Vision, a seven-segment digit reader and arithmetic checks to suggest fill-up details. Apple Intelligence provides an optional on-device fallback. Add a photo in the fuel log or share one from Photos to Driveline.
- **Vehicle odometer readings** at the start and end of drives and at fuel stops with a compatible Bluetooth Low Energy OBD-II adapter and a vehicle that reports its odometer over OBD-II.
- **Minimal recording screen** showing elapsed time. There is no live map during recording; see below for why.
- **Live Activity** on the Lock Screen and Dynamic Island showing elapsed time during a drive or walk.
- **Lock Screen controls** let you finish the current drive or walk directly from its Live Activity.
- **Merge routes** to join two drives or two walks end-to-end. Both recordings must be the same activity type.
- **Automatic same-day merging** can combine finished drives and finished walks into separate routes. When recent-drive continuation is enabled, merging waits through the grace period.
- **Duplicate drives** from a finished drive’s detail screen with **Duplicate Drive**, or choose **More → Select Drives**, select one or more drives, and choose **Actions → Duplicate**.
- **Shared Bin** holds deleted routes and fuel stops. Open **More → Bin**, select the items you want back, and tap **Restore**. **Empty Bin** permanently removes everything in the Bin after confirmation.
- **Weather at departure and arrival** fetched via WeatherKit and shown on the drive detail screen, including condition, temperature, and a weather symbol. Apple Weather attribution is displayed as required.
- **Spotlight search** indexes finished drives outside the Bin so you can find them by name, start location, or end location directly from the iOS home screen. Tapping a result opens straight to that drive's detail view.
- **Shortcuts export action** returns the latest finished recording outside the Bin as a GPX file for saving, sharing, or passing into another automation.
- **Adaptive layouts** support compact and wide windows, including split-screen use and foldable iPhone Duo configurations.
- **Localized** into US English, British English (also used in Australia and Ireland), French, German, Dutch, and Polish.

## Recording a walk

1. Open the **Record** menu on Home and choose **Start Walk**. If the **Walks** filter shows an empty list, its **Record** button starts a walk directly.
2. Tap **Finish Walk** in the app or on the Live Activity.
3. Open the finished walk and export its GPX track. To geotag photos from a camera without GPS, use the track with ExifTool and make sure the camera timestamps align with the phone's clock.

The detail screen shows `--` for average speed and omits Top Speed.

## Logging a fuel stop

1. Tap **Fuel Log** (the fuel pump icon) in the Home toolbar, then tap **Log Fuel Stop** (+). During a drive, tap **Add Fuel Stop** on the recording screen. To log from an existing pump photo, share it from Photos and choose **Driveline**.
2. Enter the details or review the values read from the pump photo. For an EV charging stop, choose **Electricity** and enter the energy in kWh and the price per kWh. Check the quantity, unit price, total, and currency before saving.
3. Tap **Save**. If you saved from the share sheet, open Driveline to import the stop into the fuel log.

In iOS Settings, open **Apps → Driveline** to set **Home Currency**. For petrol stops, use **Preferred Octane Rating Methods** to show RON grades, AKI grades, or both in the octane picker. Use **Default Octane** to set the initial grade for new petrol stops.

To export entries, tap **Select Fuel Stops** in the Fuel Log, select the entries you want or tap **Select All**, then tap **Share**. When the selection includes a charging stop, the CSV includes a **Unit** column to distinguish `kWh` from `L`.

To check whether your vehicle supplies odometer readings, open **More → OBD-II Adaptor**, connect your adapter, and tap **Read Odometer**.

### How pump photo scanning works

The fuel log and the Photos share extension use the same scanner. You can scan a photo without Apple Intelligence.

1. **Prepare the photo.** Image I/O reads the original capture time and GPS coordinates when available, applies the image orientation and scales the longest edge to at most 2,400 pixels. Driveline saves a JPEG attachment without copying the original EXIF or GPS tags. The fuel stop can store the date and location separately.
2. **Locate the sale.** Vision recognizes text and its position. Driveline looks for the sale total, volume and unit price using nearby labels and display layout. It can retry smaller regions when a distant display is hard to read.
3. **Check the digits.** The scanner handles decimal commas, missing separators and prices in cents or pence. If the numbers disagree, it can detect LCD panels, check individual digit segments against the local background, or retry recognition at a different resolution. On pumps showing several grades, the price must fit the quantity and sale total. The scanner uses decimal arithmetic and allows for rounding.
4. **Use Apple Intelligence when needed.** If the scanner cannot verify a reading and the on-device system model is available, Driveline uses Apple’s Foundation Models framework to send the resized image, positioned OCR text and any GPS hint to that local model. It asks for structured values and checks the result against the sale total. Driveline does not upload the photo to a remote AI service. Currency lookup, exchange rates and iCloud sync are separate from image recognition.

Check the suggested values before saving, especially when glare obscures a digit or a currency symbol has several meanings. A verified pump total is kept while the quantity and unit price are unchanged. Editing those values recalculates the total. You can enter missing details manually.

The `FuelPhotoTrainingImages` folder contains 19 real pump photos with capture dates and GPS tags removed. `PumpPhotoFixtureTests` checks the quantity, price, total, units and currency without calling the language model. These cases cover several European layouts and lighting conditions. They do not measure accuracy on unseen pumps.

## Philosophy

Driveline is built in the spirit of the [Unix philosophy](https://en.wikipedia.org/wiki/Unix_philosophy): do one thing well, produce output in standard formats, and let other tools take it from there. Doug McIlroy's [original formulation](https://harmful.cat-v.org/cat-v/unix_prog_design.pdf) put it plainly — write programs that do one thing and do it well, and write programs that work together.

Driveline uses standard formats so the routes you record can travel with you to other tools. The GPX files it produces are a lingua franca understood by Strava, Komoot, RideWithGPS, QGIS, and dozens of other tools. The Shortcuts integration means Driveline can sit in the middle of a larger automation: a shortcut can start a recording, hand off the resulting export to a cloud-storage action, notify you, or chain into anything else the Shortcuts app supports. The app does not need to know about any of that; it just needs to do its part cleanly.

Eric S. Raymond's [*The Art of Unix Programming*](http://www.catb.org/~esr/writings/taoup/html/ch01s06.html) describes this as the Rule of Modularity and the Rule of Composition — build simple parts connected by clean interfaces, and design programs to be connected with other programs. Driveline tries to follow both.

## Why no live map during recording?

Driveline is built to run almost entirely in the background. Rendering a live map would require keeping a large coordinate buffer in memory and continuously redrawing the UI, which is not a good trade for a drive that could last several hours. Instead, the app writes GPS points directly to the database as they arrive and renders the full map only after the recording is complete.

## Project structure

```text
Driveline/
├── Driveline.xcodeproj/               Xcode project
├── Driveline/                         Main app target (SwiftUI and SwiftData)
│   ├── AppIntents/                    Shortcuts actions for recording and GPX export
│   ├── AppLifecycle/                  App entry point, bootstrap, environment, logging, and constants
│   ├── Assets.xcassets/               App icons, colors, and widget background
│   ├── Exports/                       Route exports (GPX, PNG, MP4) and fuel log CSV export
│   ├── Extensions/                    Framework type extensions
│   ├── LiveActivity/                  Live Activity attributes shared with the widget extension
│   ├── Models/                        SwiftData models for routes, positions, weather, and fuel stops
│   ├── Resources/                     String catalogs for the app, Shortcuts, and Info.plist
│   ├── Services/                      Recording, route management, fuel logging, and other app services
│   │   └── Sweeps/                    Background place-name, weather, and category updates
│   └── UI/                            Screens, shared views, and presenters
│       ├── CarPlay/                   In-car recording controls and live stats
│       ├── Common/                    Shared views, buttons, map content, and presenters
│       ├── FuelLog/                   Fuel log, fuel stop editor, and pump photo capture
│       ├── FullScreenMap/             Full-screen route map
│       ├── Home/                      Home, route list, and Bin screens
│       ├── MergeRoutes/               Route merge preview
│       ├── Odometer/                  Bluetooth OBD-II adapter setup and diagnostics
│       ├── Onboarding/                Location permissions and automation setup
│       ├── Recording/                 In-progress recording screen
│       ├── RouteDetail/               Route detail and edit screens
│       └── Tips/                      TipKit definitions
├── DriveWidgetExtension/              Lock Screen and Dynamic Island Live Activity
├── FuelPhotoShareExtension/           Share sheet for logging fuel from a pump photo
├── FuelPhotoCommon/                   Pump photo scanning and fuel entry fields shared by the app and share extension
├── Settings.bundle/                   Driveline preferences shown in the iOS Settings app
├── DrivelineTests/                    App unit tests (Swift Testing)
├── DrivelineUITests/                  App UI tests (XCTest)
├── DriveWidgetExtensionTests/         Live Activity widget unit tests
├── FuelPhotoTrainingImages/           Pump photo regression fixtures
├── iOS.xctestplan                     iOS test plan
├── MacOS.xctestplan                   macOS test plan
├── DriveCategoryClassifier.mlmodel    Core ML model bundled with the app
├── DriveCategoryClassifier.mlproj/    Create ML project for training the classifier
├── MLTrainingData/                    Classifier training and testing datasets
├── MLTrainingDataPrepTool/            Command-line tool for building training datasets from GPX files
├── MLTrainingDataPrepToolTests/       Training data tool unit tests
├── build-MLTrainingDataPrepTool.sh    Build and install script for the training data tool
├── .github/
│   └── workflows/                     Continuous integration workflows
└── Marketing/                         App Store assets and listing copy
    ├── App Store Assets/              Screenshots and promotional artwork by locale
    ├── App Store Description/         Localized App Store descriptions
    └── What’s New/                    Localized release notes by version
```

## Architecture

Driveline follows Apple-native SwiftUI patterns throughout. Views fetch persisted models directly with `@Query` and hold local UI state in `@State` properties. Shared services (`RouteRecordingService`, `SpotlightIndexingService`, and others) are injected at app root via `.environment()` and read with `@Environment` wherever they are needed — never threaded through view initialisers.

Formatted output is handled by dedicated presenter types (`RouteStatsPresenter`, `RouteDetailPresenter`, and others) rather than inline in views. Stateless logic such as section building and stat aggregation lives in pure value-type namespaces that can be tested without a view or SwiftData container. `@Observable` state classes are introduced only when a screen needs async state that changes independently of its inputs — for example, loading a route or waiting on a WeatherKit response.

Shared code uses `Route` for drive and walk recordings. `Route` is a Swift type alias for the persisted `Drive` model, so the existing local store and iCloud record types need no migration.

Views fetch SwiftData models directly with `@Query` and use the environment model context for screen-owned writes. Recording, merging, geocoding, weather lookups, and ML classification live in dedicated services. All persistence saves go through the shared `ModelContext.saveChanges(_:)` helper for consistent error logging.

Long-running background work (place name and weather backfill, drive category prediction) runs on dedicated `@ModelActor` sweep services, keeping the main actor free for UI while still operating safely on the shared persistence store. Cross-actor work follows an ID-fetch pattern: only `PersistentIdentifier` values cross actor boundaries, with each actor fetching its own models from its own `ModelContext`.

## Tech

**Language and frameworks**
- Swift 6.4 with strict concurrency throughout
- SwiftUI on iOS 27+
- SwiftData for persistence (`Drive`, `Position`, `Weather`, and `FuelStop`)

**Apple frameworks**
- Core Location streams updates in the background using the automotive navigation configuration for drives and the fitness configuration for walks. It also tracks whether location points came from a CarPlay accessory.
- MapKit for route rendering and map snapshots on export
- AVFoundation and Core Video for hardware-efficient HEVC video export
- WeatherKit for fetching weather conditions at the start and end of each drive
- AppIntents for starting and finishing routes and exporting the latest route as GPX
- ActivityKit for the Live Activity shown on the Lock Screen and Dynamic Island during recording
- CarPlay for a native in-car start/finish interface and live recording stats
- CoreSpotlight for indexing drives so they appear in Spotlight search
- BackgroundTasks for scheduling Bin cleanup
- CloudKit for iCloud sync of routes and fuel stops across devices
- Combine for publishing location updates through the service layer
- Core ML for on-device drive category classification
- Core Bluetooth for connecting to compatible OBD-II adapters
- Image I/O, Core Graphics and Vision for pump photo processing and text recognition
- Foundation Models for optional on-device pump reading with Apple Intelligence

**Third-party packages (Swift Package Manager)**
- The iOS app and its extensions use Apple frameworks.
- The macOS training data prep tool uses Swift Argument Parser for its command-line interface.

**Development tooling**
- SwiftLint for style enforcement.
- GitHub Actions uses the `xcode-27` runner for tests.

**Testing**
- Swift Testing framework (`import Testing`) for unit tests
- XCTest for UI tests, with an in-memory SwiftData store and seeded routes for route-management scenarios
- The `Driveline` scheme runs the `iOS` test plan on the iPhone 18 Pro simulator. The `MLTrainingDataPrepTool` scheme runs the `MacOS` test plan on macOS.

## Machine Learning

Walks always use the **Walk** category. Driveline uses the on-device `DriveCategoryClassifier` CoreML model through `DriveClassifierService` to assign finished drives a category — `none`, `errand`, `urban`, `roadTrip`, `scenic`, or `mixed` — based on 14 computed driving statistics (distance, duration, speed averages and variance, time at high speed, stop counts, sinuosity, bearing change rate, and elevation gain/loss).

The model is trained using the `DriveCategoryClassifier.mlproj` Create ML project, with training and testing datasets stored as CSV files in `MLTrainingData/`.

Each drive stores the model version that produced its category. When a retrained model ships with a bumped `driveCategoryModelVersion`, a background sweep automatically reclassifies any drive last categorized by an older model version.

### ML training data prep tool

`MLTrainingDataPrepTool` is a small command-line tool, included as part of the Xcode project, for turning a folder of exported GPX drives into a CSV dataset suitable for training machine learning models.

It reads every `.gpx` file in an input directory and, for each drive, computes a row of summary statistics:

- Name, distance, and duration
- Average speed, mean speed, speed standard deviation, and speed variance
- Percentage of time spent above 80 km/h and the number of sustained high-speed segments
- Stop count and percentage of time stopped
- Sinuosity and bearing change rate per kilometre
- Elevation gain and loss

Results are appended to the given CSV file, writing a header row only if the file does not already exist.

**Usage**

```
MLTrainingDataPrepTool <input-directory> <output.csv>
```

Run `./build-MLTrainingDataPrepTool.sh` from the repo root to build the tool and install it to `~/bin/MLTrainingDataPrepTool` (add `~/bin` to your `PATH` if it isn't already).

## Building the iOS App

**Requirements**

- Xcode 27 or later (the project targets iOS 27.0)
- A physical iPhone for any testing that involves background location or Shortcuts automations. The simulator does not support background location in a meaningful way.

**Steps**

1. Clone the repository:
   ```
   git clone https://github.com/dglancy/Driveline.git
   ```

2. Open `Driveline.xcodeproj` in Xcode.

3. Select your development team under **Signing & Capabilities** for the `Driveline` target. The bundle identifier is `com.targatrips.Driveline`; you can change it to match your own prefix if you prefer.

4. Build and run on a connected device. The first launch presents an onboarding flow that walks through location permissions and setting up the Shortcuts automations for automatic drive recording. Follow the steps in the app to grant "Always Allow" location access and create the CarPlay automations.

## Setting up Shortcuts automations

Use **Start Route** and **Finish Route** in Shortcuts and select **Drive** or **Walk** on each action. Both actions default to **Drive**. To finish a walk, select **Walk** in **Finish Route**.

Existing shortcuts and automations using **Start drive** or **Finish drive** use the same actions under their new names. On first launch, onboarding guides you through creating drive automations. To set them up manually:

1. Open the Shortcuts app and create a new Automation.
2. Choose a connect trigger: "When I connect to a Car Bluetooth" for Bluetooth, or "CarPlay connects" for CarPlay.
3. Add the **Start Route** action from Driveline. Turn off "Ask Before Running".
4. Create a second Automation using the matching disconnect trigger ("Car Bluetooth disconnects" or "CarPlay disconnects") with the **Finish Route** action. Turn off "Ask Before Running".

Note: iOS does not allow apps to create Shortcuts automations on your behalf — they must be set up manually in the Shortcuts app.

**Export Route GPX** runs in the background and returns the most recently finished drive or walk outside the Bin. Existing shortcuts that use **Get latest drive GPX file** can keep the same action. Follow it with a Save File, Share, or cloud-storage action.

If your car supports both Bluetooth and CarPlay, you can set up all four automations and they will each fire independently without interfering with each other.

Enable **Continue Drive If Recently Finished** in iOS Settings to reopen a recently finished drive when a Shortcuts automation starts recording again within the grace period.

The **Automatically Merge Same-Day Drives** setting also applies to walks. Driveline merges each activity type separately. If recent-drive continuation is enabled, Driveline waits through the grace period so it can still reopen a recently finished drive.

## Bin retention

In the iOS Settings app, open **Apps → Driveline → Remove items from the Bin after**. Choose **1 day**, **7 days**, **30 days** (the default), or **Never**. Each route or fuel stop’s retention period starts when you delete it. iOS determines when background cleanup runs, and Driveline also checks for expired items when you open the app.

The retention setting applies to each device. Bin membership and permanent deletions sync through iCloud.

## License

MIT. See [LICENSE](LICENSE).
