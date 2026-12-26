# Aircraft Tracker v1.2 — Foldable layout fixes

## Changes

1. Expanded Hangar sidebar now uses the same color-coded squawk and maintenance status rules as compact Hangar:
   - Squawks: red for any open Critical, yellow for any open High (without Critical), green otherwise.
   - Maintenance: red for any overdue, yellow for due soon (without overdue), green otherwise.
   - Both indicators remain visible, including zero counts.
2. Quick Add sheets (Flight, Fuel, Squawk) open at the large detent on both expanded and compact layouts, so tapping Continue does not leave a half-height form.
3. Version raised to 1.2, build 5. No persistence schema or bundle identifier changes.

## Testing

- `swiftc -frontend -parse` succeeds for all three Swift sources.
- Xcode/iOS simulator and on-device builds are not available in this Linux environment; compile and test in Xcode.
- On the unfolded display, check all three squawk and maintenance severity colors for several aircraft.
- From both folded and unfolded screens, use Quick Add > Flight/Fuel/Squawk > Continue; confirm the entry form occupies the large sheet immediately.
