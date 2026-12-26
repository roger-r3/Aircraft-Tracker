import SwiftUI
import SwiftData
import PhotosUI

// MARK: - Stored data
@Model final class Aircraft {
    var id: UUID
    var name: String
    var manufacturer: String
    var registration: String
    var engine: String
    var hobbs: Double
    var tach: Double
    // Optional for migration from versions without landing tracking.
    var startingLandings: Int? = nil
    @Attribute(.externalStorage) var photoData: Data?
    init(name: String, registration: String, engine: String, hobbs: Double, tach: Double) {
        self.id = UUID(); self.name = name; self.manufacturer = ""
        self.registration = registration; self.engine = engine
        self.hobbs = hobbs; self.tach = tach; self.photoData = nil
    }
}

@Model final class MeterEntry {
    var aircraftID: UUID
    var date: Date
    var hobbs: Double
    var tach: Double
    init(aircraftID: UUID, hobbs: Double, tach: Double, date: Date = .now) {
        self.aircraftID = aircraftID; self.hobbs = hobbs; self.tach = tach; self.date = date
    }
}

@Model final class MaintenanceTask {
    var aircraftID: UUID
    var name: String
    var meter: String
    var interval: Double
    var lastHours: Double
    var reminderHours: Double
    // Defaults retain compatibility with earlier hour-based tasks.
    var scheduleType: String // Hours, Date, Both
    var dueDate: Date
    var repeatMonths: Int // Legacy monthly repeat; 0 = one-time date
    // Optional additions allow existing SwiftData records to migrate without replacing stored schedules.
    var repeatUnit: String? = nil // Days, Weeks, Months, Years; nil uses legacy repeatMonths
    var repeatCount: Int? = nil // Positive calendar interval; nil uses legacy repeatMonths
    // nil means anchored to the scheduled due date, preserving existing v1.5 schedules.
    var repeatFromScheduledDate: Bool? = nil
    // The counter is task-specific; the aircraft lifetime total is never reset.
    var resetLandingsOnCompletion: Bool? = nil
    var landingBaseline: Int? = nil
    var reminderDays: Int
    var calendarRepeat: (unit: Calendar.Component, count: Int)? {
        if let repeatUnit, let repeatCount, repeatCount > 0 {
            switch repeatUnit {
            case "Days": return (.day, repeatCount)
            case "Weeks": return (.weekOfYear, repeatCount)
            case "Months": return (.month, repeatCount)
            case "Years": return (.year, repeatCount)
            default: break
            }
        }
        return repeatMonths > 0 ? (.month, repeatMonths) : nil
    }
    var repeatDescription: String? {
        guard let recurrence = calendarRepeat else { return nil }
        let unit: String
        switch recurrence.unit {
        case .day: unit = "day"
        case .weekOfYear: unit = "week"
        case .year: unit = "year"
        default: unit = "month"
        }
        return "Every \(recurrence.count) \(unit)\(recurrence.count == 1 ? "" : "s")"
    }
    var nextDue: Double { lastHours + interval }
    var usesHours: Bool { scheduleType == "Hours" || scheduleType == "Both" }
    var usesDate: Bool { scheduleType == "Date" || scheduleType == "Both" }
    func isOverdue(hobbs: Double, tach: Double, now: Date = .now) -> Bool {
        let reading = meter == "Hobbs" ? hobbs : tach
        return (usesHours && reading >= nextDue) || (usesDate && Calendar.current.startOfDay(for: now) >= Calendar.current.startOfDay(for: dueDate))
    }
    func isDueSoon(hobbs: Double, tach: Double, now: Date = .now) -> Bool {
        guard !isOverdue(hobbs: hobbs, tach: tach, now: now) else { return false }
        let reading = meter == "Hobbs" ? hobbs : tach
        let hoursSoon = usesHours && nextDue - reading <= reminderHours
        let daysSoon = usesDate && dueDate <= (Calendar.current.date(byAdding: .day, value: reminderDays, to: now) ?? now)
        return hoursSoon || daysSoon
    }
    var dueDescription: String {
        let hourPart = String(format: "%.1f %@ hours", nextDue, meter)
        let datePart = dueDate.formatted(date: .abbreviated, time: .omitted)
        if scheduleType == "Both" { return "\(hourPart) or \(datePart), whichever comes first" }
        return scheduleType == "Date" ? datePart : hourPart
    }
    init(aircraftID: UUID, name: String, meter: String, interval: Double, lastHours: Double, reminderHours: Double) {
        self.aircraftID = aircraftID; self.name = name; self.meter = meter
        self.interval = interval; self.lastHours = lastHours; self.reminderHours = reminderHours
        self.scheduleType = "Hours"; self.dueDate = Date()
        self.repeatMonths = 0; self.repeatUnit = nil; self.repeatCount = nil; self.reminderDays = 30
    }
}

@Model final class MaintenanceRecord {
    var aircraftID: UUID
    var taskName: String
    var date: Date
    var hours: Double
    var notes: String
    init(aircraftID: UUID, taskName: String, hours: Double, notes: String = "") {
        self.aircraftID = aircraftID; self.taskName = taskName; self.hours = hours
        self.notes = notes; self.date = .now
    }
}

@Model final class FuelTank {
    var id: UUID
    var aircraftID: UUID
    var name: String
    var usableCapacity: Double
    var estimatedGallons: Double
    var fuelType: String
    init(aircraftID: UUID, name: String, usableCapacity: Double, estimatedGallons: Double, fuelType: String = "") {
        self.id = UUID(); self.aircraftID = aircraftID; self.name = name
        self.usableCapacity = usableCapacity; self.estimatedGallons = estimatedGallons
        self.fuelType = fuelType
    }
}

@Model final class FuelTransaction {
    var id: UUID
    var aircraftID: UUID
    var tankID: UUID
    var tankName: String
    var date: Date
    var kind: String // refuel, used, adjustment, transferIn, transferOut
    var changeGallons: Double
    var balanceAfter: Double
    var fuelType: String
    var pricePerGallon: Double?
    var notes: String
    var relatedID: UUID?
    init(aircraftID: UUID, tank: FuelTank, kind: String, changeGallons: Double,
         balanceAfter: Double, fuelType: String = "", pricePerGallon: Double? = nil,
         notes: String = "", relatedID: UUID? = nil) {
        self.id = UUID(); self.aircraftID = aircraftID; self.tankID = tank.id; self.tankName = tank.name
        self.date = .now; self.kind = kind; self.changeGallons = changeGallons
        self.balanceAfter = balanceAfter; self.fuelType = fuelType
        self.pricePerGallon = pricePerGallon; self.notes = notes; self.relatedID = relatedID
    }
}

// MARK: - Adaptive iPhone Duo layout
// Use the live window width, not the hardware model or horizontal size class.
// This responds when the Duo opens/closes, rotates, or is resized.
struct ContentView: View {
    var body: some View {
        GeometryReader { geometry in
            Group {
                if geometry.size.width >= 600 {
                    ExpandedHangarView()
                } else {
                    CompactHangarView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Expanded hangar: persistent aircraft navigation plus a live aircraft workspace.
/// Aircraft and related records are shared with the compact layout via SwiftData.
struct ExpandedHangarView: View {
    @Query(sort: \Aircraft.name) private var aircraft: [Aircraft]
    @Query private var tasks: [MaintenanceTask]
    @Query private var squawks: [Squawk]
    @Query private var tanks: [FuelTank]
    @State private var selectedAircraftID: UUID?
    @State private var addAircraft = false
    @State private var quickAction: QuickAction?

    private var selectedAircraft: Aircraft? {
        aircraft.first { $0.id == selectedAircraftID }
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedAircraftID) {
                Section("Aircraft") {
                    ForEach(aircraft) { plane in
                        NavigationLink(value: plane.id) {
                            VStack(alignment: .leading, spacing: 5) {
                                Label(plane.registration.isEmpty ? plane.name : plane.registration,
                                      systemImage: "airplane")
                                    .font(.headline)
                                Text(plane.name).font(.subheadline).foregroundStyle(.secondary)
                                Text(String(format: "Hobbs %.1f · Tach %.1f", plane.hobbs, plane.tach))
                                    .font(.caption).foregroundStyle(.secondary)
                                // Match the compact Hangar's exact status priorities and colors.
                                // High and Critical counts remain visible even when both are zero.
                                let open = squawks.filter { $0.aircraftID == plane.id && $0.status == "Open" }
                                let criticalCount = open.filter { $0.priority == "Critical" }.count
                                let highCount = open.filter { $0.priority == "High" }.count
                                let squawkStatusColor: Color = criticalCount > 0 ? .red : (highCount > 0 ? .yellow : .green)
                                let planeTasks = tasks.filter { $0.aircraftID == plane.id }
                                let overdue = planeTasks.filter { $0.isOverdue(hobbs: plane.hobbs, tach: plane.tach) }
                                let upcoming = planeTasks.filter { $0.isDueSoon(hobbs: plane.hobbs, tach: plane.tach) }
                                let maintenanceStatusColor: Color = !overdue.isEmpty ? .red : (!upcoming.isEmpty ? .yellow : .green)
                                Label("\(highCount) high · \(criticalCount) critical squawks",
                                      systemImage: criticalCount > 0 || highCount > 0 ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                    .font(.caption).fontWeight(.semibold).foregroundStyle(squawkStatusColor)
                                Text("\(overdue.count) overdue · \(upcoming.count) maintenance due soon")
                                    .font(.caption).fontWeight(.semibold).foregroundStyle(maintenanceStatusColor)
                                let fuel = tanks.filter { $0.aircraftID == plane.id }.reduce(0) { $0 + $1.estimatedGallons }
                                Text(String(format: "Fuel %.1f gal", fuel))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 6)
                        }
                    }
                }
            }
            .navigationTitle("My Hangar")
            .navigationSplitViewColumnWidth(min: 225, ideal: 265, max: 315)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { addAircraft = true } label: { Label("Add Aircraft", systemImage: "plus") }
                }
            }
        } detail: {
            NavigationStack {
                if let plane = selectedAircraft {
                    AircraftDetailView(plane: plane)
                        .id(plane.id)
                } else {
                    ContentUnavailableView("Select an Aircraft", systemImage: "airplane",
                                           description: Text("Choose an aircraft to view its dashboard, flight log, maintenance, fuel and squawks."))
                        .navigationTitle("Aircraft Tracker")
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Add Flight", systemImage: "airplane.departure") { quickAction = .flight }
                        Button("Add Fuel", systemImage: "fuelpump") { quickAction = .fuel }
                        Button("Add Squawk", systemImage: "exclamationmark.bubble") { quickAction = .squawk }
                    } label: { Label("Quick Add", systemImage: "plus.circle") }
                    .disabled(aircraft.isEmpty)
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .onAppear { selectAvailableAircraft() }
        .onChange(of: aircraft.map(\.id)) { _, _ in selectAvailableAircraft() }
        .sheet(isPresented: $addAircraft) { AircraftForm() }
        .sheet(item: $quickAction) { action in
            QuickAddSelectionSheet(
                action: action,
                aircraft: aircraft,
                initialAircraftID: selectedAircraftID,
                onDone: { quickAction = nil }
            )
            .presentationDetents([.large])
        }
    }

    private func selectAvailableAircraft() {
        if !aircraft.contains(where: { $0.id == selectedAircraftID }) {
            selectedAircraftID = aircraft.first?.id
        }
    }
}

// MARK: - Hangar home screen
struct CompactHangarView: View {
    @Query(sort: \Aircraft.name) private var aircraft: [Aircraft]
    @Query private var tasks: [MaintenanceTask]
    @Query private var squawks: [Squawk]
    @Query private var tanks: [FuelTank]
    @State private var addAircraft = false
    @State private var quickAction: QuickAction?


    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    if aircraft.isEmpty {
                        ContentUnavailableView("No Aircraft", systemImage: "airplane", description: Text("Tap Add Aircraft to begin."))
                            .padding(.top, 36)
                    }
                    ForEach(aircraft) { plane in
                        NavigationLink {
                            AircraftDetailView(plane: plane)
                        } label: {
                            HStack(spacing: 12) {
                                aircraftSummary(plane)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(16)
                            .background(
                                Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 16)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    Button { addAircraft = true } label: {
                        Label("Add Aircraft", systemImage: "plus.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 4)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("My Hangar")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Add Flight", systemImage: "airplane.departure") { quickAction = .flight }
                        Button("Add Fuel", systemImage: "fuelpump") { quickAction = .fuel }
                        Button("Add Squawk", systemImage: "exclamationmark.bubble") { quickAction = .squawk }
                    } label: { Label("Quick Add", systemImage: "plus") }
                    .disabled(aircraft.isEmpty)
                }
            }
            .sheet(isPresented: $addAircraft) { AircraftForm() }
            .sheet(item: $quickAction) { action in
                QuickAddSelectionSheet(
                    action: action,
                    aircraft: aircraft,
                    initialAircraftID: nil,
                    onDone: { quickAction = nil }
                )
                .presentationDetents([.large])
            }
        }
    }

    private func aircraftSummary(_ plane: Aircraft) -> some View {
        let open = squawks.filter { $0.aircraftID == plane.id && $0.status == "Open" }
        let criticalCount = open.filter { $0.priority == "Critical" }.count
        let highCount = open.filter { $0.priority == "High" }.count
        // Show High and Critical counts even when zero; only the label is color-coded.
        let squawkStatusColor: Color = criticalCount > 0 ? .red : (highCount > 0 ? .yellow : .green)
        let planeTasks = tasks.filter { $0.aircraftID == plane.id }
        let overdue = planeTasks.filter { $0.isOverdue(hobbs: plane.hobbs, tach: plane.tach) }
        let upcoming = planeTasks.filter { $0.isDueSoon(hobbs: plane.hobbs, tach: plane.tach) }
        // Overdue takes precedence over due soon; otherwise maintenance is current.
        let maintenanceStatusColor: Color = !overdue.isEmpty ? .red : (!upcoming.isEmpty ? .yellow : .green)
        let fuel = tanks.filter { $0.aircraftID == plane.id }.reduce(0) { $0 + $1.estimatedGallons }
        return HStack(alignment: .center, spacing: 12) {
            if let data = plane.photoData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable().scaledToFill().frame(width: 82, height: 82)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .accessibilityLabel("Aircraft photo")
            } else {
                Image(systemName: "airplane")
                    .font(.title).foregroundStyle(.secondary)
                    .frame(width: 82, height: 82)
                    .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(plane.manufacturer).font(.headline)
                Text(plane.name).font(.subheadline)
                Text(plane.registration).font(.subheadline).foregroundStyle(.secondary)
                Label("\(highCount) high · \(criticalCount) critical squawks", systemImage: criticalCount > 0 || highCount > 0 ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.caption).fontWeight(.semibold).foregroundStyle(squawkStatusColor)
                Text("\(overdue.count) overdue · \(upcoming.count) maintenance due soon")
                    .font(.caption).fontWeight(.semibold).foregroundStyle(maintenanceStatusColor)
                Text(String(format: "Hobbs %.1f · Tach %.1f", plane.hobbs, plane.tach))
                    .font(.caption).foregroundStyle(.secondary)
                Text(String(format: "Fuel est. %.1f gal", fuel))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.padding(.vertical, 5)
    }
}

enum QuickAction: String, Identifiable {
    case flight, squawk, fuel
    var id: String { rawValue }
}

// A dedicated sheet owns its Picker selection from its first render. The expanded
// Hangar passes the current aircraft ID directly to State(initialValue:), avoiding
// the stale selection that previously hid Continue until the user changed planes.
struct QuickAddSelectionSheet: View {
    let action: QuickAction
    let aircraft: [Aircraft]
    let onDone: () -> Void
    @State private var selectedAircraftID: UUID?

    init(action: QuickAction, aircraft: [Aircraft], initialAircraftID: UUID?, onDone: @escaping () -> Void) {
        self.action = action
        self.aircraft = aircraft
        self.onDone = onDone
        let validID = aircraft.first(where: { $0.id == initialAircraftID })?.id
        _selectedAircraftID = State(initialValue: validID)
    }

    private var selectedAircraft: Aircraft? {
        aircraft.first(where: { $0.id == selectedAircraftID })
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Aircraft", selection: $selectedAircraftID) {
                    Text("Select an aircraft").tag(nil as UUID?)
                    ForEach(aircraft) { plane in
                        Text(plane.registration.isEmpty ? plane.name : plane.registration)
                            .tag(Optional(plane.id))
                    }
                }
                if let plane = selectedAircraft {
                    NavigationLink {
                        Group {
                            switch action {
                            case .flight: QuickFlightDestination(aircraft: plane)
                            case .fuel: QuickFuelDestination(aircraft: plane)
                            case .squawk: StandaloneSquawkForm(aircraft: plane)
                            }
                        }
                    } label: {
                        Text("Continue")
                    }
                }
            }
            .navigationTitle(action == .flight ? "Quick Log Flight" : action == .fuel ? "Quick Add Fuel" : "Quick Report Squawk")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done", action: onDone)
                }
            }
        }
    }
}

struct QuickFlightDestination: View {
    @Query private var tanks: [FuelTank]
    let aircraft: Aircraft
    var body: some View {
        FlightLogForm(aircraft: aircraft, tanks: tanks.filter { $0.aircraftID == aircraft.id })
    }
}

// The home-screen fuel shortcut uses the same refueling form and validation
// as the aircraft detail screen, keeping fuel balances and history consistent.
struct QuickFuelDestination: View {
    @Query private var tanks: [FuelTank]
    @State private var showingAddTank = false
    let aircraft: Aircraft

    private var aircraftTanks: [FuelTank] {
        tanks.filter { $0.aircraftID == aircraft.id }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        Group {
            if aircraftTanks.isEmpty {
                ContentUnavailableView {
                    Label("No Fuel Tanks", systemImage: "fuelpump")
                } description: {
                    Text("Set up a fuel tank and its fuel type for this aircraft before recording a refuel.")
                } actions: {
                    Button {
                        showingAddTank = true
                    } label: {
                        Label("Add Fuel Tank", systemImage: "plus.circle")
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                FuelEntryForm(aircraft: aircraft, action: .refuel)
            }
        }
        .navigationTitle("Add Fuel")
        .sheet(isPresented: $showingAddTank) {
            TankForm(aircraft: aircraft, allowMultiple: true)
        }
    }
}

// MARK: - Aircraft status drill-down screens
struct MaintenanceStatusView: View {
    let aircraft: Aircraft
    @Query private var allTasks: [MaintenanceTask]
    @Query private var allFlights: [FlightEntry]
    @State private var editingTask: MaintenanceTask?
    @State private var addingTask = false

    private var tasks: [MaintenanceTask] {
        allTasks.filter { $0.aircraftID == aircraft.id }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        List {
            if tasks.isEmpty {
                ContentUnavailableView("No Maintenance Scheduled", systemImage: "wrench.and.screwdriver",
                                       description: Text("Add a maintenance item to begin tracking it."))
            }
            ForEach(tasks) { task in
                Button { editingTask = task } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(task.name).font(.headline)
                            Text("Due: \(task.dueDescription)").font(.subheadline)
                            if task.resetLandingsOnCompletion == true {
                                let lifetimeTotal = (aircraft.startingLandings ?? 0) + allFlights.filter { $0.aircraftID == aircraft.id }.reduce(0) { $0 + max(0, $1.landings ?? 0) }
                                Text("Landings since service: \(max(0, lifetimeTotal - (task.landingBaseline ?? (aircraft.startingLandings ?? 0))))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if task.usesDate, let recurrence = task.repeatDescription {
                                Text(recurrence).font(.caption).foregroundStyle(.secondary)
                            }
                            Text(task.isOverdue(hobbs: aircraft.hobbs, tach: aircraft.tach) ? "OVERDUE / DUE" :
                                 task.isDueSoon(hobbs: aircraft.hobbs, tach: aircraft.tach) ? "DUE SOON" : "Scheduled")
                                .font(.caption).bold()
                                .foregroundStyle(task.isOverdue(hobbs: aircraft.hobbs, tach: aircraft.tach) ? Color.red :
                                                 task.isDueSoon(hobbs: aircraft.hobbs, tach: aircraft.tach) ? Color.orange : Color.green)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Maintenance Status")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { addingTask = true } label: { Label("Add Maintenance", systemImage: "plus") }
            }
        }
        .sheet(isPresented: $addingTask) { TaskForm(aircraft: aircraft) }
        .sheet(item: $editingTask) { task in TaskForm(aircraft: aircraft, existingTask: task) }
    }
}

struct MeterStatusView: View {
    let aircraft: Aircraft
    @Query private var allEntries: [MeterEntry]
    private var entries: [MeterEntry] {
        allEntries.filter { $0.aircraftID == aircraft.id }.sorted { $0.date > $1.date }
    }
    var body: some View {
        List {
            Section("Current Readings") {
                LabeledContent("Hobbs", value: String(format: "%.1f h", aircraft.hobbs))
                LabeledContent("Tach", value: String(format: "%.1f h", aircraft.tach))
            }
            Section("Meter History") {
                ForEach(entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                        Text(String(format: "Hobbs %.1f · Tach %.1f", entry.hobbs, entry.tach))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Aircraft Hours")
    }
}

struct FuelStatusView: View {
    let aircraft: Aircraft
    @Query private var allTanks: [FuelTank]
    @Query private var allTransactions: [FuelTransaction]
    private var tanks: [FuelTank] { allTanks.filter { $0.aircraftID == aircraft.id } }
    private var transactions: [FuelTransaction] {
        allTransactions.filter { $0.aircraftID == aircraft.id }.sorted { $0.date > $1.date }
    }
    var body: some View {
        List {
            Section("Estimated Fuel by Tank") {
                ForEach(tanks) { tank in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tank.name).font(.headline)
                        Text(String(format: "%.1f / %.1f gal", tank.estimatedGallons, tank.usableCapacity))
                        if !tank.fuelType.isEmpty {
                            Text("Fuel type: \(tank.fuelType)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Text("Estimates only — physically verify fuel before flight.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Fuel History") {
                ForEach(transactions) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(entry.kind.displayName) · \(entry.tankName)").font(.headline)
                        Text(String(format: "%+.1f gal", entry.changeGallons))
                        Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Fuel Status")
    }
}

// MARK: - Selected aircraft details
struct AircraftDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let plane: Aircraft
    @Query private var flights: [FlightEntry]
    @Query private var squawkPhotos: [SquawkPhoto]
    @Query private var tasks: [MaintenanceTask]
    @Query private var entries: [MeterEntry]
    @Query private var records: [MaintenanceRecord]
    @Query private var tanks: [FuelTank]
    @Query private var fuelTransactions: [FuelTransaction]
    @Query private var squawks: [Squawk]
    @State private var addHours = false
    @State private var editAircraft = false
    @State private var addFlight = false
    @State private var addSquawk = false
    @State private var addTask = false
    @State private var editingTask: MaintenanceTask?
    @State private var addTank = false
    @State private var selectedTank: FuelTank?
    @State private var fuelAction: FuelAction?
    @State private var errorMessage: String?
    // Show At a Glance first; other aircraft detail groups start collapsed.
    @State private var atAGlanceExpanded = true
    @State private var flightLogExpanded = false
    @State private var aircraftExpanded = false
    @State private var fuelExpanded = false
    @State private var maintenanceExpanded = false
    @State private var historyExpanded = false
    @State private var fuelHistoryExpanded = false
    @State private var meterHistoryExpanded = false
    @State private var completedMaintenanceExpanded = false

    var body: some View {
        dashboard(plane)
            .navigationTitle(plane.registration.isEmpty ? plane.name : plane.registration)
            .sheet(isPresented: $addFlight) {
                FlightLogForm(aircraft: plane, tanks: tanks.filter { $0.aircraftID == plane.id })
            }
            .sheet(isPresented: $addSquawk) { StandaloneSquawkForm(aircraft: plane) }
            .sheet(isPresented: $addHours) { HoursForm(aircraft: plane) }
            .sheet(isPresented: $editAircraft) {
                EditAircraftForm(aircraft: plane, onRemove: removeAircraft)
            }
            .sheet(isPresented: $addTask) { TaskForm(aircraft: plane) }
            .sheet(item: $editingTask) { task in TaskForm(aircraft: plane, existingTask: task) }
            .sheet(isPresented: $addTank) { TankForm(aircraft: plane) }
            .sheet(item: $selectedTank) { tank in
                FuelTankDetailView(tank: tank, onDelete: {
                    context.delete(tank)
                    do {
                        try context.save()
                        selectedTank = nil
                    } catch {
                        context.rollback()
                        errorMessage = error.localizedDescription
                    }
                })
            }
            .sheet(item: $fuelAction) { action in
                FuelEntryForm(aircraft: plane, action: action)
            }
            .alert("Error", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK") { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
    }

    private func dashboard(_ plane: Aircraft) -> some View {
        let openSquawks = squawks.filter { $0.aircraftID == plane.id && $0.status == "Open" }
        let urgent = openSquawks.filter { $0.priority == "Critical" || $0.priority == "High" }
        let planeTanks = tanks.filter { $0.aircraftID == plane.id }.sorted { $0.name < $1.name }
        let planeTasks = tasks.filter { $0.aircraftID == plane.id }
        let planeEntries = entries.filter { $0.aircraftID == plane.id }.sorted { $0.date > $1.date }
        let planeRecords = records.filter { $0.aircraftID == plane.id }.sorted { $0.date > $1.date }
        let planeFuel = fuelTransactions.filter { $0.aircraftID == plane.id }.sorted { $0.date > $1.date }
        let total = planeTanks.reduce(0) { $0 + $1.estimatedGallons }
        let capacity = planeTanks.reduce(0) { $0 + $1.usableCapacity }
        let lifetimeLandings = (plane.startingLandings ?? 0) + flights.filter { $0.aircraftID == plane.id }.reduce(0) { $0 + max(0, $1.landings ?? 0) }

        let overdue = planeTasks.filter { task in
            task.isOverdue(hobbs: plane.hobbs, tach: plane.tach)
        }
        let dueSoon = planeTasks.filter { task in
            task.isDueSoon(hobbs: plane.hobbs, tach: plane.tach)
        }

        return List {
            Section {
                if atAGlanceExpanded {
                HStack {
                    Image(systemName: urgent.isEmpty && overdue.isEmpty ? "checkmark.circle" : "exclamationmark.triangle.fill")
                        .foregroundStyle(urgent.isEmpty && overdue.isEmpty ? Color.green : Color.orange)
                    Text(urgent.isEmpty && overdue.isEmpty ? "No urgent tracked alerts" : "Attention required")
                        .font(.headline)
                }
                NavigationLink {
                    SquawkListView(aircraft: plane)
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Squawks").font(.headline)
                            Text("\(openSquawks.count) open · \(urgent.count) high/critical")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "exclamationmark.bubble")
                            .foregroundStyle(urgent.isEmpty ? Color.secondary : Color.orange)
                    }
                }
                NavigationLink {
                    MaintenanceStatusView(aircraft: plane)
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Maintenance").font(.headline)
                            Text("\(overdue.count) overdue · \(dueSoon.count) due soon")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "wrench.and.screwdriver")
                            .foregroundStyle(overdue.isEmpty ? Color.secondary : Color.orange)
                    }
                }
                NavigationLink {
                    MeterStatusView(aircraft: plane)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Hobbs / Tach").font(.headline)
                        Text(String(format: "%.1f / %.1f h", plane.hobbs, plane.tach))
                            .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                NavigationLink {
                    FuelStatusView(aircraft: plane)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Estimated Fuel").font(.headline)
                        Text(String(format: "%.1f / %.1f gal", total, capacity))
                            .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                        if capacity > 0 {
                            ProgressView(value: max(0, min(total, capacity)), total: capacity)
                        }
                    }
                }
                HStack {
                    Label("Total Landings", systemImage: "airplane.arrival")
                    Spacer()
                    Text(lifetimeLandings.formatted()).bold().monospacedDigit()
                }
                Text("Landings total includes the starting value and logged flight counts. Earlier flights without landing data count as zero.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Tap a status item for details. Verify fuel, maintenance and airworthiness independently before flight.")
                    .font(.caption).foregroundStyle(.secondary)
                if !urgent.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Important Open Squawks").font(.headline)
                    ForEach(urgent.sorted { $0.priority == "Critical" && $1.priority != "Critical" }) { item in
                        NavigationLink {
                            SquawkDetailView(squawk: item)
                        } label: {
                            HStack {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(item.priority == "Critical" ? Color.red : Color.orange)
                                VStack(alignment: .leading) {
                                    Text(item.title).font(.headline)
                                    Text("\(item.priority) · Unresolved").font(.caption)
                                }
                            }
                        }
                    }
                    Text("Review aircraft discrepancies before flight. Priority labels do not establish airworthiness.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                }
                }
            } header: {
                Button { withAnimation { atAGlanceExpanded.toggle() } } label: {
                    HStack {
                        Label("At a Glance", systemImage: "eye")
                        Spacer()
                        Image(systemName: atAGlanceExpanded ? "chevron.up" : "chevron.down")
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("At a Glance, " + (atAGlanceExpanded ? "collapse" : "expand"))
            }
            Section {
                if aircraftExpanded {
                if !plane.manufacturer.isEmpty { Text("Manufacturer: \(plane.manufacturer)") }
                Text(plane.engine).foregroundStyle(.secondary)
                HStack {
                    meterDisplay("Hobbs", plane.hobbs)
                    Spacer()
                    meterDisplay("Tach", plane.tach)
                }
                Button("Update Aircraft Hours") { addHours = true }
                    .buttonStyle(.borderedProminent)
                Button { editAircraft = true } label: {
                    Label("Edit Aircraft", systemImage: "pencil")
                }
                }
            } header: {
                Button { withAnimation { aircraftExpanded.toggle() } } label: {
                    HStack {
                        Label("Aircraft", systemImage: "airplane")
                        Spacer()
                        Image(systemName: aircraftExpanded ? "chevron.up" : "chevron.down")
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Aircraft, " + (aircraftExpanded ? "collapse" : "expand"))
            }
            Section {
                if fuelExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(format: "%.1f / %.1f usable gal", total, capacity)).font(.title2.bold())
                    ProgressView(value: total, total: max(capacity, 0.01))
                    Text("Estimate only — verify fuel physically before flight.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(planeTanks) { tank in
                    Button {
                        selectedTank = tank
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(tank.name).font(.headline)
                                Spacer()
                                Text(String(format: "%.1f / %.1f gal", tank.estimatedGallons, tank.usableCapacity))
                                    .monospacedDigit()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                            if !tank.fuelType.isEmpty {
                                Text("Fuel type: \(tank.fuelType)").font(.caption).foregroundStyle(.secondary)
                            }
                            ProgressView(value: tank.estimatedGallons, total: max(tank.usableCapacity, 0.01))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button { addTank = true } label: { Label("Add Fuel Tank", systemImage: "plus") }
                if !planeTanks.isEmpty {
                    HStack {
                        Button("Refuel") { fuelAction = .refuel }
                        Spacer()
                        Button("Fuel Used") { fuelAction = .used }
                    }
                    HStack {
                        Button("Set Measured") { fuelAction = .adjustment }
                        Spacer()
                        if planeTanks.count > 1 {
                            Button("Transfer") { fuelAction = .transfer }
                        }
                    }
                }
            
                }
            } header: {
                Button { withAnimation { fuelExpanded.toggle() } } label: {
                    HStack {
                        Label("Fuel", systemImage: "fuelpump")
                        Spacer()
                        Image(systemName: fuelExpanded ? "chevron.up" : "chevron.down")
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fuel, " + (fuelExpanded ? "collapse" : "expand"))
            }
            Section {
                if maintenanceExpanded {
                ForEach(planeTasks) { task in
                    VStack(alignment: .leading, spacing: 6) {
                        Button { editingTask = task } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(task.name).font(.headline)
                                    Text("Due: \(task.dueDescription)").font(.subheadline)
                                    if task.resetLandingsOnCompletion == true {
                                        Text("Landings since service: \(max(0, lifetimeLandings - (task.landingBaseline ?? (plane.startingLandings ?? 0))))")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    if task.usesDate, let recurrence = task.repeatDescription {
                                        Text(recurrence).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Text(task.isOverdue(hobbs: plane.hobbs, tach: plane.tach) ? "OVERDUE / DUE" :
                             task.isDueSoon(hobbs: plane.hobbs, tach: plane.tach) ? "DUE SOON" : "Scheduled")
                            .foregroundStyle(task.isOverdue(hobbs: plane.hobbs, tach: plane.tach) ? .red :
                                             task.isDueSoon(hobbs: plane.hobbs, tach: plane.tach) ? .orange : .green)
                        Button("Mark Completed") { complete(task, plane: plane) }.buttonStyle(.bordered)
                    }
                }
                Button { addTask = true } label: { Label("Add Maintenance Schedule", systemImage: "plus") }
            
                }
            } header: {
                Button { withAnimation { maintenanceExpanded.toggle() } } label: {
                    HStack {
                        Label("Maintenance", systemImage: "wrench.and.screwdriver")
                        Spacer()
                        Image(systemName: maintenanceExpanded ? "chevron.up" : "chevron.down")
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Maintenance, " + (maintenanceExpanded ? "collapse" : "expand"))
            }
            Section {
                if flightLogExpanded {
                Button { addFlight = true } label: { Label("Log Flight (Hobbs, Tach, Fuel, Notes, Squawks)", systemImage: "airplane.departure") }
                NavigationLink("Search Flight Notes & History") { FlightHistoryView(aircraft: plane) }
                Button { addSquawk = true } label: { Label("Report Squawk (No Flight Required)", systemImage: "exclamationmark.bubble") }
                NavigationLink("Squawk Log (\(openSquawks.count) open)") { SquawkListView(aircraft: plane) }
            
                }
            } header: {
                Button { withAnimation { flightLogExpanded.toggle() } } label: {
                    HStack {
                        Label("Flight Log", systemImage: "airplane.departure")
                        Spacer()
                        Image(systemName: flightLogExpanded ? "chevron.up" : "chevron.down")
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Flight Log, " + (flightLogExpanded ? "collapse" : "expand"))
            }
            Section {
                if historyExpanded {
                    Button { withAnimation { fuelHistoryExpanded.toggle() } } label: {
                        HStack {
                            Label("Fuel History", systemImage: "clock.arrow.circlepath")
                            Spacer()
                            Image(systemName: fuelHistoryExpanded ? "chevron.up" : "chevron.down")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Fuel History, " + (fuelHistoryExpanded ? "collapse" : "expand"))
                    if fuelHistoryExpanded {
                ForEach(planeFuel) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(entry.kind.displayName).font(.headline)
                            Spacer()
                            Text(String(format: "%+.1f gal", entry.changeGallons)).monospacedDigit()
                        }
                        Text("\(entry.tankName) · \(entry.date.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundStyle(.secondary)
                        Text(String(format: "Balance after: %.1f gal", entry.balanceAfter)).font(.caption)
                        if !entry.fuelType.isEmpty { Text(entry.fuelType).font(.caption) }
                        if let price = entry.pricePerGallon {
                            Text(String(format: "$%.2f/gal", price)).font(.caption)
                        }
                        if !entry.notes.isEmpty { Text(entry.notes).font(.caption) }
                    }
                }
            
                    }
                    Button { withAnimation { meterHistoryExpanded.toggle() } } label: {
                        HStack {
                            Label("Aircraft Hours History", systemImage: "gauge.with.dots.needle.50percent")
                            Spacer()
                            Image(systemName: meterHistoryExpanded ? "chevron.up" : "chevron.down")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Aircraft Hours History, " + (meterHistoryExpanded ? "collapse" : "expand"))
                    if meterHistoryExpanded {
                ForEach(planeEntries) { entry in
                    VStack(alignment: .leading) {
                        Text(entry.date.formatted(date: .abbreviated, time: .shortened)).font(.headline)
                        Text(String(format: "Hobbs %.1f · Tach %.1f", entry.hobbs, entry.tach))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            
                    }
                    Button { withAnimation { completedMaintenanceExpanded.toggle() } } label: {
                        HStack {
                            Label("Completed Maintenance", systemImage: "checkmark.circle")
                            Spacer()
                            Image(systemName: completedMaintenanceExpanded ? "chevron.up" : "chevron.down")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Completed Maintenance, " + (completedMaintenanceExpanded ? "collapse" : "expand"))
                    if completedMaintenanceExpanded {
                ForEach(planeRecords) { record in
                    VStack(alignment: .leading) {
                        Text(record.taskName).font(.headline)
                        Text(String(format: "%.1f hours · %@", record.hours, record.date.formatted(date: .abbreviated, time: .omitted)))
                            .font(.caption)
                    }
                }
            
                    }
                }
            } header: {
                Button { withAnimation { historyExpanded.toggle() } } label: {
                    HStack {
                        Label("History", systemImage: "clock.arrow.circlepath")
                        Spacer()
                        Image(systemName: historyExpanded ? "chevron.up" : "chevron.down")
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("History, " + (historyExpanded ? "collapse" : "expand"))
            }

        }
    }

    // Aircraft UUIDs are used by related records rather than SwiftData relationships.
    // Delete those records explicitly to avoid leaving orphaned flight, fuel, or squawk data.
    private func removeAircraft() {
        let aircraftID = plane.id
        let squawkIDs = Set(squawks.filter { $0.aircraftID == aircraftID }.map(\.id))
        for photo in squawkPhotos where squawkIDs.contains(photo.squawkID) { context.delete(photo) }
        for flight in flights where flight.aircraftID == aircraftID { context.delete(flight) }
        for entry in entries where entry.aircraftID == aircraftID { context.delete(entry) }
        for task in tasks where task.aircraftID == aircraftID { context.delete(task) }
        for record in records where record.aircraftID == aircraftID { context.delete(record) }
        for tank in tanks where tank.aircraftID == aircraftID { context.delete(tank) }
        for transaction in fuelTransactions where transaction.aircraftID == aircraftID { context.delete(transaction) }
        for squawk in squawks where squawk.aircraftID == aircraftID { context.delete(squawk) }
        context.delete(plane)
        do {
            try context.save()
            editAircraft = false
            dismiss()
        } catch {
            context.rollback()
            errorMessage = "Could not remove aircraft: \(error.localizedDescription)"
        }
    }

    private func meterDisplay(_ title: String, _ value: Double) -> some View {
        VStack(alignment: .leading) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(String(format: "%.1f", value))
                .font(.title.bold()).monospacedDigit()
        }
    }

    private func complete(_ task: MaintenanceTask, plane: Aircraft) {
        let totalLandings = (plane.startingLandings ?? 0) + flights.filter { $0.aircraftID == plane.id }.reduce(0) { $0 + max(0, $1.landings ?? 0) }
        let current = task.meter == "Hobbs" ? plane.hobbs : plane.tach
        context.insert(MaintenanceRecord(aircraftID: plane.id, taskName: task.name, hours: current,
            notes: task.resetLandingsOnCompletion == true ? "Landing service counter reset at lifetime landing total \(totalLandings)." : ""))
        task.lastHours = current
        if task.resetLandingsOnCompletion == true {
            task.landingBaseline = totalLandings
        }
        if task.usesDate {
            if let recurrence = task.calendarRepeat {
                // Each task chooses its own recurrence basis. Existing records default to
                // the original scheduled due date (the v1.5 behavior).
                let baseDate = (task.repeatFromScheduledDate ?? true) ? task.dueDate : Date.now
                task.dueDate = Calendar.current.date(
                    byAdding: recurrence.unit,
                    value: recurrence.count,
                    to: baseDate
                ) ?? baseDate
            } else if task.scheduleType == "Date" {
                context.delete(task) // one-time task, keep completion in history
            } else {
                task.scheduleType = "Hours" // one-time date condition satisfied; keep hour recurrence
            }
        }
        do { try context.save() } catch { context.rollback(); errorMessage = error.localizedDescription }
    }
}

// MARK: - Edit existing aircraft
struct EditAircraftForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let aircraft: Aircraft
    let onRemove: () -> Void

    @State private var manufacturer: String
    @State private var name: String
    @State private var registration: String
    @State private var engine: String
    @State private var startingLandingsText: String
    @State private var photoData: Data?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var showingRemoveConfirmation = false
    @State private var deleteConfirmationText = ""
    @State private var errorMessage: String?

    init(aircraft: Aircraft, onRemove: @escaping () -> Void) {
        self.aircraft = aircraft
        self.onRemove = onRemove
        _manufacturer = State(initialValue: aircraft.manufacturer)
        _name = State(initialValue: aircraft.name)
        _registration = State(initialValue: aircraft.registration)
        _engine = State(initialValue: aircraft.engine)
        _startingLandingsText = State(initialValue: String(aircraft.startingLandings ?? 0))
        _photoData = State(initialValue: aircraft.photoData)
    }

    private var valid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (Int(startingLandingsText) ?? -1) >= 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Aircraft Information") {
                    LabeledContent("Manufacturer") {
                        TextField("Manufacturer", text: $manufacturer)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Model") {
                        TextField("Aircraft Model", text: $name)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Registration") {
                        TextField("N-Number", text: $registration)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Engine") {
                        TextField("Engine", text: $engine)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section("Landing Counter") {
                    TextField("Starting total landings", text: $startingLandingsText)
                        .keyboardType(.numberPad)
                    Text("This is the baseline before flights recorded in the app. Editing it changes the displayed lifetime total, but does not erase flight records.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Aircraft Photo") {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label(photoData == nil ? "Add Aircraft Photo" : "Change Aircraft Photo", systemImage: "photo")
                    }
                    if let photoData, let image = UIImage(data: photoData) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(maxHeight: 180)
                        Button("Remove Photo", role: .destructive) {
                            self.photoData = nil
                            selectedPhoto = nil
                        }
                    }
                }
                Section {
                    Button("Remove Aircraft", role: .destructive) {
                        deleteConfirmationText = ""
                        showingRemoveConfirmation = true
                    }
                } footer: {
                    Text("Removing this aircraft also permanently removes its flights, squawks, fuel history, maintenance schedules, and records.")
                }
            }
            .navigationTitle("Edit Aircraft")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!valid)
                }
            }
            .onChange(of: selectedPhoto) { _, item in
                Task {
                    guard let item else { return }
                    do {
                        if let data = try await item.loadTransferable(type: Data.self),
                           let image = UIImage(data: data),
                           let jpeg = image.jpegData(compressionQuality: 0.75) {
                            photoData = jpeg
                        } else {
                            errorMessage = "Could not read the selected image."
                        }
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
            }
            .sheet(isPresented: $showingRemoveConfirmation) {
                NavigationStack {
                    Form {
                        Section {
                            Text("This permanently deletes \(aircraft.registration.isEmpty ? aircraft.name : aircraft.registration) and all associated flights, squawks, fuel records, and maintenance history. This cannot be undone.")
                                .foregroundStyle(.secondary)
                            Text("Type **confirm** to enable aircraft deletion.")
                            TextField("Type confirm", text: $deleteConfirmationText)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        } header: {
                            Label("Permanently Remove Aircraft", systemImage: "exclamationmark.triangle")
                        }
                        Section {
                            Button("Delete Aircraft and All Associated Records", role: .destructive) {
                                guard deleteConfirmationText == "confirm" else { return }
                                showingRemoveConfirmation = false
                                onRemove()
                            }
                            .disabled(deleteConfirmationText != "confirm")
                        }
                    }
                    .navigationTitle("Confirm Deletion")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { showingRemoveConfirmation = false }
                        }
                    }
                }
            }
            .simpleError($errorMessage)
        }
    }

    private func save() {
        guard valid else { return }
        aircraft.manufacturer = manufacturer.trimmingCharacters(in: .whitespacesAndNewlines)
        aircraft.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        aircraft.registration = registration.trimmingCharacters(in: .whitespacesAndNewlines)
        aircraft.engine = engine.trimmingCharacters(in: .whitespacesAndNewlines)
        aircraft.startingLandings = Int(startingLandingsText)
        aircraft.photoData = photoData
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Aircraft and meter forms
struct AircraftForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var manufacturer = ""
    @State private var registration = ""
    @State private var engine = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photoData: Data?
    @State private var hobbsText = ""
    @State private var tachText = ""
    @State private var startingLandingsText = "0"
    private var startingLandings: Int? { Int(startingLandingsText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var hobbs: Double? { Double(hobbsText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var tach: Double? { Double(tachText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    @State private var errorMessage: String?
    var body: some View {
        NavigationStack {
            Form {
                TextField("Manufacturer", text: $manufacturer)
                TextField("Aircraft Model", text: $name)
                TextField("Registration / N-Number", text: $registration)
                TextField("Engine", text: $engine)
                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label(photoData == nil ? "Add Aircraft Photo (Optional)" : "Change Aircraft Photo", systemImage: "photo")
                }
                if let data = photoData, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 180)
                    Button("Remove Photo", role: .destructive) { photoData = nil; selectedPhoto = nil }
                }
                TextField("Current Hobbs — enter reading", text: $hobbsText).keyboardType(.decimalPad)
                TextField("Current Tach — enter reading", text: $tachText).keyboardType(.decimalPad)
                Section("Starting Landings") {
                    TextField("Starting total landings", text: $startingLandingsText).keyboardType(.numberPad)
                    Text("Enter the aircraft total to date. For a new aircraft, use 0.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Add Aircraft")
            .onChange(of: selectedPhoto) { _, item in
                Task {
                    guard let item else { return }
                    do {
                        if let data = try await item.loadTransferable(type: Data.self),
                           let image = UIImage(data: data),
                           let jpeg = image.jpegData(compressionQuality: 0.75) {
                            photoData = jpeg
                        } else { errorMessage = "Could not read the selected image." }
                    } catch { errorMessage = error.localizedDescription }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let hobbs, let tach else { return }
                        let plane = Aircraft(name: name, registration: registration, engine: engine, hobbs: hobbs, tach: tach)
                        plane.manufacturer = manufacturer.trimmingCharacters(in: .whitespacesAndNewlines)
                        plane.startingLandings = startingLandings
                        plane.photoData = photoData
                        context.insert(plane)
                        context.insert(MeterEntry(aircraftID: plane.id, hobbs: hobbs, tach: tach))
                        do { try context.save(); dismiss() }
                        catch { context.rollback(); errorMessage = error.localizedDescription }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || hobbs?.isFinite != true || tach?.isFinite != true || (hobbs ?? -1) < 0 || (tach ?? -1) < 0 || (startingLandings ?? -1) < 0)
                }
            }
            .simpleError($errorMessage)
        }
    }
}

struct HoursForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let aircraft: Aircraft
    @State private var hobbs: Double
    @State private var tach: Double
    @State private var errorMessage: String?
    init(aircraft: Aircraft) {
        self.aircraft = aircraft
        _hobbs = State(initialValue: aircraft.hobbs)
        _tach = State(initialValue: aircraft.tach)
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Current Meter Readings") {
                    TextField("Hobbs", value: $hobbs, format: .number).keyboardType(.decimalPad)
                    TextField("Tach", value: $tach, format: .number).keyboardType(.decimalPad)
                }
                Section("Added Time") {
                    Text(String(format: "Hobbs +%.1f hours", hobbs - aircraft.hobbs))
                    Text(String(format: "Tach +%.1f hours", tach - aircraft.tach))
                }
            }
            .navigationTitle("Update Hours")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        aircraft.hobbs = hobbs; aircraft.tach = tach
                        context.insert(MeterEntry(aircraftID: aircraft.id, hobbs: hobbs, tach: tach))
                        do { try context.save(); dismiss() }
                        catch { context.rollback(); errorMessage = error.localizedDescription }
                    }
                    .disabled(!hobbs.isFinite || !tach.isFinite || hobbs < aircraft.hobbs || tach < aircraft.tach)
                }
            }
            .simpleError($errorMessage)
        }
    }
}

struct TaskForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let aircraft: Aircraft
    var existingTask: MaintenanceTask? = nil
    @State private var showDeleteConfirmation = false
    @State private var name = ""
    @State private var scheduleType = "Hours"
    @State private var meter = "Tach"
    @State private var intervalText = ""
    @State private var lastHoursText = ""
    @State private var reminderText = ""
    @State private var dueDate = Date.now
    @State private var repeatUnit = "Months"
    @State private var repeatCountText = "12"
    @State private var repeats = true
    @State private var repeatFromScheduledDate = true
    @State private var resetLandingsOnCompletion = false
    @State private var reminderDays = 30
    @State private var errorMessage: String?
    private var intervalValue: Double? { Double(intervalText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var lastHoursValue: Double? { Double(lastHoursText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var repeatCountValue: Int? {
        guard let count = Int(repeatCountText.trimmingCharacters(in: .whitespacesAndNewlines)), count > 0 else { return nil }
        return count
    }
    private var validCalendarRepeat: Bool {
        guard scheduleType != "Hours", repeats else { return true }
        guard let count = repeatCountValue else { return false }
        switch repeatUnit {
        case "Days": return count <= 36500
        case "Weeks": return count <= 5200
        case "Months": return count <= 1200
        case "Years": return count <= 100
        default: return false
        }
    }
    private var reminderValue: Double {
        reminderText.isEmpty ? 0 : (Double(reminderText) ?? .nan)
    }
    private var validHours: Bool {
        guard let intervalValue, let lastHoursValue else { return false }
        return intervalValue.isFinite && intervalValue > 0 &&
               lastHoursValue.isFinite && lastHoursValue >= 0 &&
               reminderValue.isFinite && reminderValue >= 0
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Maintenance Item") {
                    TextField("Name (e.g. Condition Inspection)", text: $name)
                    Picker("Schedule Type", selection: $scheduleType) {
                        Text("Flight Hours").tag("Hours")
                        Text("Calendar Date").tag("Date")
                        Text("Hours or Date (first due)").tag("Both")
                    }
                }
                if scheduleType != "Date" {
                    Section("Hour-Based Schedule") {
                        Picker("Meter", selection: $meter) {
                            Text("Tach").tag("Tach")
                            Text("Hobbs").tag("Hobbs")
                        }
                        TextField("Interval (hours) — e.g. 25", text: $intervalText).keyboardType(.decimalPad)
                        TextField("Last Completed At — meter reading", text: $lastHoursText).keyboardType(.decimalPad)
                        TextField("Remind Before (hours) — optional", text: $reminderText).keyboardType(.decimalPad)
                    }
                }
                if scheduleType != "Hours" {
                    Section("Calendar Schedule") {
                        DatePicker("Next Due Date", selection: $dueDate, displayedComponents: .date)
                        Toggle("Repeat After Completion", isOn: $repeats)
                        if repeats {
                            HStack {
                                Text("Every")
                                TextField("Interval", text: $repeatCountText)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.trailing)
                                    .accessibilityLabel("Repeat interval")
                                Picker("Unit", selection: $repeatUnit) {
                                    Text("Days").tag("Days")
                                    Text("Weeks").tag("Weeks")
                                    Text("Months").tag("Months")
                                    Text("Years").tag("Years")
                                }
                                .labelsHidden()
                            }
                            if !validCalendarRepeat {
                                Text("Enter a valid positive repeat interval.")
                                    .font(.caption).foregroundStyle(.red)
                            }
                            Toggle("Base next due date on original due date", isOn: $repeatFromScheduledDate)
                            Text(repeatFromScheduledDate
                                 ? "Uses the previous scheduled due date, even if maintenance is completed early or late."
                                 : "Uses the actual date the maintenance is marked complete.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Stepper("Remind \(reminderDays) days before", value: $reminderDays, in: 0...365)
                    }
                }
                Section("Landing Counter") {
                    Toggle("Reset landings since service when completed", isOn: $resetLandingsOnCompletion)
                    Text("Resets this maintenance item’s landings-since-service counter to 0 when marked completed. The aircraft’s lifetime landing total is not changed. Useful for tire replacement, rotation or brakes.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Next Due") {
                    if scheduleType != "Date" {
                        if let intervalValue, let lastHoursValue, validHours {
                            Text(String(format: "%.1f %@ hours", lastHoursValue + intervalValue, meter))
                        } else {
                            Text("Enter interval and last completed reading").foregroundStyle(.secondary)
                        }
                    }
                    if scheduleType != "Hours" { Text(dueDate, style: .date) }
                    if scheduleType == "Both" { Text("Whichever comes first").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle(existingTask == nil ? "Add Maintenance" : "Edit Maintenance")
            .onAppear {
                guard let task = existingTask else { return }
                name = task.name
                scheduleType = task.scheduleType
                meter = task.meter
                intervalText = task.usesHours ? String(task.interval) : ""
                lastHoursText = task.usesHours ? String(task.lastHours) : ""
                reminderText = task.usesHours ? String(task.reminderHours) : ""
                dueDate = task.dueDate
                repeats = task.calendarRepeat != nil
                repeatFromScheduledDate = task.repeatFromScheduledDate ?? true
                resetLandingsOnCompletion = task.resetLandingsOnCompletion ?? false
                repeatUnit = task.repeatUnit ?? "Months"
                repeatCountText = String(task.repeatCount ?? max(1, task.repeatMonths))
                reminderDays = task.reminderDays
            }
            .sheet(isPresented: $showDeleteConfirmation) {
                if let task = existingTask {
                    TypedDeleteConfirmation(
                        itemName: task.name,
                        itemKind: "maintenance schedule",
                        explanation: "This removes the schedule, but keeps completed maintenance records in history.",
                        onConfirm: {
                            context.delete(task)
                            do { try context.save(); showDeleteConfirmation = false; dismiss() }
                            catch { context.rollback(); errorMessage = error.localizedDescription }
                        },
                        onCancel: { showDeleteConfirmation = false }
                    )
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if existingTask != nil {
                    ToolbarItem(placement: .bottomBar) {
                        Button("Delete Schedule", role: .destructive) { showDeleteConfirmation = true }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let task = existingTask ?? MaintenanceTask(aircraftID: aircraft.id, name: name, meter: meter,
                            interval: intervalValue ?? 0, lastHours: lastHoursValue ?? 0, reminderHours: reminderValue)
                        task.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        task.meter = meter
                        task.interval = intervalValue ?? 0
                        task.lastHours = lastHoursValue ?? 0
                        task.reminderHours = reminderValue
                        task.scheduleType = scheduleType
                        task.dueDate = dueDate
                        task.repeatUnit = (scheduleType != "Hours" && repeats) ? repeatUnit : nil
                        task.repeatCount = (scheduleType != "Hours" && repeats) ? repeatCountValue : nil
                        task.repeatFromScheduledDate = (scheduleType != "Hours" && repeats) ? repeatFromScheduledDate : nil
                        // Maintain the legacy field so older monthly schedules and new schedules coexist.
                        task.repeatMonths = (scheduleType != "Hours" && repeats && repeatUnit == "Months") ? (repeatCountValue ?? 0) : 0
                        task.reminderDays = reminderDays
                        task.resetLandingsOnCompletion = resetLandingsOnCompletion
                        if existingTask == nil { context.insert(task) }
                        do { try context.save(); dismiss() }
                        catch { context.rollback(); errorMessage = error.localizedDescription }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                              (scheduleType != "Date" && !validHours) || !validCalendarRepeat)
                }
            }
            .simpleError($errorMessage)
        }
    }
}

// Fuel tank editing and removal are only accessible from an aircraft's Fuel section.
struct FuelTankDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let tank: FuelTank
    let onDelete: () -> Void

    @State private var name = ""
    @State private var capacityText = ""
    @State private var estimatedText = ""
    @State private var fuelType = ""
    @State private var confirmDelete = false
    @State private var errorMessage: String?

    private var capacity: Double? {
        Double(capacityText.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    private var estimated: Double? {
        Double(estimatedText.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    private var valid: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let capacity, capacity.isFinite, capacity > 0,
              let estimated, estimated.isFinite, estimated >= 0 else { return false }
        return estimated <= capacity
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Edit Fuel Tank") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Tank Name").font(.subheadline).foregroundStyle(.secondary)
                        TextField("Enter tank name", text: $name)
                            .textInputAutocapitalization(.words)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Usable Tank Capacity (gallons)").font(.subheadline).foregroundStyle(.secondary)
                        TextField("Enter capacity", text: $capacityText)
                            .keyboardType(.decimalPad)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Existing / Estimated Fuel (gallons)").font(.subheadline).foregroundStyle(.secondary)
                        TextField("Enter current fuel quantity", text: $estimatedText)
                            .keyboardType(.decimalPad)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Fuel Type").font(.subheadline).foregroundStyle(.secondary)
                        TextField("e.g. 100LL, UL94, Mogas (optional)", text: $fuelType)
                    }
                    Text("Estimated fuel cannot exceed usable capacity. Verify actual fuel physically before flight.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label("Remove Tank", systemImage: "trash")
                    }
                } footer: {
                    Text("Removing a tank retains its existing fuel transaction history.")
                }
            }
            .navigationTitle("Fuel Tank Details")
            .onAppear {
                name = tank.name
                capacityText = String(tank.usableCapacity)
                estimatedText = String(tank.estimatedGallons)
                fuelType = tank.fuelType
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save Changes") { saveChanges() }.disabled(!valid)
                }
            }
            .sheet(isPresented: $confirmDelete) {
                TypedDeleteConfirmation(
                    itemName: tank.name,
                    itemKind: "fuel tank",
                    explanation: "This permanently removes the tank and its current estimated fuel balance. Existing fuel transaction history is retained.",
                    onConfirm: {
                        confirmDelete = false
                        onDelete()
                    },
                    onCancel: { confirmDelete = false }
                )
            }
            .simpleError($errorMessage)
        }
    }

    private func saveChanges() {
        guard valid, let capacity, let estimated else { return }
        let oldName = tank.name
        let oldEstimated = tank.estimatedGallons
        tank.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        tank.usableCapacity = capacity
        tank.estimatedGallons = estimated
        tank.fuelType = fuelType.trimmingCharacters(in: .whitespacesAndNewlines)

        if abs(estimated - oldEstimated) > 0.000001 {
            context.insert(FuelTransaction(
                aircraftID: tank.aircraftID,
                tank: tank,
                kind: "adjustment",
                changeGallons: estimated - oldEstimated,
                balanceAfter: estimated,
                fuelType: tank.fuelType,
                notes: "Manual fuel tank edit (previous tank name: \(oldName))"
            ))
        }
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            errorMessage = error.localizedDescription
        }
    }
}

// Reusable, explicit typed confirmation for destructive actions.
// Only the exact word CONFIRM (case-insensitive) enables deletion.
struct TypedDeleteConfirmation: View {
    let itemName: String
    let itemKind: String
    let explanation: String
    let onConfirm: () -> Void
    let onCancel: () -> Void
    @State private var confirmationText = ""

    private var isConfirmed: Bool {
        confirmationText.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased() == "CONFIRM"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Delete \(itemKind)?") {
                    Text("You are about to delete: \(itemName)")
                        .font(.headline)
                    Text(explanation)
                        .foregroundStyle(.secondary)
                    Text("To continue, type CONFIRM in the field below.")
                        .font(.subheadline.bold())
                    TextField("Type CONFIRM", text: $confirmationText)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
                Section {
                    Button("Permanently Delete", role: .destructive, action: onConfirm)
                        .disabled(!isConfirmed)
                }
            }
            .navigationTitle("Confirm Deletion")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
            }
        }
    }
}

// MARK: - Fuel forms
struct TankForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let aircraft: Aircraft
    var allowMultiple = false
    @State private var addedCount = 0
    @State private var name = ""
    @State private var capacityText = ""
    @State private var startingFuelText = ""
    @State private var fuelType = ""
    @State private var errorMessage: String?
    private var capacity: Double? { Double(capacityText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var startingFuel: Double? { Double(startingFuelText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var validFuel: Bool {
        guard let capacity, capacity.isFinite, capacity > 0 else { return false }
        guard let startingFuel, startingFuel.isFinite, startingFuel >= 0 else { return false }
        return startingFuel <= capacity
    }
    var body: some View {
        NavigationStack {
            Form {
                TextField("Tank Name (e.g. Left)", text: $name)
                TextField("Usable Capacity (gal) — e.g. 15", text: $capacityText).keyboardType(.decimalPad)
                TextField("Measured Starting Fuel (gal) — e.g. 10", text: $startingFuelText).keyboardType(.decimalPad)
                TextField("Fuel Type (optional, e.g. 100LL, UL94, Mogas)", text: $fuelType)
                Text("Use usable capacity, not total tank capacity. Starting fuel should be physically verified.")
                    .font(.caption).foregroundStyle(.secondary)
                if allowMultiple && addedCount > 0 {
                    Text("\(addedCount) tank(s) added. Add another or tap Done.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if allowMultiple {
                    Button("Save Tank & Add Another") { saveTank(keepOpen: true) }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !validFuel)
                }
            }
            .navigationTitle("Add Fuel Tank")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(allowMultiple && addedCount > 0 ? "Done" : "Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveTank(keepOpen: false) }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !validFuel)
                }
            }
            .simpleError($errorMessage)
        }
    }

    private func saveTank(keepOpen: Bool) {
        guard let capacity, let startingFuel, validFuel else { return }
        let tank = FuelTank(aircraftID: aircraft.id, name: name, usableCapacity: capacity,
                            estimatedGallons: startingFuel,
                            fuelType: fuelType.trimmingCharacters(in: .whitespacesAndNewlines))
        context.insert(tank)
        context.insert(FuelTransaction(aircraftID: aircraft.id, tank: tank, kind: "adjustment",
                                       changeGallons: startingFuel, balanceAfter: startingFuel,
                                       fuelType: tank.fuelType, notes: "Initial measured fuel quantity"))
        do {
            try context.save()
            if keepOpen {
                addedCount += 1
                name = ""
                capacityText = ""
                startingFuelText = ""
                // Keep the fuel type for convenience when adding similar tanks.
            } else { dismiss() }
        } catch { context.rollback(); errorMessage = error.localizedDescription }
    }
}

enum FuelAction: String, Identifiable {
    case refuel, used, adjustment, transfer
    var id: String { rawValue }
    var title: String {
        switch self {
        case .refuel: "Refuel"
        case .used: "Fuel Used"
        case .adjustment: "Set Measured Fuel"
        case .transfer: "Transfer Fuel"
        }
    }
}

extension String {
    var displayName: String {
        switch self {
        case "refuel": "Refueled"
        case "used": "Fuel Used"
        case "adjustment": "Measured Adjustment"
        case "transferIn": "Transfer In"
        case "transferOut": "Transfer Out"
        default: self
        }
    }
}

// A refuel can include multiple tanks in one save. Other fuel operations retain
// their original single-source behavior.
struct FuelEntryForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let aircraft: Aircraft
    let action: FuelAction
    @Query private var allTanks: [FuelTank]
    @State private var showingAddTank = false
    private var availableTanks: [FuelTank] {
        allTanks.filter { $0.aircraftID == aircraft.id }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @State private var tankID: UUID?
    @State private var destinationID: UUID?
    @State private var amountText = ""
    @State private var notes = ""
    @State private var errorMessage: String?

    // Refueling inputs are keyed by tank so changing the selected tanks
    // doesn't discard entries. Numeric fields deliberately start blank.
    @State private var selectedTankIDs: Set<UUID> = []
    @State private var refuelAmounts: [UUID: String] = [:]
    @State private var refuelTypes: [UUID: String] = [:]
    @State private var refuelPrices: [UUID: String] = [:]

    private var amount: Double? { Double(amountText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var source: FuelTank? { availableTanks.first { $0.id == tankID } ?? availableTanks.first }
    private var destination: FuelTank? { availableTanks.first { $0.id == destinationID } }
    private var selectedTanks: [FuelTank] {
        availableTanks.filter { selectedTankIDs.contains($0.id) }
    }

    private func refuelAmount(_ tank: FuelTank) -> Double? {
        Double((refuelAmounts[tank.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
    }
    private func refuelPrice(_ tank: FuelTank) -> Double? {
        let value = (refuelPrices[tank.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? 0 : Double(value)
    }
    private var validRefuel: Bool {
        guard !selectedTanks.isEmpty else { return false }
        return selectedTanks.allSatisfy { tank in
            guard let gallons = refuelAmount(tank), gallons.isFinite, gallons > 0,
                  let price = refuelPrice(tank), price.isFinite, price >= 0 else { return false }
            return tank.estimatedGallons + gallons <= tank.usableCapacity + 0.000001
        }
    }
    private var valid: Bool {
        if action == .refuel { return validRefuel }
        guard let source, let amount, amount.isFinite, amount >= 0 else { return false }
        switch action {
        case .refuel: return validRefuel
        case .used: return amount > 0 && amount <= source.estimatedGallons + 0.000001
        case .adjustment: return amount <= source.usableCapacity
        case .transfer:
            guard let destination, destination.id != source.id else { return false }
            return amount > 0 && amount <= source.estimatedGallons + 0.000001 &&
                   destination.estimatedGallons + amount <= destination.usableCapacity + 0.000001
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if action == .refuel {
                    Section {
                        Text("Select every tank you want to refuel. Enter the gallons added for each selected tank.")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(availableTanks) { tank in
                            Toggle(tank.name, isOn: Binding(
                                get: { selectedTankIDs.contains(tank.id) },
                                set: { isSelected in
                                    if isSelected {
                                        selectedTankIDs.insert(tank.id)
                                        if refuelTypes[tank.id] == nil {
                                            refuelTypes[tank.id] = tank.fuelType
                                        }
                                    } else {
                                        selectedTankIDs.remove(tank.id)
                                    }
                                }
                            ))
                        }
                        Button {
                            showingAddTank = true
                        } label: {
                            Label("Add More Fuel Tanks", systemImage: "plus.circle")
                        }
                    } header: {
                        Text("Tanks to Refuel")
                    }
                    ForEach(selectedTanks) { tank in
                        Section(tank.name) {
                            Text(String(format: "Current estimated fuel: %.1f / %.1f gal",
                                        tank.estimatedGallons, tank.usableCapacity))
                                .font(.caption).foregroundStyle(.secondary)
                            TextField("Gallons Added", text: Binding(
                                get: { refuelAmounts[tank.id] ?? "" },
                                set: { refuelAmounts[tank.id] = $0 }
                            ))
                            .keyboardType(.decimalPad)
                            TextField("Fuel Type (optional)", text: Binding(
                                get: { refuelTypes[tank.id] ?? tank.fuelType },
                                set: { refuelTypes[tank.id] = $0 }
                            ))
                            TextField("Price per Gallon (optional)", text: Binding(
                                get: { refuelPrices[tank.id] ?? "" },
                                set: { refuelPrices[tank.id] = $0 }
                            ))
                            .keyboardType(.decimalPad)
                        }
                    }
                    if !selectedTanks.isEmpty {
                        let total = selectedTanks.reduce(0.0) { $0 + (refuelAmount($1) ?? 0) }
                        Text(String(format: "Total fuel added: %.2f gal", total))
                    }
                } else {
                    Picker("Tank", selection: $tankID) {
                        Text("Select Tank").tag(Optional<UUID>.none)
                        ForEach(availableTanks) { tank in
                            Text(tank.name).tag(Optional(tank.id))
                        }
                    }
                    if action == .transfer {
                        Picker("Destination Tank", selection: $destinationID) {
                            Text("Select Destination").tag(Optional<UUID>.none)
                            ForEach(availableTanks) { tank in
                                Text(tank.name).tag(Optional(tank.id))
                            }
                        }
                    }
                    TextField(action == .adjustment ? "New Measured Quantity (gal)" : "Gallons", text: $amountText)
                        .keyboardType(.decimalPad)
                    if let source {
                        Section("Estimated Current Fuel") {
                            Text(String(format: "%@: %.1f / %.1f gal",
                                        source.name, source.estimatedGallons, source.usableCapacity))
                            if action == .transfer, let destination {
                                Text(String(format: "%@: %.1f / %.1f gal",
                                            destination.name, destination.estimatedGallons, destination.usableCapacity))
                            }
                        }
                    }
                }
                TextField("Notes (optional)", text: $notes, axis: .vertical)
                Text("Fuel values are estimates. Verify usable fuel physically before flight.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .navigationTitle(action.title)
            .onAppear {
                if tankID == nil { tankID = availableTanks.first?.id }
                // Keep fuel types synced to their saved tank values until edited.
                for tank in availableTanks where refuelTypes[tank.id] == nil {
                    refuelTypes[tank.id] = tank.fuelType
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveFuel() }.disabled(!valid)
                }
            }
            .sheet(isPresented: $showingAddTank) {
                TankForm(aircraft: aircraft, allowMultiple: true)
            }
            .simpleError($errorMessage)
        }
    }

    private func saveFuel() {
        guard valid else { return }
        if action == .refuel {
            // One transaction per tank, committed together as one refueling event.
            let eventID = UUID()
            for tank in selectedTanks {
                guard let gallons = refuelAmount(tank) else { return }
                tank.estimatedGallons += gallons
                let enteredType = (refuelTypes[tank.id] ?? tank.fuelType)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !enteredType.isEmpty { tank.fuelType = enteredType }
                let price = refuelPrice(tank) ?? 0
                context.insert(FuelTransaction(
                    aircraftID: aircraft.id, tank: tank, kind: "refuel",
                    changeGallons: gallons, balanceAfter: tank.estimatedGallons,
                    fuelType: tank.fuelType, pricePerGallon: price > 0 ? price : nil,
                    notes: notes, relatedID: eventID
                ))
            }
        } else {
            guard let source, let amount else { return }
            let old = source.estimatedGallons
            let delta: Double
            let kind: String
            switch action {
            case .refuel: return
            case .used: delta = -amount; kind = "used"
            case .adjustment: delta = amount - old; kind = "adjustment"
            case .transfer: delta = -amount; kind = "transferOut"
            }
            source.estimatedGallons = max(0, old + delta)
            let transferID = action == .transfer ? UUID() : nil
            context.insert(FuelTransaction(aircraftID: aircraft.id, tank: source, kind: kind,
                                           changeGallons: delta, balanceAfter: source.estimatedGallons,
                                           notes: notes, relatedID: transferID))
            if action == .transfer, let destination {
                destination.estimatedGallons += amount
                if destination.fuelType.isEmpty { destination.fuelType = source.fuelType }
                context.insert(FuelTransaction(aircraftID: aircraft.id, tank: destination, kind: "transferIn",
                                               changeGallons: amount, balanceAfter: destination.estimatedGallons,
                                               fuelType: destination.fuelType, notes: notes, relatedID: transferID))
            }
        }
        do { try context.save(); dismiss() }
        catch { context.rollback(); errorMessage = error.localizedDescription }
    }
}

private extension View {
    func simpleError(_ message: Binding<String?>) -> some View {
        alert("Save Error", isPresented: Binding(get: { message.wrappedValue != nil },
                                                 set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK") { message.wrappedValue = nil }
        } message: { Text(message.wrappedValue ?? "") }
    }
}
