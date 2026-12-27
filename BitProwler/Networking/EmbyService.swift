import Foundation

final class EmbyService {
    private let urlSession: URLSession

    init(urlSession: URLSession = .shared) {
        self.urlSession = urlSession
    }

    private func buildURL(baseURL: String, path: String, queryItems: [URLQueryItem] = []) throws -> URL {
        var trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
            trimmed = "http://\(trimmed)"
        }
        let cleanPath = path.hasPrefix("/") ? String(path.dropFirst()) : path
        let fullString: String
        if trimmed.lowercased().hasSuffix("/emby") {
            fullString = "\(trimmed)/\(cleanPath)"
        } else {
            fullString = "\(trimmed)/emby/\(cleanPath)"
        }

        guard var components = URLComponents(string: fullString) else {
            throw AppError.invalidURL
        }
        if !queryItems.isEmpty {
            components.queryItems = queryItems
        }
        guard let url = components.url else {
            throw AppError.invalidURL
        }
        return url
    }

    private func performRequest(_ url: URL, apiKey: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(apiKey.trimmingCharacters(in: .whitespacesAndNewlines), forHTTPHeaderField: "X-Emby-Token")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AppError.unknownError
        }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 401 || http.statusCode == 403 {
                throw AppError.authenticationFailed
            }
            throw AppError.httpError(statusCode: http.statusCode)
        }
        return data
    }

    func testConnection(config: EmbyConfig) async throws -> Int {
        let url = try buildURL(baseURL: config.url, path: "Items", queryItems: [
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series"),
            URLQueryItem(name: "Limit", value: "1")
        ])
        let data = try await performRequest(url, apiKey: config.apiKey)
        let response = try JSONDecoder().decode(EmbyItemsResponse<EmbyIndexItem>.self, from: data)
        return response.totalRecordCount ?? response.items.count
    }

    func fetchLibraryIndex(config: EmbyConfig) async throws -> [EmbyIndexItem] {
        let url = try buildURL(baseURL: config.url, path: "Items", queryItems: [
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "IncludeItemTypes", value: "Movie,Series"),
            URLQueryItem(name: "Fields", value: "ProviderIds,ProductionYear,OriginalTitle,Path")
        ])
        let data = try await performRequest(url, apiKey: config.apiKey)
        let response = try JSONDecoder().decode(EmbyItemsResponse<EmbyIndexItem>.self, from: data)
        return response.items
    }

    func fetchItemDetails(itemIds: [String], config: EmbyConfig) async throws -> [EmbyItemDetail] {
        guard !itemIds.isEmpty else { return [] }
        let url = try buildURL(baseURL: config.url, path: "Items", queryItems: [
            URLQueryItem(name: "Ids", value: itemIds.joined(separator: ",")),
            URLQueryItem(name: "Fields", value: "MediaSources,MediaStreams,Path,ProviderIds,ProductionYear,OriginalTitle")
        ])
        let data = try await performRequest(url, apiKey: config.apiKey)
        let response = try JSONDecoder().decode(EmbyItemsResponse<EmbyItemDetail>.self, from: data)
        return response.items
    }

    func fetchSeriesEpisodes(seriesId: String, config: EmbyConfig) async throws -> [EmbyEpisodeItem] {
        let url = try buildURL(baseURL: config.url, path: "Items", queryItems: [
            URLQueryItem(name: "ParentId", value: seriesId),
            URLQueryItem(name: "Recursive", value: "true"),
            URLQueryItem(name: "IncludeItemTypes", value: "Episode"),
            URLQueryItem(name: "Fields", value: "MediaSources,MediaStreams,Path")
        ])
        let data = try await performRequest(url, apiKey: config.apiKey)
        let response = try JSONDecoder().decode(EmbyItemsResponse<EmbyEpisodeItem>.self, from: data)
        return response.items
    }
}
