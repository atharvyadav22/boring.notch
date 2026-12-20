//
//  MarqueeTextView.swift
//  boringNotch
//
//  Created by Richard Kunkli on 08/08/2024.
//

import SwiftUI

struct SizePreferenceKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

struct MeasureSizeModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.background(GeometryReader { geometry in
            Color.clear.preference(key: SizePreferenceKey.self, value: geometry.size)
        })
    }
}

struct MarqueeText: View {
    @Binding var text: String
    let font: Font
    let nsFont: NSFont.TextStyle
    let textColor: Color
    let backgroundColor: Color
    let minDuration: Double
    let frameWidth: CGFloat
    let repeatForever: Bool
    let onDurationMeasured: ((TimeInterval) -> Void)?
    
    @State private var animate = false
    @State private var textSize: CGSize = .zero
    @State private var offset: CGFloat = 0
    
    init(
        _ text: Binding<String>,
        font: Font = .body,
        nsFont: NSFont.TextStyle = .body,
        textColor: Color = .primary,
        backgroundColor: Color = .clear,
        minDuration: Double = 3.0,
        frameWidth: CGFloat = 200,
        repeatForever: Bool = true,
        onDurationMeasured: ((TimeInterval) -> Void)? = nil
    ) {
        _text = text
        self.font = font
        self.nsFont = nsFont
        self.textColor = textColor
        self.backgroundColor = backgroundColor
        self.minDuration = minDuration
        self.frameWidth = frameWidth
        self.repeatForever = repeatForever
        self.onDurationMeasured = onDurationMeasured
    }
    
    private var needsScrolling: Bool {
        textSize.width > frameWidth
    }

    private var scrollDistance: CGFloat {
        guard needsScrolling else { return 0 }
        return repeatForever ? (textSize.width + 20) : (textSize.width - frameWidth)
    }

    private var scrollAnimation: Animation? {
        guard animate, scrollDistance > 0 else { return .none }
        let base = Animation.linear(duration: Double(scrollDistance / 30)).delay(minDuration)
        return repeatForever ? base.repeatForever(autoreverses: false) : base
    }

    private func reportMeasuredDuration() {
        guard !repeatForever, textSize.width > 0, frameWidth > 0 else { return }
        let duration: TimeInterval
        if textSize.width > frameWidth {
            duration = 0.01 + minDuration + Double((textSize.width - frameWidth) / 30) + 1.0
        } else {
            duration = 3.0
        }
        onDurationMeasured?(duration)
    }
    
    var body: some View {
        GeometryReader { _ in
            ZStack(alignment: .leading) {
                HStack(spacing: 20) {
                    Text(text)
                        .modifier(MeasureSizeModifier())
                    if repeatForever {
                        Text(text)
                            .opacity(needsScrolling ? 1 : 0)
                    }
                }
                .id(text)
                .font(font)
                .foregroundColor(textColor)
                .fixedSize(horizontal: true, vertical: false)
                .offset(x: self.animate ? offset : 0)
                .animation(scrollAnimation, value: self.animate)
                .background(backgroundColor)
                .onPreferenceChange(SizePreferenceKey.self) { size in
                    self.textSize = CGSize(width: size.width, height: NSFont.preferredFont(forTextStyle: nsFont).pointSize)
                    self.animate = false
                    self.offset = 0
                    reportMeasuredDuration()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) {
                        if needsScrolling && frameWidth > 0 {
                            self.animate = true
                            self.offset = -scrollDistance
                        }
                    }
                }
                .onChange(of: frameWidth) {
                    guard !repeatForever, textSize.width > 0 else { return }
                    reportMeasuredDuration()
                }
            }
            .frame(width: frameWidth, alignment: .leading)
            .clipped()
        }
        .frame(height: textSize.height * 1.3)
        
    }
}
