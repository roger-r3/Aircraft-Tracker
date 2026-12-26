# Aircraft Tracker v1.3 — Quick Add selection fix

- Corrected the expanded Hangar Quick Add behavior. The previously selected aircraft now initializes within the sheet itself, so Continue appears on the first presentation without switching aircraft.
- Consolidated the compact and expanded Quick Add selection forms into one reusable SwiftUI view.
- Preserved full-height sheet presentation, aircraft color-coded statuses, and all existing SwiftData models and application bundle identifier.
- Updated version to 1.3 (build 6).

Test: Select an aircraft in expanded Hangar; choose Quick Add > Flight, Fuel, and Squawk separately. Confirm the chosen aircraft is displayed and Continue is immediately available. Repeat with another aircraft, closing and reopening each sheet. Also test compact mode.
