# Aircraft Tracker v1.4 — Custom Recurring Maintenance

- Maintenance date recurrence now supports any valid interval of days, weeks, months, or years (for example every 26 days or every 3 months).
- Choose Calendar Date or Hours or Date, enable Repeat After Completion, enter an interval and select the unit.
- Mark Completed advances recurring due dates from the completion date and preserves the existing completed-maintenance history.
- The previous repeatMonths field is retained for compatibility with stored monthly schedules; optional repeatUnit and repeatCount fields provide custom recurrence.
- Existing one-time schedules continue to be removed on completion and hour-based schedules continue to work as before.
- Existing Hangar, Quick Add, flight and squawk UI remains untouched.
- Xcode project version: 1.4 (build 7).

## Testing

Check an existing monthly maintenance task, create an every-26-days task and every-3-months task, mark them completed, and verify the calculated dates. Backup app data before installing. Full Xcode build and on-device testing require macOS/Xcode and have not been performed here.
