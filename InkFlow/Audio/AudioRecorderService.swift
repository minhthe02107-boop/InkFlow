import AVFoundation
import Foundation

@MainActor
final class AudioRecorderService: NSObject, ObservableObject, AVAudioRecorderDelegate, AVAudioPlayerDelegate {
    @Published var isRecording: Bool = false
    @Published var isPlaying: Bool = false
    @Published var hasRecording: Bool = false
    @Published var currentTime: TimeInterval = 0
    @Published var duration: TimeInterval = 0
    @Published var playbackRate: Float = 1.0
    @Published var errorMessage: String?

    private var audioRecorder: AVAudioRecorder?
    private var audioPlayer: AVAudioPlayer?
    private var timer: Timer?
    private var fileURL: URL?

    func configure(url: URL) {
        stopAll()
        self.fileURL = url
        refreshFileStatus()
    }

    func refreshFileStatus() {
        guard let url = fileURL, FileManager.default.fileExists(atPath: url.path) else {
            hasRecording = false
            duration = 0
            currentTime = 0
            return
        }
        hasRecording = true
        if let player = try? AVAudioPlayer(contentsOf: url) {
            duration = player.duration
        }
    }

    func toggleRecording(onFinished: @escaping (Bool) -> Void) {
        if isRecording {
            stopRecording()
            onFinished(hasRecording)
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        guard let url = fileURL else { return }
        stopPlayback()

        let session = AVAudioSession.sharedInstance()
        session.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                guard granted else {
                    self.errorMessage = "Hãy cấp quyền Micro cho InkFlow trong Cài đặt iPad."
                    return
                }
                do {
                    try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
                    try session.setActive(true)

                    let settings: [String: Any] = [
                        AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                        AVSampleRateKey: 44100.0,
                        AVNumberOfChannelsKey: 1,
                        AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
                    ]

                    try FileManager.default.createDirectory(
                        at: url.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )

                    let recorder = try AVAudioRecorder(url: url, settings: settings)
                    recorder.delegate = self
                    recorder.record()

                    self.audioRecorder = recorder
                    self.isRecording = true
                    self.currentTime = 0
                    self.startTimer()
                } catch {
                    self.errorMessage = "Không thể bắt đầu ghi âm: \(error.localizedDescription)"
                }
            }
        }
    }

    func stopRecording() {
        audioRecorder?.stop()
        audioRecorder = nil
        isRecording = false
        stopTimer()
        refreshFileStatus()
    }

    func togglePlayback() {
        if isPlaying {
            pausePlayback()
        } else {
            startPlayback()
        }
    }

    private func startPlayback() {
        guard let url = fileURL, FileManager.default.fileExists(atPath: url.path) else { return }
        if isRecording { stopRecording() }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)

            if audioPlayer == nil {
                let player = try AVAudioPlayer(contentsOf: url)
                player.delegate = self
                player.enableRate = true
                player.rate = playbackRate
                player.currentTime = min(currentTime, max(0, player.duration - 0.1))
                player.prepareToPlay()
                audioPlayer = player
                duration = player.duration
            }
            audioPlayer?.rate = playbackRate
            audioPlayer?.play()
            isPlaying = true
            startTimer()
        } catch {
            errorMessage = "Không thể phát bản ghi âm: \(error.localizedDescription)"
        }
    }

    func pausePlayback() {
        audioPlayer?.pause()
        isPlaying = false
        stopTimer()
    }

    func stopPlayback() {
        audioPlayer?.stop()
        audioPlayer = nil
        isPlaying = false
        stopTimer()
    }

    func seek(to time: TimeInterval) {
        currentTime = max(0, min(time, duration))
        audioPlayer?.currentTime = currentTime
    }

    func cyclePlaybackRate() {
        let rates: [Float] = [1.0, 1.25, 1.5, 2.0]
        if let idx = rates.firstIndex(of: playbackRate) {
            playbackRate = rates[(idx + 1) % rates.count]
        } else {
            playbackRate = 1.0
        }
        audioPlayer?.rate = playbackRate
    }

    func stopAll() {
        stopRecording()
        stopPlayback()
        currentTime = 0
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.isRecording, let rec = self.audioRecorder {
                    self.currentTime = rec.currentTime
                    self.duration = rec.currentTime
                } else if self.isPlaying, let player = self.audioPlayer {
                    self.currentTime = player.currentTime
                }
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.isPlaying = false
            self.currentTime = 0
            self.stopTimer()
        }
    }

    static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let mins = total / 60
        let secs = total % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}
