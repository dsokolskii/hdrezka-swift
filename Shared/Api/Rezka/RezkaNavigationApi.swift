import Foundation

struct NavigationRezkaApi {

    private let httpClient = RezkaHTTPClient()
    
    func fetch() async throws -> NavigationPayload {
        try await fetchNavigation(from: generateNavigationUrl())
    }
    
    private func fetchNavigation(from url: URL) async throws -> NavigationPayload {
        let request = request(for: url)
        
        let (data, _) = try await httpClient.data(for: request, domain: .navigationRezkaApi)
        let html = String(decoding: data, as: UTF8.self)
        guard !html.isEmpty else {
            throw DataError.generate(for: .navigationRezkaApi, error: .empty)
        }

        guard !html.isRezkaLoginPage else {
            throw DataError.generate(for: .navigationRezkaApi, error: .authorization)
        }
        
        let response = try NavigationRezkaApiResponse(from: html)
        return NavigationPayload(categories: response.categories, userProfile: response.userProfile)
    }
    
    func generateNavigationUrl() -> URL {
        URL(string: ConstantsApi.server)!
    }
    
    private func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = ApiConstants.HttpMethod.get.rawValue
        request.setValue(ApiConstants.userAgent, forHTTPHeaderField: ApiConstants.userAgentKey)
        request.addValue(ApiConstants.defaultContentType, forHTTPHeaderField: ApiConstants.contentTypeKey)
        request.addValue(ApiConstants.AcceptTypeHtml, forHTTPHeaderField: ApiConstants.AcceptTypeKey)
        return request
    }
}
