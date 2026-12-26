# Version 1.6 — Recurring maintenance due-date basis

For each repeating calendar maintenance item, select **Base next due date on original due date** (checked) or leave it unchecked to use the actual completion date. This applies to Date and Both schedule types with calendar recurrence. Existing tasks default to the original-date method, matching v1.5 behavior. The choice is editable per maintenance schedule.

- Checked: next due date = previous scheduled due date + the configured interval.
- Unchecked: next due date = date marked completed + the configured interval.
- For overdue schedules, checked intentionally advances one interval only; the next due date can still be in the past until caught up.
- Existing stored records and app identifier remain unchanged.

Swift syntax parsing is checked in this environment; full Xcode build and device testing require macOS/Xcode.
