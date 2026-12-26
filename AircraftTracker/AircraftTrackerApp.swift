import SwiftUI
import SwiftData

@main
struct AircraftTrackerApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
            .modelContainer(for: [Aircraft.self, MeterEntry.self, MaintenanceTask.self, MaintenanceRecord.self, FuelTank.self, FuelTransaction.self, FlightEntry.self, Squawk.self, SquawkPhoto.self])
    }
}
