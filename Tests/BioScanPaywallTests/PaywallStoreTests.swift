import XCTest
@testable import BioScanPaywall

@MainActor
final class PaywallStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "PaywallStoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    func testConsumableWithoutTransactionIDDoesNotDeliverCredits() async {
        let store = makeStore(transactionID: nil)

        await store.load()
        await store.purchaseSelectedProduct()

        XCTAssertEqual(store.creditBalance.paid, 0)
        XCTAssertEqual(store.operation, .idle)
        XCTAssertEqual(store.notice?.title, "Purchase Failed")
        XCTAssertTrue(store.notice?.message.contains("could not be confirmed") == true)
    }

    func testConsumableWithTransactionIDIsDeliveredExactlyOnce() async {
        let store = makeStore(transactionID: "transaction-1")

        await store.load()
        await store.purchaseSelectedProduct()
        XCTAssertEqual(store.creditBalance.paid, 5)
        XCTAssertEqual(store.operation, .succeeded)

        store.clearTransientOperation()
        await store.purchaseSelectedProduct()
        XCTAssertEqual(store.creditBalance.paid, 5)
        XCTAssertEqual(store.notice?.title, "Purchase Failed")
    }

    func testPendingPurchaseDoesNotDeliverCreditsOrShowFailure() async {
        var events: [PaywallEvent] = []
        let store = makeStore(transactionID: nil, pending: true, track: { events.append($0) })
        await store.load()
        await store.purchaseSelectedProduct()
        XCTAssertEqual(store.creditBalance.paid, 0)
        XCTAssertEqual(store.operation, .idle)
        XCTAssertEqual(store.notice?.title, "Waiting for Approval")
        XCTAssertTrue(events.contains(.purchaseBlocked(reason: "payment_pending")))
        XCTAssertFalse(events.contains { if case .purchaseFailed = $0 { return true }; return false })
        XCTAssertFalse(store.recoveryCoordinator?.isOfferPresented ?? false)
    }

    func testPurchaseFailurePreservesSystemErrorAndClearsOnNextAttempt() async {
        var failures: [NSError] = []
        let store = makeStore(transactionID: "retry", failure: NSError(domain: NSURLErrorDomain, code: -1009), track: { _ in })
        await store.load()
        await store.purchaseSelectedProduct()
        if let error = store.lastPurchaseError { failures.append(error) }
        XCTAssertEqual(failures.first?.domain, NSURLErrorDomain)
        XCTAssertEqual(failures.first?.code, -1009)
        await store.purchaseSelectedProduct()
        XCTAssertNil(store.lastPurchaseError)
        XCTAssertEqual(store.creditBalance.paid, 5)
    }

    func testEmptyProductsExposeDiagnosticsAndFinishLoading() async {
        var events: [PaywallEvent] = []
        let diagnostics = BillingProductsLoadDiagnostics(
            reason: "offering_missing_product",
            offeringState: "loaded",
            offeringID: "ofrng_default",
            offeringProductIDs: ["other.product"],
            requestedProductIDs: ["credits-5"],
            missingProductIDs: ["credits-5"]
        )
        let store = makeStore(
            transactionID: nil,
            products: [],
            diagnostics: diagnostics,
            track: { events.append($0) }
        )

        await store.load()

        XCTAssertTrue(store.products.isEmpty)
        XCTAssertTrue(store.hasFinishedProductsLoad)
        XCTAssertEqual(store.operation, .idle)
        XCTAssertEqual(store.lastProductsLoadDiagnostics?.reason, "offering_missing_product")
        XCTAssertEqual(store.lastProductsLoadDiagnostics?.offeringState, "loaded")
        XCTAssertEqual(store.lastProductsLoadDiagnostics?.offeringProductIDs, ["other.product"])
        XCTAssertTrue(events.contains(.productsLoaded(count: 0, state: "empty")))
    }

    func testEmptyProductsWithoutClientDiagnosticsUseFallbackReason() async {
        let store = makeStore(transactionID: nil, products: [])

        await store.load()

        XCTAssertTrue(store.products.isEmpty)
        XCTAssertEqual(store.lastProductsLoadDiagnostics?.reason, "no_products_returned")
        XCTAssertEqual(store.lastProductsLoadDiagnostics?.missingProductIDs, ["credits-5"])
    }

    func testRetryAfterEmptyProductsPopulatesProductsAndClearsDiagnostics() async {
        let client = DiagnosticBillingClient(
            products: [],
            diagnostics: BillingProductsLoadDiagnostics(
                reason: "offerings_fetch_failed",
                offeringState: "fetch_failed",
                requestedProductIDs: ["credits-5"],
                missingProductIDs: ["credits-5"],
                errorDomain: "RevenueCat.ErrorCode",
                errorCode: 23
            )
        )
        let store = makeStore(transactionID: nil, client: client)

        await store.load()
        XCTAssertTrue(store.products.isEmpty)
        XCTAssertEqual(store.lastProductsLoadDiagnostics?.errorCode, 23)

        client.products = [
            BillingProduct(id: "credits-5", localizedPrice: "$0.99", price: 0.99)
        ]
        client.diagnostics = nil

        await store.load()

        XCTAssertEqual(store.products["credits-5"]?.localizedPrice, "$0.99")
        XCTAssertTrue(store.hasFinishedProductsLoad)
        XCTAssertNil(store.lastProductsLoadDiagnostics)
    }

    private func makeStore(
        transactionID: String?, pending: Bool = false, failure: NSError? = nil,
        products: [BillingProduct]? = nil,
        diagnostics: BillingProductsLoadDiagnostics? = nil,
        client providedClient: DiagnosticBillingClient? = nil,
        track: @escaping @MainActor (PaywallEvent) -> Void = { _ in }
    ) -> PaywallStore {
        let product = PaywallProduct(
            id: "credits-5",
            kind: .credits(5),
            title: "Five credits",
            subtitle: "Five identifications"
        )
        var nextFailure = failure
        let client: any BillingClient
        if let providedClient {
            client = providedClient
        } else if let products {
            client = DiagnosticBillingClient(products: products, diagnostics: diagnostics)
        } else {
            client = ClosureBillingClient(
                loadProducts: { _ in
                    [BillingProduct(id: product.id, localizedPrice: "$0.99", price: 0.99)]
                },
                purchase: { _ in
                    if let error = nextFailure {
                        nextFailure = nil
                        throw error
                    }
                    if pending { throw PurchasePendingError() }
                    return PurchaseResult(
                        wasCancelled: false,
                        transactionID: transactionID,
                        entitlement: .standard
                    )
                },
                restorePurchases: { .standard },
                refreshEntitlements: { .standard }
            )
        }
        let ledger = CreditLedger(
            configuration: CreditStorageConfiguration(
                freeCredits: .remaining(key: "free", initialAllowance: 0),
                bonusCreditsKey: "bonus",
                paidCreditsKey: "paid",
                lifetimeCache: .boolean(key: "lifetime"),
                didSeedFreeCreditsKey: "seeded",
                processedTransactionIDsKey: "transactions"
            ),
            defaults: defaults
        )
        return PaywallStore(
            configuration: PaywallConfiguration(
                style: .iNature,
                catalog: PurchaseCatalog(
                    products: [product],
                    lifetimeProductIDs: [],
                    defaultProductID: product.id
                ),
                purchaseRecovery: nil
            ),
            billingClient: client,
            creditLedger: ledger,
            actions: PaywallActions(dismiss: {}, track: track)
        )
    }
}


@MainActor
private final class DiagnosticBillingClient: BillingClient {
    var products: [BillingProduct]
    var diagnostics: BillingProductsLoadDiagnostics?

    init(products: [BillingProduct], diagnostics: BillingProductsLoadDiagnostics?) {
        self.products = products
        self.diagnostics = diagnostics
    }

    var lastProductsLoadDiagnostics: BillingProductsLoadDiagnostics? {
        diagnostics
    }

    func loadProducts(identifiers: [String]) async throws -> [BillingProduct] {
        products.filter { identifiers.contains($0.id) }
    }

    func purchase(productID: String) async throws -> PurchaseResult {
        PurchaseResult(wasCancelled: false, transactionID: nil, entitlement: .standard)
    }

    func restorePurchases() async throws -> EntitlementState { .standard }

    func refreshEntitlements() async throws -> EntitlementState { .standard }
}
