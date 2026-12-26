# Version 1.2 update
See `V1_2_FIX_NOTES.md` for the expanded Hangar status colors and Quick Add sheet fixes.

# Aircraft Tracker 1.1 — Duo Adaptive Edition (Build 4)

See `DUO_UPDATE_NOTES.md` for new adaptive layouts, upgrade details, and test guidance.

---

# Aircraft Tracker 1.0 Beta — Build 2

## Edit existing flights
Open an aircraft → Flight Log → Flight History → select a flight → **Edit Flight**.
You can correct the flight date, ending Hobbs, ending Tach, fuel used and notes.
Starting readings remain unchanged; both ending readings are required and cannot
be less than the flight's starting readings. Earlier flights cannot exceed the
recorded starting readings of later flights. Linked squawks remain accessible
in Flight Details and are managed independently.

The aircraft's CURRENT Hobbs/Tach readings are updated only when editing its
latest flight whose ending readings still match the current aircraft meters.
For historical flights, editing the flight updates its historical record but
never silently rewinds the live aircraft totals.

Fuel edits apply only the difference to the CURRENT estimated tank amounts,
with a traceable adjustment in Fuel History. Historical fuel deductions are not
reversed or rewritten; earlier beta versions did not retain reliable per-flight
per-tank allocation links. If the adjustment exceeds current usable fuel
capacity or fuel on hand, saving is blocked until tank estimates are corrected.

This is version 1.0, build 2. The bundle identifier and SwiftData models are
unchanged, so a same-signing-identity reinstall should retain existing data.
Back up important flight records before beta updates.

---

# Aircraft Tracker — Version 1.0 Beta (Build 1)

This is the beta-testing baseline based on Aircraft Tracker v5.2. The Xcode Debug and Release configurations both specify **Marketing Version 1.0** and **Build 1**. The app display name, bundle identifier, data models, and existing features are unchanged.

## Opening and installing
1. Extract `AircraftTracker_v1_Beta.zip`.
2. Open `AircraftTracker_v1_Beta/AircraftTracker.xcodeproj` in Xcode.
3. Select the AircraftTracker target → General → Identity. Version should show **1.0**, Build should show **1**.
4. Select your signing team and device, and build/run.

**Important:** Back up testing data before installing or removing builds. Keep the same bundle identifier and signing configuration to update an existing installation rather than create a separate app. The AppIcon asset catalog is present but does not include an icon image; add your own 1024 × 1024 PNG to AppIcon in Xcode.

---

## Original project notes

# Aircraft Tracker v4.6

Based on v4.5. In Aircraft > Edit Aircraft > Remove Aircraft, the deletion confirmation now requires typing the exact lowercase word `confirm`. The destructive button remains disabled until then. Cancel closes the confirmation without deleting.

On the Aircraft details screen, Hobbs and Tach large readings display one decimal place without thousands grouping (e.g. `1234.5`, not `1,234.5`).

Other app functionality remains unchanged.

Open AircraftTracker.xcodeproj in Xcode to build. ZIP integrity checked; compilation is not verified in this environment.

## v4.7
Quick Add aircraft picker (Add Flight, Add Fuel, Add Squawk) now displays registration only, without model. The Report Squawk form also displays registration only.

## v4.8 — Aircraft detail navigation
The aircraft detail screen now orders its expandable groups as:
1. At a Glance (open by default, including important open squawks)
2. Aircraft
3. Fuel
4. Maintenance
5. Flight Log
6. History

History has three independently expandable subsections: Fuel History,
Aircraft Hours History (previously Meter History), and Completed Maintenance.
Existing history records and actions are preserved. No data migration is needed.


## v4.9 Log Flight improvements
- Field-specific validation messages replace the generic "Check meter readings, fuel quantities, and squawk title" warning.
- Ending Tach is optional. A blank Tach field preserves the last known aircraft Tach reading in both the aircraft and the saved flight record.
- If Tach is entered, it must be numeric, finite, nonnegative, and no lower than the current reading.
- Validation notices update as the form is edited and vanish when corrected.

## v5.0 Log Flight Tach requirement
- Ending Tach is required for every new flight. The Save Flight button is disabled when it is missing or invalid.
- A specific error message identifies missing, nonnumeric, negative, or lower-than-current Tach entries.
- The specific Hobbs, fuel, and squawk validation messages from v4.9 remain.
- Existing saved records and all other features are unchanged.


## v5.2 — Custom Home Screen App Icon

The Xcode project now includes `AircraftTracker/Assets.xcassets/AppIcon.appiconset` and
the iOS app icon build setting for Debug and Release. No icon image is preselected.

1. Prepare a square 1024 × 1024 PNG (RGB, without alpha/transparency is safest).
2. In Xcode's Project Navigator, open `AircraftTracker > Assets > AppIcon`.
3. Drag your PNG into the 1024 × 1024 Universal iOS icon well.
4. Build and run again. If the old Home Screen icon persists, delete/reinstall the
   app after ensuring its stored data is backed up, or try cleaning the build folder.

This updates the app's icon shown on the Home Screen, not the per-aircraft photos.


## Beta Build 3: Edit and delete flight / squawk records
- Flight Details → Edit Flight → Delete Flight, with a destructive confirmation.
- Squawk Details → Edit Squawk; edit title, description, priority and date discovered.
- Edit Squawk → Delete Squawk, with confirmation. Associated squawk photos are deleted.
- Deleting a flight keeps current Hobbs/Tach and tank estimates unchanged. Linked squawks remain in the Squawk Log (detached from that flight). Fuel transactions are retained as audit history, with any linked transaction annotated. Meter history is not rolled back.
- App version remains 1.0; build number is now 3.

**Important:** Before trying destructive features, back up records or use a test aircraft. A full iOS Xcode build has not been run in this environment.
