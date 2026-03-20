//
//  LoginView.swift
//  Gtask
//

import SwiftUI

struct LoginView: View {
    @ObservedObject var authManager: AuthManager

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            // App Icon
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(.blue.gradient)

            Text("Gtask")
                .font(.largeTitle)
                .fontWeight(.bold)

            Text("将 Google Tasks 带到你的 Mac")
                .font(.title3)
                .foregroundColor(.secondary)

            Spacer()

            if let error = authManager.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            Button(action: { authManager.signIn() }) {
                HStack(spacing: 8) {
                    if authManager.isLoading {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: "person.badge.key.fill")
                    }
                    Text("使用 Google 账号登录")
                        .fontWeight(.medium)
                }
                .frame(maxWidth: 260)
                .padding(.vertical, 10)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(authManager.isLoading)

            Text("需要 Google 账号才能访问 Tasks 服务")
                .font(.caption2)
                .foregroundColor(.secondary)

            Spacer()
        }
        .frame(minWidth: 400, minHeight: 400)
        .padding()
    }
}
