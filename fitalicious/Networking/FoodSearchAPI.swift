//
//  FoodSearchAPI.swift
//  fitalicious
//
//  External food search: Open Food Facts (no key) + USDA FoodData Central
//  (activates when Secrets.usdaAPIKey is set). Results are normalized to
//  per-100g macros to match the foods table.
//

import Foundation

struct FoodSearchResult: Identifiable, Hashable {
    let source: FoodSource
    let externalID: String
    let name: String
    let brand: String?
    let barcode: String?
    let caloriesPer100g: Double
    let proteinPer100g: Double
    let carbsPer100g: Double
    let fatPer100g: Double

    var id: String { "\(source.rawValue):\(externalID)" }
}

enum FoodSearchAPI {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 12
        return URLSession(configuration: config)
    }()

    /// Both providers, concurrently. A provider failing (or USDA having no
    /// key) just contributes an empty list.
    static func search(query: String) async -> (usda: [FoodSearchResult], openFoodFacts: [FoodSearchResult]) {
        async let usda = (try? searchUSDA(query: query)) ?? []
        async let off = (try? searchOpenFoodFacts(query: query)) ?? []
        return await (usda, off)
    }

    // MARK: - Open Food Facts

    static func searchOpenFoodFacts(query: String) async throws -> [FoodSearchResult] {
        // us. subdomain = US-market products; lc=en + product_name_en keeps
        // names in English instead of the product's origin language.
        var components = URLComponents(string: "https://us.openfoodfacts.org/cgi/search.pl")!
        components.queryItems = [
            .init(name: "search_terms", value: query),
            .init(name: "search_simple", value: "1"),
            .init(name: "action", value: "process"),
            .init(name: "json", value: "1"),
            .init(name: "lc", value: "en"),
            .init(name: "page_size", value: "20"),
            .init(name: "fields", value: "code,product_name,product_name_en,brands,nutriments"),
        ]
        let data = try await fetch(components.url!)
        let response = try JSONDecoder().decode(OFFSearchResponse.self, from: data)
        return response.products.compactMap { $0.asResult }
    }

    static func lookupBarcode(_ code: String) async throws -> FoodSearchResult? {
        // world. host: a scanned product may not be in the US catalog.
        let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?lc=en&fields=code,product_name,product_name_en,brands,nutriments")!
        let data = try await fetch(url)
        let response = try? JSONDecoder().decode(OFFProductResponse.self, from: data)
        return response?.product?.asResult
    }

    private struct OFFSearchResponse: Decodable {
        let products: [OFFProduct]
    }

    private struct OFFProductResponse: Decodable {
        let product: OFFProduct?
    }

    private struct OFFProduct: Decodable {
        let code: String?
        let productName: String?
        let productNameEn: String?
        let brands: String?
        let nutriments: OFFNutriments?

        enum CodingKeys: String, CodingKey {
            case code, brands, nutriments
            case productName = "product_name"
            case productNameEn = "product_name_en"
        }

        var asResult: FoodSearchResult? {
            let englishName = [productNameEn, productName]
                .compactMap { $0 }
                .first { !$0.isEmpty }
            guard let code, let name = englishName,
                  let kcal = nutriments?.kcal100 else { return nil }
            return FoodSearchResult(
                source: .openfoodfacts,
                externalID: code,
                name: name,
                brand: brands?.components(separatedBy: ",").first?.trimmingCharacters(in: .whitespaces),
                barcode: code,
                caloriesPer100g: kcal,
                proteinPer100g: nutriments?.proteins100 ?? 0,
                carbsPer100g: nutriments?.carbs100 ?? 0,
                fatPer100g: nutriments?.fat100 ?? 0
            )
        }
    }

    /// OFF sends numbers as Double or String depending on the product; decode both.
    private struct OFFNutriments: Decodable {
        let kcal100: Double?
        let proteins100: Double?
        let carbs100: Double?
        let fat100: Double?

        enum CodingKeys: String, CodingKey {
            case kcal100 = "energy-kcal_100g"
            case proteins100 = "proteins_100g"
            case carbs100 = "carbohydrates_100g"
            case fat100 = "fat_100g"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            kcal100 = Self.flexibleDouble(container, .kcal100)
            proteins100 = Self.flexibleDouble(container, .proteins100)
            carbs100 = Self.flexibleDouble(container, .carbs100)
            fat100 = Self.flexibleDouble(container, .fat100)
        }

        private static func flexibleDouble(_ container: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Double? {
            if let value = try? container.decode(Double.self, forKey: key) { return value }
            if let string = try? container.decode(String.self, forKey: key) { return Double(string) }
            return nil
        }
    }

    // MARK: - USDA FoodData Central

    static func searchUSDA(query: String) async throws -> [FoodSearchResult] {
        guard let key = Secrets.usdaAPIKey, !key.isEmpty else { return [] }
        var components = URLComponents(string: "https://api.nal.usda.gov/fdc/v1/foods/search")!
        components.queryItems = [
            .init(name: "api_key", value: key),
            .init(name: "query", value: query),
            .init(name: "pageSize", value: "20"),
            .init(name: "dataType", value: "Foundation,SR Legacy,Branded"),
        ]
        let data = try await fetch(components.url!)
        let response = try JSONDecoder().decode(USDASearchResponse.self, from: data)
        return response.foods.compactMap { $0.asResult }
    }

    private struct USDASearchResponse: Decodable {
        let foods: [USDAFood]
    }

    private struct USDAFood: Decodable {
        let fdcId: Int
        let description: String
        let brandName: String?
        let gtinUpc: String?
        let foodNutrients: [USDANutrient]

        var asResult: FoodSearchResult? {
            func value(_ ids: Set<Int>) -> Double? {
                foodNutrients.first { ids.contains($0.nutrientId) }?.value
            }
            // 1008 = kcal, 2047/2048 = newer energy ids
            guard let kcal = value([1008, 2047, 2048]) else { return nil }
            return FoodSearchResult(
                source: .usda,
                externalID: String(fdcId),
                name: description.capitalized,
                brand: brandName,
                barcode: gtinUpc,
                caloriesPer100g: kcal,
                proteinPer100g: value([1003]) ?? 0,
                carbsPer100g: value([1005]) ?? 0,
                fatPer100g: value([1004]) ?? 0
            )
        }
    }

    private struct USDANutrient: Decodable {
        let nutrientId: Int
        let value: Double?

        var unwrappedValue: Double { value ?? 0 }
    }

    // MARK: - Shared

    private static func fetch(_ url: URL, isRetry: Bool = false) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("fitalicious iOS (personal fitness app)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        // OFF throttles bursts with 503s; a single spaced retry usually clears it.
        if http.statusCode == 503, !isRetry {
            try await Task.sleep(for: .seconds(1.2))
            return try await fetch(url, isRetry: true)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
