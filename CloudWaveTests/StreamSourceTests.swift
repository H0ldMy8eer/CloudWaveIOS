import Foundation
import Testing

@testable import CloudWave

/// Разворачивание `GET /api/stream/{id}` в адрес, по которому реально лежит аудио.
///
/// Смысл проверки: presigned-ссылку S3 плеер должен получать без заголовка
/// `Authorization`. Если `URLSession` пройдёт по редиректу сама или заголовок
/// уедет вместе с адресом, S3 ответит `Unsupported Authorization Type`, и
/// вместо музыки будет тишина.
@Suite("Адрес стрима")
struct StreamSourceTests {

    private static let baseURL = URL(string: "https://api.example.test")!
    private static let presigned = "https://bucket.s3.example.test/tracks/x.mp3?X-Amz-Signature=abc"

    private func makeClient() -> APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return APIClient(
            baseURL: Self.baseURL,
            tokens: TokenProvider(baseURL: Self.baseURL),
            session: URLSession(configuration: configuration)
        )
    }

    @Test("Редирект разворачивается, заголовки к S3 не уезжают")
    func resolvesRedirect() async throws {
        StubProtocol.respond = { request in
            #expect(request.url?.path == "/api/stream/\(TrackID.value.uuidString.lowercased())")
            return StubProtocol.Response(
                status: 302,
                headers: ["Location": Self.presigned]
            )
        }
        defer { StubProtocol.respond = nil }

        let source = try await makeClient().streamSource(for: TrackID.value)

        #expect(source.url.absoluteString == Self.presigned)
        #expect(source.headers.isEmpty)
    }

    @Test("Если сервер отдаёт байты сам, остаёмся на его адресе")
    func keepsDirectResponse() async throws {
        StubProtocol.respond = { _ in
            StubProtocol.Response(status: 206, headers: ["Content-Type": "audio/mpeg"])
        }
        defer { StubProtocol.respond = nil }

        let source = try await makeClient().streamSource(for: TrackID.value)

        #expect(source.url.host() == Self.baseURL.host())
    }

    @Test("Ошибку сервера пробрасываем наружу")
    func propagatesFailure() async throws {
        StubProtocol.respond = { _ in StubProtocol.Response(status: 404, headers: [:]) }
        defer { StubProtocol.respond = nil }

        await #expect(throws: APIError.notFound) {
            _ = try await makeClient().streamSource(for: TrackID.value)
        }
    }
}

private enum TrackID {
    static let value = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
}

/// Подменяет сеть: отвечает тем, что положили в `respond`.
private final class StubProtocol: URLProtocol, @unchecked Sendable {

    struct Response {
        let status: Int
        let headers: [String: String]
    }

    nonisolated(unsafe) static var respond: ((URLRequest) -> Response)?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let respond = Self.respond else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let stub = respond(request)
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: stub.status,
            httpVersion: "HTTP/1.1",
            headerFields: stub.headers
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
