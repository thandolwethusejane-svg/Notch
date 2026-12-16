import Foundation
import EventKit
import AppKit
import Combine

struct AgendaEvent: Identifiable {
    let id: String
    let when: String
    let title: String
}

struct AgendaReminder: Identifiable {
    let id: String
    let title: String
}

/// Reads upcoming calendar events and open reminders for the notch.
final class AgendaController: ObservableObject {
    @Published private(set) var events: [AgendaEvent] = []
    @Published private(set) var reminders: [AgendaReminder] = []
    @Published private(set) var eventsAllowed = false
    @Published private(set) var remindersAllowed = false

    private let store = EKEventStore()
    private var reminderItems: [String: EKReminder] = [:]
    private var observer: NSObjectProtocol?

    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("jm")
        return f
    }()

    private let dayTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEjm")
        return f
    }()

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in
            self?.refresh()
        }
        updateStatus()
    }

    deinit {
        if let observer = observer { NotificationCenter.default.removeObserver(observer) }
    }

    // MARK: - Access

    /// Called when the agenda is opened: asks for access the first time, then loads.
    func open() {
        let needsPrompt = EKEventStore.authorizationStatus(for: .event) == .notDetermined
            || EKEventStore.authorizationStatus(for: .reminder) == .notDetermined
        if needsPrompt { NSApp.activate(ignoringOtherApps: true) }
        request(.event)
        request(.reminder)
        refresh()
    }

    private func request(_ type: EKEntityType) {
        guard EKEventStore.authorizationStatus(for: type) == .notDetermined else { return }
        store.requestAccess(to: type) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refresh() }
        }
    }

    private func updateStatus() {
        eventsAllowed = EKEventStore.authorizationStatus(for: .event) == .authorized
        remindersAllowed = EKEventStore.authorizationStatus(for: .reminder) == .authorized
    }

    // MARK: - Loading

    func refresh() {
        updateStatus()

        if eventsAllowed {
            let now = Date()
            let end = Calendar.current.date(byAdding: .day, value: 7, to: now) ?? now
            let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)
            events = store.events(matching: predicate)
                .sorted { $0.startDate < $1.startDate }
                .prefix(3)
                .map { event in
                    AgendaEvent(id: event.eventIdentifier ?? UUID().uuidString,
                                when: whenText(for: event),
                                title: event.title ?? "Untitled")
                }
        } else {
            events = []
        }

        if remindersAllowed {
            let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil,
                                                                  ending: nil,
                                                                  calendars: nil)
            store.fetchReminders(matching: predicate) { [weak self] items in
                DispatchQueue.main.async { self?.setReminders(items ?? []) }
            }
        } else {
            reminders = []
            reminderItems = [:]
        }
    }

    private func setReminders(_ items: [EKReminder]) {
        func due(_ r: EKReminder) -> Date? {
            r.dueDateComponents.flatMap { Calendar.current.date(from: $0) }
        }
        let sorted = items.sorted { a, b in
            switch (due(a), due(b)) {
            case let (x?, y?): return x < y
            case (_?, nil): return true
            default: return false
            }
        }
        let top = Array(sorted.prefix(3))
        reminderItems = Dictionary(uniqueKeysWithValues: top.map { ($0.calendarItemIdentifier, $0) })
        reminders = top.map { AgendaReminder(id: $0.calendarItemIdentifier, title: $0.title ?? "Untitled") }
    }

    private func whenText(for event: EKEvent) -> String {
        if event.isAllDay { return "All day" }
        if Calendar.current.isDateInToday(event.startDate) {
            return timeFormatter.string(from: event.startDate)
        }
        return dayTimeFormatter.string(from: event.startDate)
    }

    // MARK: - Actions

    /// Ticks a reminder off.
    func complete(_ id: String) {
        guard let reminder = reminderItems[id] else { return }
        reminder.isCompleted = true
        try? store.save(reminder, commit: true)
        reminders.removeAll { $0.id == id }
        refresh()
    }
}
