import XCTest
@testable import MeltCore

final class JWTTests: XCTestCase {
    func testExpiration() throws {
        // {"alg":"none"} . {"exp":1764720000,"sub":"a"} in base64url
        func b64url(_ s: String) -> String {
            Data(s.utf8).base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }
        let token = "\(b64url(#"{"alg":"none"}"#)).\(b64url(#"{"exp":1764720000,"sub":"a?"}"#)).sig"
        XCTAssertEqual(JWT.expiration(token), Date(timeIntervalSince1970: 1_764_720_000))
        XCTAssertNil(JWT.expiration("not-a-jwt"))
    }
}

final class RetryAfterTests: XCTestCase {
    private func response(_ value: String) -> HTTPURLResponse {
        HTTPURLResponse(url: URL(string: "https://example.com")!, statusCode: 429, httpVersion: nil, headerFields: ["Retry-After": value])!
    }

    func testRetryAfterIsClamped() {
        XCTAssertEqual(HTTPClient.retryAfter(response("120")), 120)
        XCTAssertEqual(HTTPClient.retryAfter(response("9223372036854775808")), HTTPClient.maxRetryAfter)
        XCTAssertEqual(HTTPClient.retryAfter(response("-5")), 0)
        XCTAssertNil(HTTPClient.retryAfter(response("inf")))
    }
}
