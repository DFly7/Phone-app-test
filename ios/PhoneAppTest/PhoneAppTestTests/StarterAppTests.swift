//
//  PhoneAppTestTests.swift
//  PhoneAppTestTests
//

import Foundation
import Testing
@testable import PhoneAppTest

// MARK: - AppError

@Suite("AppError")
struct AppErrorTests {

    @Test("notSignedIn produces a sign-in prompt")
    func notSignedInDescription() {
        let error = AppError.notSignedIn
        #expect(error.errorDescription?.contains("not signed in") == true)
    }

    @Test("requestFailed 422 shows the message directly (no HTTP prefix)")
    func requestFailed422ShowsMessageOnly() {
        let error = AppError.requestFailed(statusCode: 422, message: "Maximum of 5 notes allowed.")
        #expect(error.errorDescription == "Maximum of 5 notes allowed.")
    }

    @Test("requestFailed non-422 prefixes with HTTP status code")
    func requestFailedNon422IncludesCode() {
        let error = AppError.requestFailed(statusCode: 404, message: "not found")
        #expect(error.errorDescription?.contains("404") == true)
        #expect(error.errorDescription?.contains("not found") == true)
    }

    @Test("requestFailed with empty message falls back to generic HTTP description")
    func requestFailedEmptyMessage() {
        let error = AppError.requestFailed(statusCode: 500, message: "")
        #expect(error.errorDescription == "Request failed (HTTP 500).")
    }

    @Test("networkFailure produces a connectivity message")
    func networkFailureDescription() {
        let error = AppError.networkFailure(underlying: URLError(.notConnectedToInternet))
        #expect(error.errorDescription?.contains("Network connection failed") == true)
    }

    @Test("decodingFailure produces an unexpected-format message")
    func decodingFailureDescription() {
        let error = AppError.decodingFailure(underlying: URLError(.cannotDecodeContentData))
        #expect(error.errorDescription?.contains("unexpected response format") == true)
    }

    @Test("message(from:fallback:) extracts detail string from FastAPI HTTPException body")
    func messageExtractsDetailString() throws {
        let body = #"{"detail": "Maximum of 5 notes allowed."}"#
        let data = Data(body.utf8)
        let message = AppError.message(from: data, fallback: "fallback")
        #expect(message == "Maximum of 5 notes allowed.")
    }

    @Test("message(from:fallback:) joins msgs from Pydantic validation array")
    func messageExtractsPydanticArray() throws {
        let body = #"{"detail": [{"loc": ["body", "title"], "msg": "field required", "type": "missing"}]}"#
        let data = Data(body.utf8)
        let message = AppError.message(from: data, fallback: "fallback")
        #expect(message == "field required")
    }

    @Test("message(from:fallback:) uses fallback when body is not JSON")
    func messageUsesFallbackForPlainText() {
        let data = Data("Internal Server Error".utf8)
        let message = AppError.message(from: data, fallback: "fallback text")
        #expect(message == "fallback text")
    }
}

// MARK: - GeneratedModels encoding

@MainActor
@Suite("GeneratedModels — Encoding")
struct GeneratedModelsEncodingTests {

    private let encoder: JSONEncoder = {
        let jsonEncoder = JSONEncoder()
        jsonEncoder.dateEncodingStrategy = .iso8601
        return jsonEncoder
    }()

    @Test("ProfileUpdate uses snake_case keys")
    func profileUpdateSnakeCaseKeys() throws {
        let update = ProfileUpdate(displayName: "Alice", avatarUrl: nil, apnsDeviceToken: nil, apnsVoipToken: nil)
        let data = try encoder.encode(update)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        // Key must be snake_case to match the FastAPI schema
        #expect(json?["display_name"] as? String == "Alice")
        #expect(json?.keys.contains("camelCase") == false)
    }
}

// MARK: - GeneratedModels decoding

// The main app target sets SWIFT_DEFAULT_ACTOR_ISOLATION = YES, which gives ProfileOut
// an implicit @MainActor-isolated Decodable conformance. Annotating this suite
// @MainActor makes the decoding calls valid in Swift 6 strict concurrency mode.
@MainActor
@Suite("GeneratedModels — Decoding")
struct GeneratedModelsDecodingTests {

    private let decoder: JSONDecoder = {
        let jsonDecoder = JSONDecoder()
        jsonDecoder.dateDecodingStrategy = .iso8601
        return jsonDecoder
    }()

    @Test("ProfileOut decodes snake_case JSON and maps nullable fields")
    func profileOutDecoding() throws {
        let json = """
        {
            "id": "00000000-0000-0000-0000-000000000001",
            "display_name": "Alice",
            "avatar_url": null,
            "created_at": "2026-01-01T00:00:00Z"
        }
        """

        let profile = try decoder.decode(ProfileOut.self, from: Data(json.utf8))
        #expect(profile.displayName == "Alice")
        #expect(profile.avatarUrl == nil)
        #expect(profile.id.uuidString.lowercased() == "00000000-0000-0000-0000-000000000001")
    }

    @Test("ProfileOut with null display_name decodes to nil")
    func profileOutNullDisplayName() throws {
        let json = """
        {
            "id": "00000000-0000-0000-0000-000000000001",
            "display_name": null,
            "avatar_url": null,
            "created_at": "2026-01-01T00:00:00Z"
        }
        """

        let profile = try decoder.decode(ProfileOut.self, from: Data(json.utf8))
        #expect(profile.displayName == nil)
    }
}
