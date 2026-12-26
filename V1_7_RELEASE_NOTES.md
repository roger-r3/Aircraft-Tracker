# Aircraft Tracker v1.7 — Landing Tracking

New functionality:
- Flight entry: enter a nonnegative whole number of landings near fuel use (default 1). Landings can be changed on the flight's Edit page and are shown in flight history and flight details.
- Add Aircraft: provide starting total landings (default 0). Existing aircraft can adjust this baseline through Edit Aircraft.
- At a Glance: total aircraft landings = starting landings + landing counts on all saved flights for that aircraft. Earlier flights without landing data contribute 0. Editing and deleting flights automatically changes the displayed total.
- Add/Edit Maintenance: optional **Reset landings since service when completed** toggle. The reset affects the selected maintenance task's service counter only; it does NOT erase or reduce the aircraft's lifetime landings. The service count is visible in Maintenance and Maintenance Status. Each completed reset is recorded in the maintenance completion notes.
- Existing v1.6 schedules and date-basis options are preserved.

Important behavior:
- A service counter with no prior reset uses the aircraft's starting landings as its baseline. To begin a new cycle, enable its reset option and mark the task complete after servicing. This starts the service counter at 0 while retaining the lifetime total.
- This release does not add landing-count-based automatic due intervals; maintenance scheduling remains hours/calendar-based.
- This release was syntax-parsed with swiftc on Linux, but must still be compiled and device-tested in Xcode with iOS SDK. Back up existing SwiftData test data before updating.
