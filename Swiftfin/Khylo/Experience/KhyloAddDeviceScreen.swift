//
// Khylo is subject to the terms of the Mozilla Public
// License, v2.0. If a copy of the MPL was not distributed with this
// file, you can obtain one at https://mozilla.org/MPL/2.0/.
//
// Copyright (c) 2026 Khylo & Khylo Contributors
//

import AVFoundation
import Get
import SwiftUI

/// Signs in a TV or another device: enter the code it shows, or scan its QR code,
/// and this phone approves it with your account.
struct KhyloAddDeviceScreen: View {

    private enum Stage: Equatable {
        case entering
        case approving
        case approved
    }

    @State private var code = ""
    @State private var stage: Stage = .entering
    @State private var errorMessage: String?
    @State private var isScanning = false
    @FocusState private var isFocused: Bool

    /// Quick Connect codes (and password-reset codes) are six letters and digits.
    private var isComplete: Bool { code.count == 6 }

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                Image(systemName: stage == .approved ? "checkmark.circle.fill" : "tv.and.mediabox")
                    .font(.system(size: 52, weight: .light))
                    .foregroundStyle(stage == .approved ? KhyloStyle.accent : .white.opacity(0.85))
                    .contentTransition(.symbolEffect(.replace))
                    .padding(.top, 36)

                VStack(spacing: 8) {
                    Text(stage == .approved ? "Device approved" : "Add a Device")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.white)
                    Text(stage == .approved
                        ? "It signs in as \(KhyloAPI.session?.user.username ?? "you") in a moment."
                        : "On the TV or other device, choose Sign in with a code. Then enter the code it shows, or scan its QR code.")
                        .font(.system(size: 15))
                        .foregroundColor(KhyloStyle.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 30)
                }

                if stage == .approved {
                    Button("Add Another Device") {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            code = ""
                            stage = .entering
                        }
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(KhyloStyle.accent)
                } else {
                    codeBoxes
                        .padding(.horizontal, KhyloStyle.gutter)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(Color(hex: "#FF6B5E"))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 30)
                            .transition(.opacity)
                    }

                    VStack(spacing: 12) {
                        KhyloPlayButton(title: stage == .approving ? "Approving…" : "Approve", systemImage: "checkmark") {
                            approve()
                        }
                        .disabled(!isComplete || stage == .approving)
                        .opacity(isComplete ? 1 : 0.45)

                        Button {
                            isFocused = false
                            isScanning = true
                        } label: {
                            Label("Scan QR Code", systemImage: "qrcode.viewfinder")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 50)
                                .background(Capsule().fill(Color.white.opacity(0.1)))
                        }
                        .buttonStyle(KhyloScaleButtonStyle())
                    }
                    .padding(.horizontal, KhyloStyle.gutter)
                }
            }
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(KhyloStyle.canvas.ignoresSafeArea())
        .navigationTitle("Add a Device")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { isFocused = true }
        .sheet(isPresented: $isScanning) {
            KhyloCodeScannerSheet(
                prompt: "Point your camera at the QR code on the TV.",
                deniedHint: "Turn on Camera for Khylo in Settings, or type the code instead."
            ) { scanned in
                isScanning = false
                guard let found = Self.code(in: scanned) else {
                    errorMessage = "That QR code isn't a Khylo sign-in code."
                    return
                }
                code = found
                approve()
            }
        }
    }

    /// Six boxes over one hidden field, like a one-time code.
    private var codeBoxes: some View {
        ZStack {
            TextField("", text: $code)
                .keyboardType(.asciiCapable)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .textContentType(.oneTimeCode)
                .focused($isFocused)
                .foregroundColor(.clear)
                .tint(.clear)
                .onChange(of: code) { _, value in
                    let cleaned = Self.cleaned(value)
                    if cleaned != value { code = cleaned }
                    errorMessage = nil
                    if cleaned.count == 6 { approve() }
                }
            HStack(spacing: 10) {
                ForEach(0 ..< 6, id: \.self) { index in
                    let characters = Array(code)
                    let isCurrent = index == characters.count && isFocused
                    Text(index < characters.count ? String(characters[index]) : "")
                        .font(.system(size: 28, weight: .semibold).monospacedDigit())
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.08)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(isCurrent ? KhyloStyle.accent : Color.white.opacity(0.08), lineWidth: isCurrent ? 2 : 1)
                        )
                }
            }
            .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }

    private func approve() {
        guard isComplete, stage != .approving else { return }
        isFocused = false
        stage = .approving
        errorMessage = nil
        let entered = code
        Task {
            do {
                try await KhyloAPI.approveDevice(code: entered)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { stage = .approved }
            } catch {
                UINotificationFeedbackGenerator().notificationOccurred(.error)
                withAnimation(.easeOut(duration: 0.2)) {
                    stage = .entering
                    errorMessage = Self.message(for: error)
                }
            }
        }
    }

    private static func message(for error: Error) -> String {
        if case let .unacceptableStatusCode(status) = error as? Get.APIError {
            switch status {
            case 404: return "That code isn't valid or has run out. Check the code on the TV and try again."
            case 401, 403: return "Signing in with a code is turned off on your server, or your account can't approve devices."
            default: break
            }
        }
        return "Couldn't reach your server. Check your connection and try again."
    }

    /// The code in what a QR code holds: a link like ".../#/quickconnect?code=AB12CD", or the bare code.
    /// Codes are six letters and digits; the server reads them in capitals.
    static func code(in text: String) -> String? {
        if let range = text.range(of: #"(?i)code=[A-Z0-9]{6}(?![A-Z0-9])"#, options: .regularExpression) {
            return String(text[range].suffix(6)).uppercased()
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.count == 6 && trimmed.allSatisfy(Self.isCodeCharacter) ? trimmed.uppercased() : nil
    }

    /// What's typed, kept to the code's letters and digits, in capitals, at most six.
    static func cleaned(_ value: String) -> String {
        String(value.uppercased().filter(isCodeCharacter).prefix(6))
    }

    private static func isCodeCharacter(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber)
    }
}
