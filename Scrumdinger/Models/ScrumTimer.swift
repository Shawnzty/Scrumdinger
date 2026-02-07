//
//  ScrumTimer.swift
//  Scrumdinger
//

import Foundation

/// Keeps time for a daily scrum meeting. Tracks total seconds, seconds elapsed, and seconds
/// remaining for the meeting as well as which speaker is currently speaking.
@MainActor
final class ScrumTimer: ObservableObject {
    /// A struct to keep track of meeting attendees during a meeting.
    struct Speaker: Identifiable {
        let name: String
        var isCompleted: Bool
        let id = UUID()
    }

    /// The name of the meeting attendee who is speaking.
    @Published var activeSpeaker = ""
    /// The number of seconds since the beginning of the meeting.
    @Published var secondsElapsed = 0
    /// The number of seconds until all attendees have had a turn to speak.
    @Published var secondsRemaining = 0
    /// All meeting attendees, listed in the order they will speak.
    @Published var speakers: [Speaker] = []

    /// The scrum meeting length.
    var lengthInMinutes: Int
    /// A closure that is executed when a new attendee begins speaking.
    var speakerChangedAction: (() -> Void)?

    private var timer: Timer?
    private var timerStopped = false
    private var frequency: TimeInterval { 1.0 / 60.0 }
    private var lengthInSeconds: Int { lengthInMinutes * 60 }
    private var secondsPerSpeaker: Int {
        max(lengthInSeconds / max(speakers.count, 1), 1)
    }
    private var secondsElapsedForSpeaker: Int = 0
    private var speakerIndex: Int = 0
    private var speakerText: String {
        "Speaker \(speakerIndex + 1) of \(speakers.count)"
    }
    private var startDate: Date?

    init(lengthInMinutes: Int = 0, attendees: [DailyScrum.Attendee] = []) {
        self.lengthInMinutes = lengthInMinutes
        self.speakers = attendees.isEmpty
            ? [Speaker(name: "Speaker 1", isCompleted: false)]
            : attendees.map { Speaker(name: $0.name, isCompleted: false) }
        secondsRemaining = lengthInSeconds
        activeSpeaker = speakerText
    }

    /// Start the timer.
    func startScrum() {
        timer = Timer.scheduledTimer(withTimeInterval: frequency, repeats: true) { [weak self] timer in
            Task { @MainActor in
                self?.update()
            }
        }
        timer?.tolerance = 0.1
        changeToSpeaker(at: 0)
    }

    /// Stop the timer.
    func stopScrum() {
        timer?.invalidate()
        timerStopped = true
    }

    /// Advance the timer to the next speaker.
    nonisolated func skipSpeaker() {
        Task { @MainActor in
            changeToSpeaker(at: speakerIndex + 1)
        }
    }

    private func changeToSpeaker(at index: Int) {
        if index > 0 {
            let previousSpeakerIndex = index - 1
            speakers[previousSpeakerIndex].isCompleted = true
        }
        secondsElapsedForSpeaker = 0
        guard index < speakers.count else {
            // No more speakers; meeting is over
            timer?.invalidate()
            return
        }
        speakerIndex = index
        activeSpeaker = speakerText

        secondsElapsed = index * secondsPerSpeaker
        secondsRemaining = lengthInSeconds - secondsElapsed
        startDate = Date()

        speakerChangedAction?()
    }

    private func update() {
        guard let startDate, !timerStopped else { return }
        let secondsElapsedForSpeaker = Int(Date().timeIntervalSince1970 - startDate.timeIntervalSince1970)
        self.secondsElapsedForSpeaker = secondsElapsedForSpeaker
        self.secondsElapsed = secondsPerSpeaker * speakerIndex + secondsElapsedForSpeaker
        guard secondsElapsed <= lengthInSeconds else {
            return
        }
        secondsRemaining = max(lengthInSeconds - self.secondsElapsed, 0)

        if secondsElapsedForSpeaker >= secondsPerSpeaker {
            changeToSpeaker(at: speakerIndex + 1)
        }
    }

    /// Reset the timer for a new meeting with the given attendees.
    func reset(lengthInMinutes: Int, attendees: [DailyScrum.Attendee]) {
        self.lengthInMinutes = lengthInMinutes
        self.speakers = attendees.isEmpty
            ? [Speaker(name: "Speaker 1", isCompleted: false)]
            : attendees.map { Speaker(name: $0.name, isCompleted: false) }
        secondsRemaining = lengthInSeconds
        activeSpeaker = speakerText
    }
}
