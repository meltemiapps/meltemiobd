// SPDX-License-Identifier: GPL-3.0-or-later
// MeltemiOBD, © 2026 Meltemi Apps Ltd.

import SwiftUI

struct RemindersView: View {
    @Environment(ReminderStore.self) private var store
    @State private var editing: MaintenanceReminder?

    var body: some View {
        Screen(title: "Reminders") {
            Label("Alarms are local notifications on this device. Nothing is synced or uploaded.", systemImage: "lock")
                .font(.footnote).foregroundStyle(.secondary)
            if store.reminders.isEmpty {
                Text("No reminders yet. Tap + to add MOT, service and other due dates.")
                    .foregroundStyle(.secondary).glassCard()
            }
            ForEach(store.sorted) { reminder in
                ReminderRow(reminder: reminder) { editing = reminder }
            }
        }
        .toolbar {
            Button("Add reminder", systemImage: "plus") {
                editing = MaintenanceReminder(kind: .service, dueDate: Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date())
            }
            .accessibilityIdentifier("addReminderButton")
        }
        .sheet(item: $editing) { reminder in
            ReminderEditor(reminder: reminder, isNew: !store.reminders.contains { $0.id == reminder.id })
        }
    }
}

struct ReminderRow: View {
    @Environment(ReminderStore.self) private var store
    let reminder: MaintenanceReminder
    let edit: () -> Void

    var body: some View {
        let status = reminder.status()
        HStack(spacing: 12) {
            Image(systemName: reminder.kind.symbol)
                .font(.title3)
                .frame(width: 40, height: 40)
                .background(Aegean.sky.opacity(0.25), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(reminder.title).font(.headline)
                Text(reminder.dueDate.formatted(date: .abbreviated, time: .omitted)).font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    Badge(text: status.text, color: status.health.color)
                    if reminder.alarmEnabled { Image(systemName: "alarm").foregroundStyle(Aegean.foam).accessibilityLabel("Alarm on") }
                }
            }
            Spacer()
            Menu {
                Button("Mark done", systemImage: "checkmark") { store.markDone(reminder) }
                Button("Edit", systemImage: "pencil", action: edit)
                Button("Delete", systemImage: "trash", role: .destructive) { store.delete(reminder) }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title2)
            }
            .accessibilityLabel("Options for \(reminder.title)")
        }
        .glassCard(padding: 12)
        .contentShape(Rectangle())
        .onTapGesture(perform: edit)
        .accessibilityIdentifier("reminder.\(reminder.kind.rawValue)")
    }
}

struct ReminderEditor: View {
    @Environment(ReminderStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var reminder: MaintenanceReminder
    let isNew: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $reminder.kind) {
                        ForEach(MaintenanceReminder.Kind.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    .onChange(of: reminder.kind) { old, new in
                        if reminder.title == old.title { reminder.title = new.title }
                        reminder.intervalMonths = new.defaultIntervalMonths
                    }
                    TextField("Title", text: $reminder.title)
                        .accessibilityIdentifier("reminderTitleField")
                    DatePicker("Due date", selection: $reminder.dueDate, displayedComponents: .date)
                    Stepper("Repeats every \(reminder.intervalMonths) months", value: $reminder.intervalMonths, in: 1...120)
                }
                Section {
                    Toggle("Alarm", isOn: $reminder.alarmEnabled)
                        .accessibilityIdentifier("alarmToggle")
                    if reminder.alarmEnabled {
                        Stepper(reminder.leadDays == 0 ? "On the due date" : "\(reminder.leadDays) days before", value: $reminder.leadDays, in: 0...60)
                    }
                } footer: {
                    Text("A local notification at 9:00. iOS asks for permission the first time.")
                }
                Section("Notes") {
                    TextField("Mileage, garage, parts…", text: $reminder.notes, axis: .vertical)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AegeanBackground())
            .navigationTitle(isNew ? "New reminder" : "Edit reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.upsert(reminder)
                        dismiss()
                    }
                    .disabled(reminder.title.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("saveReminderButton")
                }
            }
        }
    }
}
