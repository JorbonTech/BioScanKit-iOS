import Foundation

/// 系统已接收交易但尚待批准；不属于失败或用户取消。
public struct PurchasePendingError: Error, Sendable {
    public init() {}
}

/// 商品加载为空或不完整时，供宿主 App 附加可诊断的原因。
public struct BillingProductsLoadDiagnostics: Equatable, Sendable {
    public let reason: String?
    public let offeringState: String?
    public let offeringID: String?
    public let offeringProductIDs: [String]
    public let requestedProductIDs: [String]
    public let missingProductIDs: [String]
    public let errorDomain: String?
    public let errorCode: Int?

    public init(
        reason: String? = nil,
        offeringState: String? = nil,
        offeringID: String? = nil,
        offeringProductIDs: [String] = [],
        requestedProductIDs: [String] = [],
        missingProductIDs: [String] = [],
        errorDomain: String? = nil,
        errorCode: Int? = nil
    ) {
        self.reason = reason
        self.offeringState = offeringState
        self.offeringID = offeringID
        self.offeringProductIDs = offeringProductIDs
        self.requestedProductIDs = requestedProductIDs
        self.missingProductIDs = missingProductIDs
        self.errorDomain = errorDomain
        self.errorCode = errorCode
    }
}

@MainActor
public protocol BillingClient: AnyObject {
    func loadProducts(identifiers: [String]) async throws -> [BillingProduct]
    func purchase(productID: String) async throws -> PurchaseResult
    func restorePurchases() async throws -> EntitlementState
    func refreshEntitlements() async throws -> EntitlementState
    var lastProductsLoadDiagnostics: BillingProductsLoadDiagnostics? { get }
}

public extension BillingClient {
    var lastProductsLoadDiagnostics: BillingProductsLoadDiagnostics? { nil }
}

@MainActor
public final class ClosureBillingClient: BillingClient {
    private let loadProductsClosure: ([String]) async throws -> [BillingProduct]
    private let purchaseClosure: (String) async throws -> PurchaseResult
    private let restoreClosure: () async throws -> EntitlementState
    private let refreshClosure: () async throws -> EntitlementState

    public init(
        loadProducts: @escaping ([String]) async throws -> [BillingProduct],
        purchase: @escaping (String) async throws -> PurchaseResult,
        restorePurchases: @escaping () async throws -> EntitlementState,
        refreshEntitlements: @escaping () async throws -> EntitlementState
    ) {
        loadProductsClosure = loadProducts
        purchaseClosure = purchase
        restoreClosure = restorePurchases
        refreshClosure = refreshEntitlements
    }

    public func loadProducts(identifiers: [String]) async throws -> [BillingProduct] {
        try await loadProductsClosure(identifiers)
    }

    public func purchase(productID: String) async throws -> PurchaseResult {
        try await purchaseClosure(productID)
    }

    public func restorePurchases() async throws -> EntitlementState {
        try await restoreClosure()
    }

    public func refreshEntitlements() async throws -> EntitlementState {
        try await refreshClosure()
    }
}
