import Foundation

struct RezkaHTTPClient {
    private let session: URLSession

    init(session: URLSession = RezkaURLSession.shared) {
        self.session = session
    }

    func data(for request: URLRequest, domain: ApiConstants.Domains, acceptedStatusCodes: ClosedRange<Int> = 200...299) async throws -> (data: Data, response: HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else {
            throw DataError.generate(for: domain, error: .bad)
        }
        guard acceptedStatusCodes.contains(response.statusCode) else {
            throw DataError.generate(for: domain, error: .server)
        }
        return (data, response)
    }
}
