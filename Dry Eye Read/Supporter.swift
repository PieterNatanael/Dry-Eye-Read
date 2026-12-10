//
//  Supporter.swift
//  Just Tell Me
//
//  How Just Tell Me makes money (the Sing LOOP model): a useful app is free for
//  everyone, and Supporters get more. ONE monthly subscription
//  (com.justtellme.ios.supporter.monthly, $0.99). Nothing else is for sale: no
//  tips, no yearly plan, no lifetime purchase. The Mac and Vision Pro apps
//  have their own subscriptions.
//
//  Free, always: everything the original Dry Eye Read had (text box, bigger
//  text, the Read tab), Soft mode, reading aloud with the best voice for each
//  language, speed, highlighting, Paste & Read, the Share sheet, the speaker,
//  the Lock Screen player, fonts, spacing.
//  Supporters get: the quick AI buttons (every tap costs money to run), any
//  voice (male, female and more: never "every voice on your iPhone", which
//  sounds like we lock the phone's own voices away), Loop, the Warm, Night, High Contrast and
//  Yellow on Black themes, and Save as Audio. Never move a free feature behind
//  the plan.
//
//  Exception: the iPhone app (Dry Eye Read) used to be a paid download. Anyone
//  who downloaded it while it was paid is a Supporter for life (see
//  SupporterStore.checkLifetime). As on the Mac, the cutoff is the original
//  download DATE, read from our server (paidUntil, JTM_IOS_LAST_PAID_DAY), so it
//  can be set or corrected without an app update.
//
//  Status is never trusted from a saved flag alone: it is re-read from Apple's
//  signed transactions at launch, whenever the app becomes active, and whenever
//  a transaction changes. The AI server checks the same signed proof again
//  (supportProof), so a changed flag on the device unlocks nothing.
//

import SwiftUI
import UIKit
import StoreKit

enum SupporterKeys {
    /// Mirror of the live state, written by SupporterStore.
    static let isSupporter = "supporterIsActive"
    /// Set when Apple's record shows the app was bought while it was paid; cleared only if
    /// the server's cutoff later shows it wasn't (recheckLifetime).
    static let lifetime = "supporterLifetime"
    /// The end of the last paid month seen, while the plan was set to renew. Lets
    /// a Supporter who is offline past their renewal day stay one (offlineGrace).
    static let renewsUntil = "supporterRenewsUntil"
}

/// Links Apple requires next to an auto-renewing subscription (App Review guideline 3.1.2).
/// The same two URLs belong in App Store Connect (Terms in the description or EULA field,
/// Privacy in the Privacy Policy URL field).
enum SupporterLinks {
    static let terms = URL(string: "https://gogoodmood.com/apps/en/just-tell-me/terms/")!
    static let privacy = URL(string: "https://gogoodmood.com/apps/en/just-tell-me/privacy/")!
}

// MARK: - Store (StoreKit 2)

@MainActor
final class SupporterStore: ObservableObject {
    static let shared = SupporterStore()

    static let monthlyID = "com.justtellme.ios.supporter.monthly"

    @Published private(set) var monthly: Product?
    @Published private(set) var isSupporter: Bool
    /// Downloaded the app while it was paid: a Supporter for life.
    @Published private(set) var isLifetime: Bool
    /// The monthly plan is active (can be true alongside `isLifetime`).
    @Published private(set) var hasMonthly = false
    @Published private(set) var isLoading = false
    /// A short thank-you or error line for the Supporter screen.
    @Published var notice: String?

    private var started = false
    private var updatesTask: Task<Void, Never>?
    private var activeObserver: NSObjectProtocol?

    private init() {
        isSupporter = UserDefaults.standard.bool(forKey: SupporterKeys.isSupporter)
        isLifetime = UserDefaults.standard.bool(forKey: SupporterKeys.lifetime)
    }

    /// Call once at launch. Listens for transaction changes (renewals, refunds,
    /// purchases made on another device), then reads the current state and the price.
    func start() {
        guard !started else { return }
        started = true
        updatesTask = Task { [weak self] in
            for await result in StoreKit.Transaction.updates {
                await self?.handle(result)
            }
        }
        activeObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { await self?.refreshEntitlements() }
        }
        Task {
            await refreshEntitlements()
            await fetchProduct()
        }
    }

    // MARK: Entitlements

    /// Asks StoreKit whether the subscription is active right now. Expired,
    /// refunded and revoked transactions are not counted.
    func refreshEntitlements() async {
        var active = false
        var current: StoreKit.Transaction?
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == Self.monthlyID,
                  transaction.revocationDate == nil else { continue }
            if let expiry = transaction.expirationDate, expiry <= Date() { continue }
            active = true
            current = transaction
        }
        if let current { await rememberRenewal(of: current) }
        hasMonthly = active
        await checkLifetime(refresh: false)
        #if DEBUG
        // Development only (launch arguments -Debug.forceSupporter YES / -Debug.forceLifetime YES):
        // see the Supporter features or the lifetime screen without buying. Not in release builds.
        if UserDefaults.standard.bool(forKey: "Debug.forceSupporter") { active = true }
        if UserDefaults.standard.bool(forKey: "Debug.forceLifetime") { isLifetime = true }
        #endif
        isSupporter = active || isLifetime || Self.inOfflineGrace()
        UserDefaults.standard.set(isSupporter, forKey: SupporterKeys.isSupporter)
    }

    // MARK: Offline grace

    /// How long a Supporter whose plan was set to renew stays one past the last
    /// paid day the device knows of. Offline, the App Store can't tell the device
    /// about the renewal, and without this the colors, voices and themes would
    /// lock on the renewal day until the next time online. Only what's on the
    /// device is unlocked; the Claude buttons are checked by the server.
    nonisolated static let offlineGrace: TimeInterval = 7 * 24 * 3600

    /// Notes the paid month's end while the plan is set to renew, or forgets it
    /// once it's cancelled (no grace then: it ends on its last paid day).
    private func rememberRenewal(of transaction: StoreKit.Transaction) async {
        guard let expiry = transaction.expirationDate else { return }
        var renews = true       // not known (offline): it renewed before, so assume it still does
        if let status = await transaction.subscriptionStatus,
           case .verified(let renewal) = status.renewalInfo {
            renews = renewal.willAutoRenew
        }
        if renews {
            UserDefaults.standard.set(expiry, forKey: SupporterKeys.renewsUntil)
        } else {
            UserDefaults.standard.removeObject(forKey: SupporterKeys.renewsUntil)
        }
    }

    /// Within a week of the last paid day of a plan that was set to renew.
    nonisolated static func inOfflineGrace(now: Date = Date()) -> Bool {
        guard let until = UserDefaults.standard.object(forKey: SupporterKeys.renewsUntil) as? Date else { return false }
        return now < until.addingTimeInterval(offlineGrace)
    }

    /// Signed proof of support for the AI server: the subscription's transaction,
    /// or Apple's app purchase record for lifetime Supporters. The server checks
    /// Apple's signature itself. Nil when the person isn't a Supporter.
    func supportProof() async -> String? {
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == Self.monthlyID,
                  transaction.revocationDate == nil else { continue }
            if let expiry = transaction.expirationDate, expiry <= Date() { continue }
            return result.jwsRepresentation
        }
        if isLifetime, let app = try? await AppTransaction.shared {
            return app.jwsRepresentation
        }
        return nil
    }

    // MARK: Lifetime Supporters (bought while the app was paid)

    /// When the iPhone app stopped being a paid download. It comes from our server
    /// (GET /api/jtm/config, set as JTM_IOS_LAST_PAID_DAY in Cloudflare) rather than
    /// being built in, so it can be set or corrected without an app update. The
    /// AI server uses the same value.
    nonisolated static let configURL = URL(string: "https://gogoodmood.com/api/jtm/config")!

    /// The server's answer, kept for an hour so the app doesn't ask on every activation.
    private var paidUntilCache: (value: Date?, fetched: Date)?

    private func paidUntil() async -> Date? {
        if let cache = paidUntilCache, Date().timeIntervalSince(cache.fetched) < 3600 { return cache.value }
        guard let value = await Self.fetchPaidUntil() else { return nil } // offline: ask again next time
        paidUntilCache = (value.date, Date())
        return value.date
    }

    /// The server's answer: `date` is nil when no cutoff is set (nobody is lifetime yet).
    struct PaidUntil { let date: Date? }

    /// nil when the server couldn't be reached.
    nonisolated static func fetchPaidUntil() async -> PaidUntil? {
        struct Config: Decodable { let ios_paid_until: String? }
        guard let (data, response) = try? await URLSession.shared.data(from: configURL),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let config = try? JSONDecoder().decode(Config.self, from: data) else { return nil }
        return PaidUntil(date: config.ios_paid_until.flatMap(parseDate))
    }

    nonisolated static func parseDate(_ string: String) -> Date? {
        let parser = ISO8601DateFormatter()
        parser.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = parser.date(from: string) { return date }
        parser.formatOptions = [.withInternetDateTime]
        return parser.date(from: string)
    }

    /// True when the original download happened while the app was paid.
    nonisolated static func isPaidDownload(_ originalPurchase: Date, paidUntil: Date?) -> Bool {
        guard let paidUntil else { return false }
        return originalPurchase <= paidUntil
    }

    /// For a saved lifetime: false only when the server gives a firm cutoff and
    /// the original download came after it. No answer, or no cutoff set, keeps it.
    nonisolated static func lifetimeStillHolds(_ originalPurchase: Date, paidUntil: Date?) -> Bool {
        guard let paidUntil else { return true }
        return originalPurchase <= paidUntil
    }

    /// Reads Apple's signed record of the original download. Only production records count:
    /// sandbox, TestFlight and Xcode builds report a made-up original purchase. Once granted,
    /// it's saved, so it works offline. A saved lifetime is checked again against the server's
    /// cutoff (recheckLifetime): until 2026-12-10 the cutoff was a placeholder in the future,
    /// and people who downloaded the free app after the 2026-12-09 release got it by mistake.
    /// `refresh` may ask the person to sign in, so it's only used from Restore (a tap), never
    /// at launch.
    private func checkLifetime(refresh: Bool) async {
        if isLifetime {
            await recheckLifetime()
            return
        }
        #if DEBUG
        // Development builds have no App Store purchase record (iOS would ask to sign in) and
        // can never qualify anyway. Use -Debug.forceLifetime YES to see the lifetime screen.
        return
        #else
        do {
            let result = refresh ? try await AppTransaction.refresh() : try await AppTransaction.shared
            guard case .verified(let app) = result, app.environment == .production else { return }
            // Never saved as "not lifetime": if the server can't be reached or the
            // cutoff changes, the next check decides again.
            guard Self.isPaidDownload(app.originalPurchaseDate, paidUntil: await paidUntil()) else { return }
            isLifetime = true
            UserDefaults.standard.set(true, forKey: SupporterKeys.lifetime)
        } catch {
            // No record yet (offline, not signed in): try again next time.
        }
        #endif
    }

    /// Takes back a saved lifetime that the server's cutoff no longer allows: only
    /// with a firm cutoff from the server and Apple's verified production record
    /// of a later first download. Offline, no cutoff, no record: it stays.
    private func recheckLifetime() async {
        #if DEBUG
        // Development builds have no production record (-Debug.forceLifetime is applied later).
        return
        #else
        guard case .verified(let app)? = try? await AppTransaction.shared,
              app.environment == .production,
              let cutoff = await paidUntil(),
              !Self.lifetimeStillHolds(app.originalPurchaseDate, paidUntil: cutoff) else { return }
        isLifetime = false
        UserDefaults.standard.removeObject(forKey: SupporterKeys.lifetime)
        #endif
    }

    /// True for people who had Dry Eye Read before this version: Apple's record
    /// of their first download is older than today. Used once, on the first
    /// launch, to open on the Read tab they know.
    nonisolated static func downloadedBeforeToday() async -> Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "Debug.upgrader")
        #else
        guard case .verified(let app)? = try? await AppTransaction.shared,
              app.environment == .production else { return false }
        return Date().timeIntervalSince(app.originalPurchaseDate) > 24 * 3600
        #endif
    }

    private func handle(_ result: VerificationResult<StoreKit.Transaction>) async {
        if case .verified(let transaction) = result {
            // Refunded or revoked: no grace.
            if transaction.productID == Self.monthlyID, transaction.revocationDate != nil {
                UserDefaults.standard.removeObject(forKey: SupporterKeys.renewsUntil)
            }
            await transaction.finish()
        }
        await refreshEntitlements()
    }

    // MARK: Product

    func fetchProduct() async {
        isLoading = true
        defer { isLoading = false }
        do {
            monthly = try await Product.products(for: [Self.monthlyID]).first
            // A Supporter doesn't need the price, so they aren't told when it can't be loaded.
            if monthly == nil, !isSupporter { notice = "The Supporter plan isn't available right now." }
        } catch {
            if !isSupporter { notice = "Couldn't reach the App Store. Check your connection and try again." }
        }
    }

    // MARK: Purchase and restore

    /// `buy` is SwiftUI's purchase action from the screen the button is on.
    func purchase(_ product: Product, with buy: PurchaseAction) async {
        guard AppStore.canMakePayments else {
            notice = "Purchases are turned off on this iPhone."
            return
        }
        isLoading = true
        defer { isLoading = false }
        notice = nil
        do {
            switch try await buy(product) {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    notice = "The purchase couldn't be verified."
                    return
                }
                await transaction.finish()
                await refreshEntitlements()
                notice = isSupporter ? "Thank you for supporting Just Tell Me! ♥" : nil
            case .pending:
                notice = "Your purchase is waiting for approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            notice = error.localizedDescription
        }
    }

    func restore() async {
        isLoading = true
        defer { isLoading = false }
        notice = nil
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            notice = error.localizedDescription
        }
        await checkLifetime(refresh: true)
        await refreshEntitlements()
        if isLifetime {
            notice = "You bought this app when it was paid, so you're a Supporter for life. Thank you! ♥"
        } else if isSupporter {
            notice = "Welcome back, Supporter! ♥"
        } else if notice == nil {
            notice = "No active Supporter plan found for this Apple ID."
        }
    }
}

// MARK: - Supporter screen

struct SupporterView: View {
    @ObservedObject private var store = SupporterStore.shared
    @Environment(\.purchase) private var purchaseAction
    @State private var managing = false

    /// The App Store price. Debug builds can show a stand-in for the App Review screenshot:
    /// launch argument -Debug.screenshotPrice '$0.99'.
    private var priceText: String? {
        if let price = store.monthly?.displayPrice { return price }
        #if DEBUG
        return UserDefaults.standard.string(forKey: "Debug.screenshotPrice")
        #else
        return nil
        #endif
    }

    private var screenshotMode: Bool {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "Debug.screenshotPrice") != nil
        #else
        return false
        #endif
    }

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.pink)
                Text(store.isSupporter ? "Thank you ♥" : "Become a Supporter")
                    .font(.title.bold())
                Text(store.isLifetime
                     ? "You bought this app when it was a paid download, so you're a Supporter for life. The Claude buttons, more voices, Loop, all themes and audio files are yours, no plan needed."
                     : store.isSupporter
                     ? "You're a Supporter. You help Just Tell Me grow, and the Claude buttons, more voices, Loop, all themes and audio files are yours."
                     : "Reading aloud, big text and Soft mode are free for everyone, always. Supporters help Just Tell Me grow and get more:")
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !store.isSupporter {
                VStack(alignment: .leading, spacing: 12) {
                    benefit("sparkles", "Ask Claude",
                            "Summary, Explain simply or Help me learn, in one tap")
                    benefit("person.2.wave.2", "Choose your voice",
                            "Male, female and more voices")
                    benefit("repeat", "Loop",
                            "Hear a text again and again, to learn it or let it sink in")
                    benefit("square.and.arrow.down", "Save as audio",
                            "Listen later on a walk or in the car, or send it to someone")
                    benefit("paintpalette", "Themes and speaker colors",
                            "Warm, Night, High Contrast and Yellow on Black, plus 24 colors for the radio")
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            }

            actions

            if let notice = store.notice, !screenshotMode {
                Text(notice)
                    .font(.callout.bold())
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 20) {
                Link("Terms of Use", destination: SupporterLinks.terms)
                Link("Privacy Policy", destination: SupporterLinks.privacy)
            }
            .font(.callout)
        }
        .padding(24)
        .frame(maxWidth: 480)
        .onAppear {
            store.start()
            Task {
                await store.refreshEntitlements()
                if store.monthly == nil { await store.fetchProduct() }
            }
        }
    }

    @ViewBuilder private var actions: some View {
        if store.isLifetime && !store.hasMonthly {
            EmptyView()
        } else if store.isSupporter {
            VStack(spacing: 6) {
                if store.isLifetime {
                    Text("You don't need the monthly plan. You can cancel it in the App Store.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                Button("Manage Subscription") { managing = true }
                    .manageSubscriptionsSheet(isPresented: $managing)
            }
        } else {
            VStack(spacing: 10) {
                if let price = priceText {
                    Button {
                        if let product = store.monthly { Task { await store.purchase(product, with: purchaseAction) } }
                    } label: {
                        Text("Support · \(price) / month")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.pink)
                    .controlSize(.large)
                    .disabled(store.isLoading)
                } else if store.isLoading {
                    ProgressView()
                } else {
                    Button("Try Again") { Task { await store.fetchProduct() } }
                }
                Text("Just Tell Me Supporter, monthly. Renews every month until you cancel. Charged to your Apple ID. Cancel anytime in the App Store under your account › Subscriptions.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Restore Purchases") { Task { await store.restore() } }
                    .disabled(store.isLoading)
            }
        }
    }

    private func benefit(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(.pink)
                .frame(width: 28, height: 28)
                .background(.pink.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
