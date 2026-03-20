//
//  Secrets.example.swift
//
//  ⚠️ 使用说明：
//  1. 将此文件复制为两份：
//     - Gtask/Secrets.swift
//     - GtaskWidget/Secrets.swift
//  2. 在 Google Cloud Console 创建 OAuth 2.0 Client ID (Desktop 类型)
//  3. 将下方的占位符替换为你的真实凭据
//  4. Secrets.swift 已被 .gitignore 排除，不会被提交到版本控制
//

import Foundation

enum OAuthSecrets {
    static let clientID = "YOUR_GOOGLE_CLIENT_ID.apps.googleusercontent.com"
    static let clientSecret = "YOUR_GOOGLE_CLIENT_SECRET"
}
