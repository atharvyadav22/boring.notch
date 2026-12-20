//
//  MusicVisualizer.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 02/08/24.
//
import AppKit
import Cocoa
import SwiftUI

class AudioSpectrum: NSView {
    private struct BarProfile {
        let duration: CFTimeInterval
        let phaseOffset: CFTimeInterval
        let values: [CGFloat]
    }

    private var barLayers: [CALayer] = []
    private var isPlaying: Bool = false
    private var isAnimating: Bool = false

    // Fast-attack (~1/3 cycle), slow-decay (~2/3 cycle) asymmetric keyframes with
    // center-weighted envelope and coprime-ish durations so bars never lock in sync.
    private let keyTimes: [NSNumber] = [0.00, 0.11, 0.33, 0.45, 0.68, 0.79, 1.00]
    private let attackCurve = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1.0)
    private let decayCurve = CAMediaTimingFunction(controlPoints: 0.4, 0.0, 0.6, 1.0)
    private let restingScale: CGFloat = 0.22

    private let barProfiles: [BarProfile] = [
        BarProfile(duration: 2.47, phaseOffset: 0.00, values: [0.22, 0.62, 0.28, 0.48, 0.24, 0.56, 0.22]),
        BarProfile(duration: 1.93, phaseOffset: 0.63, values: [0.30, 0.98, 0.38, 0.74, 0.32, 0.88, 0.30]),
        BarProfile(duration: 2.17, phaseOffset: 1.29, values: [0.28, 0.86, 0.34, 0.94, 0.30, 0.70, 0.28]),
        BarProfile(duration: 2.69, phaseOffset: 0.41, values: [0.22, 0.58, 0.26, 0.66, 0.24, 0.46, 0.22]),
    ]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        setupBars()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
        setupBars()
    }

    private func setupBars() {
        let barWidth: CGFloat = 2.2
        let spacing: CGFloat = 2.2
        let barCount = barProfiles.count
        let totalWidth = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * spacing
        let totalHeight: CGFloat = 14
        frame.size = CGSize(width: totalWidth, height: totalHeight)

        for i in 0 ..< barCount {
            let xPosition = CGFloat(i) * (barWidth + spacing)
            let barLayer = CALayer()
            barLayer.bounds = CGRect(x: 0, y: 0, width: barWidth, height: totalHeight)
            barLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            barLayer.position = CGPoint(x: xPosition + barWidth / 2, y: totalHeight / 2)
            barLayer.backgroundColor = NSColor.white.cgColor
            barLayer.cornerRadius = barWidth / 2
            barLayer.cornerCurve = .continuous
            barLayer.allowsGroupOpacity = false
            barLayer.transform = CATransform3DMakeScale(1, restingScale, 1)
            barLayers.append(barLayer)
            layer?.addSublayer(barLayer)
        }
    }

    private func startAnimating() {
        guard !isAnimating else { return }
        isAnimating = true

        let now = CACurrentMediaTime()
        let segmentCurves = [attackCurve, decayCurve, attackCurve, decayCurve, attackCurve, decayCurve]

        for (i, barLayer) in barLayers.enumerated() {
            let profile = barProfiles[i]
            let animation = CAKeyframeAnimation(keyPath: "transform.scale.y")
            animation.values = profile.values
            animation.keyTimes = keyTimes
            animation.timingFunctions = segmentCurves
            animation.calculationMode = .linear
            animation.duration = profile.duration
            animation.repeatCount = .infinity
            animation.beginTime = now - profile.phaseOffset
            animation.isRemovedOnCompletion = false
            if #available(macOS 13.0, *) {
                animation.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 24)
            }
            barLayer.add(animation, forKey: "waveform")
        }
    }

    private func stopAnimating() {
        guard isAnimating else { return }
        isAnimating = false

        for barLayer in barLayers {
            barLayer.removeAnimation(forKey: "waveform")
            CATransaction.begin()
            CATransaction.setAnimationDuration(0.22)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
            barLayer.transform = CATransform3DMakeScale(1, restingScale, 1)
            CATransaction.commit()
        }
    }

    func setPlaying(_ playing: Bool) {
        isPlaying = playing
        if isPlaying && window != nil {
            startAnimating()
        } else {
            stopAnimating()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopAnimating()
        } else if isPlaying {
            startAnimating()
        }
    }

    deinit {
        for barLayer in barLayers {
            barLayer.removeAllAnimations()
        }
    }
}

struct AudioSpectrumView: NSViewRepresentable {
    @Binding var isPlaying: Bool
    
    func makeNSView(context: Context) -> AudioSpectrum {
        let spectrum = AudioSpectrum()
        spectrum.setPlaying(isPlaying)
        return spectrum
    }
    
    func updateNSView(_ nsView: AudioSpectrum, context: Context) {
        nsView.setPlaying(isPlaying)
    }
}

#Preview {
    AudioSpectrumView(isPlaying: .constant(true))
        .frame(width: 16, height: 20)
        .padding()
}
