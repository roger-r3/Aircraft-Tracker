import SwiftUI
import SwiftData
import PhotosUI
import UIKit

@Model final class FlightEntry {
    var id: UUID
    var aircraftID: UUID
    var date: Date
    var startHobbs: Double
    var endHobbs: Double
    var startTach: Double
    var endTach: Double
    var fuelUsed: Double
    var fuelMode: String
    var landings: Int? = nil // nil for flights created before v1.7
    var notes: String
    init(aircraftID: UUID, date: Date, startHobbs: Double, endHobbs: Double,
         startTach: Double, endTach: Double, fuelUsed: Double, fuelMode: String, notes: String) {
        self.id = UUID(); self.aircraftID = aircraftID; self.date = date
        self.startHobbs = startHobbs; self.endHobbs = endHobbs
        self.startTach = startTach; self.endTach = endTach
        self.fuelUsed = fuelUsed; self.fuelMode = fuelMode; self.notes = notes
    }
}

@Model final class Squawk {
    var id: UUID
    var aircraftID: UUID
    var flightID: UUID?
    var created: Date
    var title: String
    var details: String
    var priority: String
    var status: String
    var resolutionNotes: String
    var resolvedAt: Date?
    var correctedBy: String
    var correctionDate: Date?
    init(aircraftID: UUID, flightID: UUID?, title: String, details: String, priority: String) {
        self.id = UUID(); self.aircraftID = aircraftID; self.flightID = flightID; self.created = Date()
        self.title = title; self.details = details; self.priority = priority
        self.status = "Open"; self.resolutionNotes = ""; self.resolvedAt = nil
        self.correctedBy = ""; self.correctionDate = nil
    }
}

struct SquawkDraft: Identifiable {
    let id = UUID()
    var title: String
    var details: String
    var priority: String
}

struct FlightLogForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let aircraft: Aircraft
    let tanks: [FuelTank]

    @State private var date = Date()
    @State private var hobbsText = ""
    @State private var tachText = ""
    @State private var fuelMode = "total"
    @State private var totalUsedText = ""
    @State private var landingsText = "1"
    @State private var perTankText: [UUID: String] = [:]
    @State private var notes = ""
    @State private var draftSquawks: [SquawkDraft] = []
    @State private var squawkTitle = ""
    @State private var squawkDetails = ""
    @State private var priority = "Medium"
    @State private var errorMessage: String?

    init(aircraft: Aircraft, tanks: [FuelTank]) {
        self.aircraft = aircraft; self.tanks = tanks.sorted { $0.name < $1.name }
    }

    private var hobbs: Double? { Double(hobbsText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    // An ending Tach reading is required for every logged flight.
    private var tach: Double? { Double(tachText.trimmingCharacters(in: .whitespacesAndNewlines)) }

    // Empty fuel fields represent zero consumption. Any non-empty entry must be a valid number.
    private func fuelAmount(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? 0 : Double(trimmed)
    }
    private var landingCount: Int? { Int(landingsText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var totalUsed: Double { fuelAmount(totalUsedText) ?? .nan }
    private var validFuelEntries: Bool {
        if fuelMode == "total" {
            guard let amount = fuelAmount(totalUsedText) else { return false }
            return amount.isFinite && amount >= 0
        }
        return tanks.allSatisfy { tank in
            guard let amount = fuelAmount(perTankText[tank.id] ?? "") else { return false }
            return amount.isFinite && amount >= 0
        }
    }

    private var allocations: [(FuelTank, Double)] {
        if fuelMode == "perTank" {
            return tanks.map { ($0, fuelAmount(perTankText[$0.id] ?? "") ?? .nan) }
        }
        // Total mode: allocate proportionally to the current estimated fuel in each tank.
        // This is only an estimate; it does not infer which tank actually supplied fuel.
        let available = tanks.reduce(0.0) { $0 + $1.estimatedGallons }
        return tanks.map { ($0, available > 0 ? totalUsed * $0.estimatedGallons / available : 0) }
    }
    private var used: Double { fuelMode == "total" ? totalUsed : allocations.reduce(0) { $0 + $1.1 } }
    // Each message describes one problem that prevents saving, and updates
    // automatically as the user edits the form.
    private var validationMessages: [String] {
        var messages: [String] = []
        if let hobbs {
            if !hobbs.isFinite || hobbs < 0 {
                messages.append("Ending Hobbs must be a valid nonnegative number.")
            } else if hobbs < aircraft.hobbs {
                messages.append(String(format: "Ending Hobbs cannot be below the current reading (%.1f).", aircraft.hobbs))
            }
        } else {
            messages.append("Enter a valid ending Hobbs reading.")
        }

        if tachText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append("Enter an ending Tach reading to log this flight.")
        } else if let tach {
            if !tach.isFinite || tach < 0 {
                messages.append("Ending Tach must be a valid nonnegative number.")
            } else if tach < aircraft.tach {
                messages.append(String(format: "Ending Tach cannot be below the current reading (%.1f).", aircraft.tach))
            }
        } else {
            messages.append("Enter a valid numeric ending Tach reading.")
        }

        if landingCount == nil || (landingCount ?? -1) < 0 {
            messages.append("Enter a valid number of landings (zero or more).")
        }
        if !validFuelEntries || !used.isFinite || used < 0 {
            messages.append("Enter valid, nonnegative fuel quantities.")
        } else if tanks.isEmpty && used > 0 {
            messages.append("Add a fuel tank before recording fuel consumption.")
        } else if fuelMode == "total" && used > tanks.reduce(0.0, { $0 + $1.estimatedGallons }) + 0.000001 {
            messages.append("Fuel consumed exceeds the estimated fuel available.")
        } else if let tank = allocations.first(where: {
            !$0.1.isFinite || $0.1 < 0 || $0.1 > $0.0.estimatedGallons + 0.000001
        }) {
            messages.append("Fuel used in \(tank.0.name) exceeds its available estimate or is invalid.")
        }

        if !squawkDetails.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
           squawkTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append("Enter a squawk title or clear the squawk description.")
        }
        return messages
    }
    private var valid: Bool { validationMessages.isEmpty }

    var body: some View {
        NavigationStack {
            Form {
                Section("Flight") {
                    DatePicker("Flight date", selection: $date, in: ...Date(), displayedComponents: .date)
                    TextField("Ending Hobbs — enter reading", text: $hobbsText).keyboardType(.decimalPad)
                    Text(hobbs.map { String(format: "Previous Hobbs %.1f · Added %.1f", aircraft.hobbs, $0 - aircraft.hobbs) } ?? String(format: "Previous Hobbs %.1f", aircraft.hobbs))
                        .font(.caption).foregroundStyle(.secondary)
                    TextField("Ending Tach — required", text: $tachText).keyboardType(.decimalPad)
                    Text(tach.map { String(format: "Previous Tach %.1f · Added %.1f", aircraft.tach, $0 - aircraft.tach) } ?? String(format: "Previous Tach %.1f", aircraft.tach))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Fuel consumed (gallons)") {
                    Picker("Entry method", selection: $fuelMode) {
                        Text("Total used").tag("total")
                        Text("By tank").tag("perTank")
                    }.pickerStyle(.segmented)
                    if fuelMode == "total" {
                        TextField("Total fuel consumed (gallons)", text: $totalUsedText)
                            .keyboardType(.decimalPad)
                        Text("Total usage is allocated proportionally to the estimated fuel in each tank. Use By tank when actual tank usage is known.")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        ForEach(tanks) { tank in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(tank.name)
                                    Text(String(format: "Estimated %.1f gal", tank.estimatedGallons))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                TextField("Gallons used", text: Binding(
                                    get: { perTankText[tank.id] ?? "" },
                                    set: { perTankText[tank.id] = $0 }
                                ))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 95)
                            }
                        }
                    }
                    Text(validFuelEntries ? String(format: "Total to deduct: %.2f gal", used) : "Enter valid fuel quantities").fontWeight(.semibold)
                    if tanks.isEmpty { Text("Add a fuel tank first to record fuel consumption.").foregroundStyle(.orange) }
                }
                Section("Landing Activity") {
                    HStack {
                        Label("Landings this flight", systemImage: "airplane.arrival")
                        Spacer()
                        TextField("Landings", text: $landingsText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                    }
                    Text("Count actual landings, including touch-and-go landings.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Flight notes") {
                    TextField("Route, weather, engine observations, etc.", text: $notes, axis: .vertical)
                        .lineLimit(3...7)
                }
                Section("Squawks for this flight") {
                    ForEach(draftSquawks) { draft in
                        HStack {
                            VStack(alignment: .leading) {
                                Text(draft.title).font(.headline)
                                Text(draft.priority).font(.caption)
                            }
                            Spacer()
                            Button(role: .destructive) { draftSquawks.removeAll { $0.id == draft.id } } label: { Image(systemName: "trash") }
                        }
                    }
                    TextField("Issue title", text: $squawkTitle)
                    TextField("Description / observations", text: $squawkDetails, axis: .vertical)
                        .lineLimit(2...5)
                    Picker("Priority", selection: $priority) {
                        ForEach(["Low", "Medium", "High", "Critical"], id: \.self) { Text($0) }
                    }
                    Button("Add Squawk to Flight") { addDraftSquawk() }
                        .disabled(squawkTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Text("Add as many squawks as needed. Any remaining typed issue will also be saved with the flight. Priority is a tracking label, not an airworthiness determination.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if !validationMessages.isEmpty {
                    Section("Please Correct") {
                        ForEach(validationMessages, id: \.self) { message in
                            Label(message, systemImage: "exclamationmark.circle")
                                .foregroundStyle(.red)
                                .font(.subheadline)
                        }
                    }
                }
            }
            .navigationTitle("Log Flight")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save Flight", action: saveFlight).disabled(!valid)
                }
            }
            .alert("Could Not Save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK") { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
    }

    private func addDraftSquawk() {
        let title = squawkTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        draftSquawks.append(SquawkDraft(title: title, details: squawkDetails, priority: priority))
        squawkTitle = ""; squawkDetails = ""; priority = "Medium"
    }

    private func saveFlight() {
        guard valid, let hobbs, let tach else { return }
        let flight = FlightEntry(aircraftID: aircraft.id, date: date,
                                 startHobbs: aircraft.hobbs, endHobbs: hobbs,
                                 startTach: aircraft.tach, endTach: tach,
                                 fuelUsed: used, fuelMode: fuelMode, notes: notes)
        flight.landings = landingCount
        context.insert(flight)
        aircraft.hobbs = hobbs
        aircraft.tach = tach
        context.insert(MeterEntry(aircraftID: aircraft.id, hobbs: hobbs, tach: tach, date: date))
        for (tank, amount) in allocations where amount > 0 {
            tank.estimatedGallons -= amount
            context.insert(FuelTransaction(aircraftID: aircraft.id, tank: tank,
                                           kind: "used", changeGallons: -amount,
                                           balanceAfter: tank.estimatedGallons,
                                           notes: "Flight fuel use", relatedID: flight.id))
        }
        var allDrafts = draftSquawks
        let trimmed = squawkTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { allDrafts.append(SquawkDraft(title: trimmed, details: squawkDetails, priority: priority)) }
        for draft in allDrafts {
            context.insert(Squawk(aircraftID: aircraft.id, flightID: flight.id,
                                  title: draft.title, details: draft.details, priority: draft.priority))
        }
        do { try context.save(); dismiss() }
        catch { context.rollback(); errorMessage = error.localizedDescription }
    }
}

struct FlightHistoryView: View {
    let aircraft: Aircraft
    @Query private var flights: [FlightEntry]
    @Query private var squawks: [Squawk]
    @State private var searchText = ""
    @State private var selectedFlightID: UUID?

    private var visibleFlights: [FlightEntry] {
        flights.filter { flight in
            guard flight.aircraftID == aircraft.id else { return false }
            let linked = squawks.filter { $0.flightID == flight.id }
            return searchText.isEmpty || flight.notes.localizedCaseInsensitiveContains(searchText) ||
                linked.contains { $0.title.localizedCaseInsensitiveContains(searchText) || $0.details.localizedCaseInsensitiveContains(searchText) }
        }.sorted { $0.date > $1.date }
    }

    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width >= 520 {
                HStack(spacing: 0) {
                    flightList(expanded: true)
                        .frame(width: min(max(geometry.size.width * 0.36, 205), 310))
                    Divider()
                    Group {
                        if let flight = visibleFlights.first(where: { $0.id == selectedFlightID }) {
                            NavigationStack {
                                FlightDetailView(aircraft: aircraft, flight: flight)
                                    .id(flight.id)
                            }
                        } else {
                            ContentUnavailableView("Select a Flight", systemImage: "airplane.departure",
                                                   description: Text("Choose a flight to see readings, notes and linked squawks."))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .onAppear { ensureSelection() }
                .onChange(of: visibleFlights.map(\.id)) { _, _ in ensureSelection() }
            } else {
                flightList(expanded: false)
            }
        }
        .navigationTitle("Flight History")
    }

    private func flightList(expanded: Bool) -> some View {
        List {
            ForEach(visibleFlights) { flight in
                Group {
                    if expanded {
                        Button { selectedFlightID = flight.id } label: { flightLabel(flight) }
                            .listRowBackground(selectedFlightID == flight.id ? Color.accentColor.opacity(0.13) : Color.clear)
                    } else {
                        NavigationLink { FlightDetailView(aircraft: aircraft, flight: flight) } label: { flightLabel(flight) }
                    }
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search notes and squawks")
        .accessibilityLabel("Flight history list")
    }

    private func flightLabel(_ flight: FlightEntry) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(flight.date, format: .dateTime.month().day().year()).font(.headline)
            Text(String(format: "Hobbs %.1f · Tach %.1f · Fuel %.1f gal", flight.endHobbs, flight.endTach, flight.fuelUsed))
                .font(.caption).foregroundStyle(.secondary)
            Text("Landings: \(flight.landings.map(String.init) ?? "Not recorded")")
                .font(.caption).foregroundStyle(.secondary)
            if !flight.notes.isEmpty { Text(flight.notes).lineLimit(3) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func ensureSelection() {
        if !visibleFlights.contains(where: { $0.id == selectedFlightID }) {
            selectedFlightID = visibleFlights.first?.id
        }
    }
}

// MARK: - Flight Details and correction workflow
struct FlightDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let aircraft: Aircraft
    let flight: FlightEntry
    @Query private var squawks: [Squawk]
    @Query private var transactions: [FuelTransaction]
    @State private var editing = false
    @State private var deleteError: String?

    var body: some View {
        List {
            Section("Flight") {
                LabeledContent("Date", value: flight.date.formatted(date: .abbreviated, time: .omitted))
            }
            Section("Readings") {
                Text(String(format: "Hobbs %.1f → %.1f (%.1f h)", flight.startHobbs, flight.endHobbs, flight.endHobbs - flight.startHobbs))
                Text(String(format: "Tach %.1f → %.1f (%.1f h)", flight.startTach, flight.endTach, flight.endTach - flight.startTach))
                Text(String(format: "Fuel used: %.2f gal", flight.fuelUsed))
                LabeledContent("Landings", value: flight.landings.map(String.init) ?? "Not recorded")
            }
            Section("Flight Notes") { Text(flight.notes.isEmpty ? "No notes" : flight.notes) }
            Section("Reported Squawks") {
                let linked = squawks.filter { $0.flightID == flight.id }
                if linked.isEmpty { Text("None") }
                ForEach(linked) { item in
                    NavigationLink {
                        SquawkDetailView(squawk: item)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(item.title).font(.headline)
                            Text("\(item.priority) · \(item.status)").font(.caption)
                        }
                    }
                }
            }
        }
        .navigationTitle("Flight Details")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit Flight") { editing = true }
            }
        }
        .sheet(isPresented: $editing) {
            EditFlightForm(aircraft: aircraft, flight: flight, onDelete: deleteFlight)
        }
        .alert("Could Not Delete Flight", isPresented: Binding(
            get: { deleteError != nil }, set: { if !$0 { deleteError = nil } }
        )) { Button("OK") { deleteError = nil } }
        message: { Text(deleteError ?? "") }
    }

    // Flight records can be removed without undoing historical fuel consumption
    // or rewinding current aircraft meter readings. Keep fuel transactions as
    // audit history and detach reported squawks so they remain actionable.
    private func deleteFlight() {
        for squawk in squawks where squawk.flightID == flight.id {
            squawk.flightID = nil
        }
        for transaction in transactions where transaction.relatedID == flight.id {
            transaction.relatedID = nil
            transaction.notes += " (Original flight record deleted)"
        }
        context.delete(flight)
        do {
            try context.save()
            editing = false
            dismiss()
        } catch {
            context.rollback()
            deleteError = error.localizedDescription
        }
    }
}

struct EditFlightForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allFlights: [FlightEntry]
    @Query private var allMeters: [MeterEntry]
    @Query private var allTanks: [FuelTank]
    let aircraft: Aircraft
    let flight: FlightEntry
    let onDelete: () -> Void

    @State private var showingDeleteConfirmation = false
    @State private var date: Date
    @State private var endingHobbs: String
    @State private var endingTach: String
    @State private var fuelUsedText: String
    @State private var landingsText: String
    @State private var notes: String
    @State private var errorMessage: String?

    init(aircraft: Aircraft, flight: FlightEntry, onDelete: @escaping () -> Void) {
        self.onDelete = onDelete
        self.aircraft = aircraft
        self.flight = flight
        _date = State(initialValue: flight.date)
        _endingHobbs = State(initialValue: String(format: "%.1f", flight.endHobbs))
        _endingTach = State(initialValue: String(format: "%.1f", flight.endTach))
        _fuelUsedText = State(initialValue: String(format: "%.2f", flight.fuelUsed))
        _landingsText = State(initialValue: flight.landings.map(String.init) ?? "0")
        _notes = State(initialValue: flight.notes)
    }

    private var hobbs: Double? { Double(endingHobbs.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var tach: Double? { Double(endingTach.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var fuel: Double? { Double(fuelUsedText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var landingCount: Int? { Int(landingsText.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var tanks: [FuelTank] {
        allTanks.filter { $0.aircraftID == aircraft.id }.sorted { $0.name < $1.name }
    }
    private var others: [FlightEntry] {
        allFlights.filter { $0.aircraftID == aircraft.id && $0.id != flight.id }
    }
    // Only the last logged flight can change the aircraft's live Hobbs/Tach totals.
    // Earlier flight corrections update historical entries but never rewind the live meters.
    private var isCurrentFlight: Bool {
        !others.contains(where: { $0.date > flight.date }) &&
        abs(aircraft.hobbs - flight.endHobbs) < 0.0001 &&
        abs(aircraft.tach - flight.endTach) < 0.0001
    }
    private var fuelDelta: Double { (fuel ?? 0) - flight.fuelUsed }

    // Record any fuel change against current tank estimates with an explicit
    // correction transaction. Earlier versions didn't link fuel deductions to flights,
    // so the original per-tank allocation cannot be reconstructed reliably.
    private var proposedFuelChanges: [(FuelTank, Double)]? {
        let delta = fuelDelta
        if abs(delta) < 0.000001 { return [] }
        var remaining = abs(delta)
        var changes: [(FuelTank, Double)] = []
        for tank in tanks {
            let room = delta > 0 ? max(0, tank.estimatedGallons) :
                max(0, tank.usableCapacity - tank.estimatedGallons)
            let amount = min(room, remaining)
            if amount > 0.000001 {
                changes.append((tank, delta > 0 ? -amount : amount))
                remaining -= amount
            }
        }
        return remaining <= 0.000001 ? changes : nil
    }

    private var warnings: [String] {
        var result: [String] = []
        if let hobbs, hobbs.isFinite, hobbs >= flight.startHobbs {
            if !isCurrentFlight && hobbs > aircraft.hobbs + 0.000001 {
                result.append("An older flight cannot exceed the aircraft's current Hobbs reading.")
            }
            if let next = others.filter({ $0.date > flight.date }).min(by: { $0.date < $1.date }),
               hobbs > next.startHobbs + 0.000001 {
                result.append("Ending Hobbs exceeds the starting reading on a later flight.")
            }
        } else {
            result.append(String(format: "Enter ending Hobbs at or above this flight's starting reading (%.1f).", flight.startHobbs))
        }
        if let tach, tach.isFinite, tach >= flight.startTach {
            if !isCurrentFlight && tach > aircraft.tach + 0.000001 {
                result.append("An older flight cannot exceed the aircraft's current Tach reading.")
            }
            if let next = others.filter({ $0.date > flight.date }).min(by: { $0.date < $1.date }),
               tach > next.startTach + 0.000001 {
                result.append("Ending Tach exceeds the starting reading on a later flight.")
            }
        } else {
            result.append(String(format: "Enter ending Tach at or above this flight's starting reading (%.1f).", flight.startTach))
        }
        if landingCount == nil || (landingCount ?? -1) < 0 {
            result.append("Enter a valid nonnegative landing count.")
        }
        if fuel == nil || !(fuel?.isFinite ?? false) || (fuel ?? -1) < 0 {
            result.append("Enter a valid, nonnegative fuel-used quantity.")
        } else if proposedFuelChanges == nil {
            result.append("The fuel correction would exceed the current fuel available or usable tank capacity. Update the tank estimates first.")
        }
        return result
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Flight Information") {
                    DatePicker("Flight date", selection: $date, in: ...Date(), displayedComponents: .date)
                    LabeledContent("Starting Hobbs") { Text(String(format: "%.1f", flight.startHobbs)) }
                    TextField("Ending Hobbs (required)", text: $endingHobbs).keyboardType(.decimalPad)
                    LabeledContent("Starting Tach") { Text(String(format: "%.1f", flight.startTach)) }
                    TextField("Ending Tach (required)", text: $endingTach).keyboardType(.decimalPad)
                    TextField("Fuel used (gallons)", text: $fuelUsedText).keyboardType(.decimalPad)
                    TextField("Landings this flight", text: $landingsText).keyboardType(.numberPad)
                }
                Section("Flight Notes") {
                    TextField("Route, weather, observations, etc.", text: $notes, axis: .vertical)
                        .lineLimit(3...7)
                }
                Section("How Corrections Work") {
                    Text(isCurrentFlight ?
                         "This is the latest flight recorded in the aircraft's current meters. Updating its ending hours also updates the aircraft's current Hobbs and Tach." :
                         "This is a historical flight. Editing its ending hours does not change the aircraft's current Hobbs or Tach readings.")
                    Text("If fuel used is changed, the difference is applied to the current estimated fuel levels and logged in Fuel History as an adjustment. Earlier fuel allocations are preserved as recorded.")
                    Text("Linked squawks are managed separately from Flight Details.")
                }.font(.caption).foregroundStyle(.secondary)
                Section {
                    Button("Delete Flight", role: .destructive) {
                        showingDeleteConfirmation = true
                    }
                } footer: {
                    Text("Deleting this flight does not reverse recorded fuel consumption or aircraft meter readings. Linked squawks remain in the Squawk Log, and historical fuel transactions remain in Fuel History.")
                }
                if !warnings.isEmpty {
                    Section("Please Correct") {
                        ForEach(warnings, id: \.self) { warning in
                            Label(warning, systemImage: "exclamationmark.circle")
                                .foregroundStyle(.red).font(.subheadline)
                        }
                    }
                }
            }
            .navigationTitle("Edit Flight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(!warnings.isEmpty)
                }
            }
            .confirmationDialog("Permanently delete this flight?", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
                Button("Delete Flight", role: .destructive) { onDelete() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("The flight entry is removed permanently. Aircraft hours and fuel levels stay unchanged; linked squawks and fuel history are retained.")
            }
            .alert("Could Not Update Flight", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } }
            message: { Text(errorMessage ?? "") }
        }
    }

    private func save() {
        guard warnings.isEmpty, let hobbs, let tach, let fuel,
              let changes = proposedFuelChanges else { return }
        let shouldUpdateCurrentMeters = isCurrentFlight
        let oldDate = flight.date
        let oldHobbs = flight.endHobbs
        let oldTach = flight.endTach
        // Match the existing flight-generated meter entry where possible.
        let meterEntry = allMeters.first {
            $0.aircraftID == aircraft.id &&
            abs($0.hobbs - oldHobbs) < 0.0001 &&
            abs($0.tach - oldTach) < 0.0001 &&
            Calendar.current.isDate($0.date, inSameDayAs: oldDate)
        }
        flight.date = date
        flight.endHobbs = hobbs
        flight.endTach = tach
        flight.fuelUsed = fuel
        flight.landings = landingCount
        flight.notes = notes
        if let meterEntry {
            meterEntry.date = date
            meterEntry.hobbs = hobbs
            meterEntry.tach = tach
        }
        if shouldUpdateCurrentMeters {
            aircraft.hobbs = hobbs
            aircraft.tach = tach
        }
        for (tank, correction) in changes {
            tank.estimatedGallons += correction
            context.insert(FuelTransaction(
                aircraftID: aircraft.id, tank: tank, kind: "adjustment",
                changeGallons: correction, balanceAfter: tank.estimatedGallons,
                notes: "Flight correction: \(flight.date.formatted(date: .abbreviated, time: .omitted))",
                relatedID: flight.id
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

struct SquawkListView: View {
    let aircraft: Aircraft
    @Query private var allSquawks: [Squawk]
    @State private var searchText = ""
    @State private var statusFilter = "Open"
    @State private var priorityFilter = "All"
    @State private var selected: Squawk?
    @State private var selectedSquawkID: UUID?
    @State private var showingStandaloneSquawk = false
    private var visible: [Squawk] {
        let rank = ["Critical": 0, "High": 1, "Medium": 2, "Low": 3]
        return allSquawks.filter { item in
            item.aircraftID == aircraft.id &&
            (statusFilter == "All" || item.status == statusFilter) &&
            (priorityFilter == "All" || item.priority == priorityFilter) &&
            (searchText.isEmpty || item.title.localizedCaseInsensitiveContains(searchText) ||
             item.details.localizedCaseInsensitiveContains(searchText) ||
             item.resolutionNotes.localizedCaseInsensitiveContains(searchText))
        }.sorted {
            if $0.status != $1.status { return $0.status == "Open" }
            if $0.priority != $1.priority { return (rank[$0.priority] ?? 4) < (rank[$1.priority] ?? 4) }
            return $0.created > $1.created
        }
    }
    var body: some View {
        GeometryReader { geometry in
            if geometry.size.width >= 520 {
                HStack(spacing: 0) {
                    squawkList(expanded: true)
                        .frame(width: min(max(geometry.size.width * 0.38, 210), 320))
                    Divider()
                    Group {
                        if let item = visible.first(where: { $0.id == selectedSquawkID }) {
                            SquawkDetailView(squawk: item)
                                .id(item.id)
                        } else {
                            ContentUnavailableView("Select a Squawk", systemImage: "exclamationmark.bubble",
                                                   description: Text("Choose a discrepancy to review or correct it."))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .onAppear { ensureSelection() }
                .onChange(of: visible.map(\.id)) { _, _ in ensureSelection() }
            } else {
                squawkList(expanded: false)
            }
        }
        .navigationTitle("Squawk Log")
        .toolbar { ToolbarItem(placement: .topBarTrailing) {
            Button { showingStandaloneSquawk = true } label: { Label("Report Squawk", systemImage: "plus") }
        } }
        .sheet(isPresented: $showingStandaloneSquawk) { StandaloneSquawkForm(aircraft: aircraft) }
        .sheet(item: $selected) { item in SquawkDetailView(squawk: item) }
    }

    private func squawkList(expanded: Bool) -> some View {
        List {
            Section("Filters") {
                Picker("Status", selection: $statusFilter) {
                    ForEach(["Open", "Corrected", "All"], id: \.self) { Text($0) }
                }
                Picker("Priority", selection: $priorityFilter) {
                    ForEach(["All", "Critical", "High", "Medium", "Low"], id: \.self) { Text($0) }
                }
            }
            Section("Squawks (\(visible.count))") {
                ForEach(visible) { item in
                    Button {
                        if expanded { selectedSquawkID = item.id } else { selected = item }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(item.title).font(.headline)
                                Spacer(minLength: 8)
                                Text(item.priority).font(.caption).bold()
                                    .foregroundStyle(item.priority == "Critical" ? Color.red : item.priority == "High" ? Color.orange : Color.primary)
                            }
                            Text("\(item.status) · \(item.created.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                    .listRowBackground(expanded && selectedSquawkID == item.id ? Color.accentColor.opacity(0.13) : Color.clear)
                }
            }
        }
        .searchable(text: $searchText, prompt: "Search discrepancies and corrections")
    }

    private func ensureSelection() {
        if !visible.contains(where: { $0.id == selectedSquawkID }) {
            selectedSquawkID = visible.first?.id
        }
    }
}

@Model final class SquawkPhoto {
    var id: UUID
    var squawkID: UUID
    var imageData: Data
    var created: Date
    init(squawkID: UUID, imageData: Data) {
        self.id = UUID(); self.squawkID = squawkID
        self.imageData = imageData; self.created = Date()
    }
}

struct SquawkDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var photos: [SquawkPhoto]
    let squawk: Squawk
    @State private var resolution: String
    @State private var correctedBy: String
    @State private var correctionDate: Date
    @State private var priority: String
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var editing = false
    @State private var errorMessage: String?
    init(squawk: Squawk) {
        self.squawk = squawk
        _priority = State(initialValue: squawk.priority)
        _resolution = State(initialValue: squawk.resolutionNotes)
        _correctedBy = State(initialValue: squawk.correctedBy)
        _correctionDate = State(initialValue: squawk.correctionDate ?? .now)
    }
    private var linkedPhotos: [SquawkPhoto] {
        photos.filter { $0.squawkID == squawk.id }.sorted { $0.created < $1.created }
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Reported Issue") {
                    Text(squawk.title).font(.headline)
                    Text(squawk.details.isEmpty ? "No additional details" : squawk.details)
                    Text("Status: \(squawk.status)")
                    Text("Reported: \(squawk.created.formatted())")
                }
                Section("Photos") {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label("Attach Photo", systemImage: "photo.badge.plus")
                    }
                    ForEach(linkedPhotos) { photo in
                        if let uiImage = UIImage(data: photo.imageData) {
                            Image(uiImage: uiImage)
                                .resizable().scaledToFit().frame(maxHeight: 200)
                        }
                    }
                }
                Section("Review / Correction") {
                    Picker("Priority", selection: $priority) {
                        ForEach(["Low", "Medium", "High", "Critical"], id: \.self) { Text($0) }
                    }
                    TextField("Corrective action / disposition", text: $resolution, axis: .vertical)
                        .lineLimit(3...7)
                    TextField("Corrected by", text: $correctedBy)
                    DatePicker("Correction date", selection: $correctionDate, displayedComponents: .date)
                    Button("Save Review Notes and Priority") { saveReview() }
                    if squawk.status == "Open" {
                        Button("Mark as Corrected") { markCorrected() }
                            .disabled(resolution.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    } else {
                        Text("Marked corrected: \(squawk.resolvedAt?.formatted() ?? "Unknown")")
                        Button("Reopen Squawk") { reopen() }
                    }
                }
                Section {
                    Text("Corrected is an administrative tracking status, not a return-to-service authorization or maintenance logbook entry. Confirm airworthiness separately.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Squawk Details")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Edit Squawk") { editing = true } }
            }
            .sheet(isPresented: $editing) { EditSquawkForm(squawk: squawk, onDelete: deleteSquawk) }
            .onChange(of: selectedPhoto) { _, newItem in
                Task {
                    guard let newItem else { return }
                    do {
                        if let data = try await newItem.loadTransferable(type: Data.self),
                           let image = UIImage(data: data),
                           let jpeg = image.jpegData(compressionQuality: 0.75) {
                            context.insert(SquawkPhoto(squawkID: squawk.id, imageData: jpeg))
                            try context.save()
                        }
                    } catch { errorMessage = error.localizedDescription }
                }
            }
            .alert("Review", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK") { errorMessage = nil }
            } message: { Text(errorMessage ?? "") }
        }
    }
    private func deleteSquawk() {
        for photo in linkedPhotos { context.delete(photo) }
        context.delete(squawk)
        do {
            try context.save()
            editing = false
            dismiss()
        } catch {
            context.rollback()
            errorMessage = "Could not delete squawk: \(error.localizedDescription)"
        }
    }

    private func saveReview() {
        squawk.priority = priority
        squawk.resolutionNotes = resolution
        squawk.correctedBy = correctedBy
        if squawk.status == "Corrected" { squawk.correctionDate = correctionDate }
        persist()
    }
    private func markCorrected() {
        guard !resolution.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        squawk.priority = priority
        squawk.resolutionNotes = resolution
        squawk.correctedBy = correctedBy
        squawk.correctionDate = correctionDate
        squawk.resolvedAt = .now
        squawk.status = "Corrected"
        persist()
    }
    private func reopen() {
        squawk.status = "Open"
        squawk.resolvedAt = nil
        persist()
    }
    private func persist() {
        do { try context.save(); dismiss() }
        catch { context.rollback(); errorMessage = error.localizedDescription }
    }
}


// MARK: - Edit existing squawk
struct EditSquawkForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let squawk: Squawk
    let onDelete: () -> Void

    @State private var title: String
    @State private var details: String
    @State private var priority: String
    @State private var reportedAt: Date
    @State private var showingDeleteConfirmation = false
    @State private var errorMessage: String?

    init(squawk: Squawk, onDelete: @escaping () -> Void) {
        self.squawk = squawk
        self.onDelete = onDelete
        _title = State(initialValue: squawk.title)
        _details = State(initialValue: squawk.details)
        _priority = State(initialValue: squawk.priority)
        _reportedAt = State(initialValue: squawk.created)
    }
    private var titleIsValid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("Reported Issue") {
                    TextField("Squawk title (required)", text: $title)
                    TextField("Details / observations", text: $details, axis: .vertical)
                        .lineLimit(3...7)
                    DatePicker("Date discovered", selection: $reportedAt, in: ...Date())
                    Picker("Priority", selection: $priority) {
                        ForEach(["Low", "Medium", "High", "Critical"], id: \.self) { value in
                            Text(value).tag(value)
                        }
                    }
                }
                Section {
                    Button("Delete Squawk", role: .destructive) {
                        showingDeleteConfirmation = true
                    }
                } footer: {
                    Text("Permanently removes this squawk and its attached photos. This does not delete any linked flight.")
                }
            }
            .navigationTitle("Edit Squawk")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(!titleIsValid)
                }
            }
            .confirmationDialog("Permanently delete this squawk?", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
                Button("Delete Squawk and Photos", role: .destructive) { onDelete() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This removes the squawk and associated photos. Deletion cannot be undone.")
            }
            .alert("Unable to Update Squawk", isPresented: Binding(
                get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
            )) { Button("OK") { errorMessage = nil } }
            message: { Text(errorMessage ?? "") }
        }
    }
    private func save() {
        guard titleIsValid else { return }
        squawk.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        squawk.details = details
        squawk.priority = priority
        squawk.created = reportedAt
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Squawk reported independently of a flight
struct StandaloneSquawkForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let aircraft: Aircraft
    @State private var title = ""
    @State private var details = ""
    @State private var priority = "Medium"
    @State private var reportedAt = Date()
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Aircraft") {
                    Text(aircraft.registration)
                    Text("No flight or meter entry required")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Discrepancy") {
                    TextField("Short description", text: $title)
                    TextField("Details / observations", text: $details, axis: .vertical)
                        .lineLimit(3...7)
                    DatePicker("Date discovered", selection: $reportedAt, in: ...Date())
                    Picker("Priority", selection: $priority) {
                        ForEach(["Low", "Medium", "High", "Critical"], id: \.self) { value in
                            Text(value).tag(value)
                        }
                    }
                }
                Section {
                    Text("High and Critical open squawks appear on the dashboard. Priority is not an airworthiness determination.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Report Squawk")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveSquawk() }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("Unable to Save", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func saveSquawk() {
        let item = Squawk(
            aircraftID: aircraft.id,
            flightID: nil,
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            details: details,
            priority: priority
        )
        item.created = reportedAt
        context.insert(item)
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            errorMessage = error.localizedDescription
        }
    }
}
