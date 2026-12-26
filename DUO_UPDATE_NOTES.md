# Aircraft Tracker 1.1 — iPhone Duo Adaptive Edition (Build 4)

## Improvements

- The app chooses compact or expanded navigation using **available window width** (not device detection). This adapts to the iPhone Duo's cover display, open display, rotation, and future wider devices.
- On wide windows (600 points or more), My Hangar uses a two-column NavigationSplitView: a persistent list of aircraft on the left with live tach/Hobbs, fuel, open squawks and overdue maintenance; the selected aircraft's full dashboard on the right.
- On compact windows, the original My Hangar layout and workflow remain intact.
- When the Flight History workspace has at least 520 points of width, a selectable flight list and flight details are displayed side-by-side, including the existing editing and deletion actions.
- When the Squawk Log workspace has at least 520 points of width, a selectable, filterable squawk list and squawk details are displayed side-by-side, including photo attachments, correction workflow, editing and deletion.
- Wide-screen Quick Add retains aircraft selection and launches the original flight/fuel/squawk forms.
- Existing icon asset remains included.

## Compatibility and data

- Version: 1.1, Build: 4, minimum iOS deployment target **17.0**.
- Bundle ID retained: `com.doublercustom.AircraftTracker`.
- Original SwiftData model definitions were not changed, and no migration was added.
- Use the **same Apple signing team and bundle identifier** when upgrading an installed build. Back up test records before upgrading.
- Responsive thresholds are based on the *actual available content width*: some split layouts may collapse when the device is rotated or its window is restricted.

## Installation and testing

1. Unzip and open `AircraftTracker.xcodeproj` in Xcode on your Mac.
2. Confirm signing under Target > Signing & Capabilities, and confirm Version 1.1 / Build 4 under General.
3. Build to a connected iPhone Duo, or run the relevant Duo simulator if supplied by your Xcode installation.
4. Test on closed and open displays: choose/change aircraft, add/edit/delete flights and squawks, attach photos, review maintenance, adjust fuel, and navigate back.
5. Rotate the device and verify screens adapt without losing persisted records.

## Verification note

Swift syntax was checked via `swiftc -frontend -parse` for every Swift source file, and the ZIP was validated. An actual iOS app build and on-device UI test must be completed in Xcode on macOS: this environment does not contain Apple's iOS SDK or `xcodebuild`.
