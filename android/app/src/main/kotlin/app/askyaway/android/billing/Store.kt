package app.askyaway.android.billing

import android.app.Activity
import android.content.Context
import app.askyaway.core.billing.Entitlements
import app.askyaway.core.billing.OwnedPurchase
import app.askyaway.core.billing.Products
import app.askyaway.core.billing.TrialLength
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.android.billingclient.api.acknowledgePurchase
import com.android.billingclient.api.queryProductDetails
import com.android.billingclient.api.queryPurchasesAsync
import kotlin.coroutines.resume
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine

/** One paywall option: the product, its price line inputs and the offer to buy. */
data class PayOption(
    val productId: String,
    /** Recurring (or one-time) price as Play formats it for this account. */
    val price: String,
    val details: ProductDetails,
    val offerToken: String?,
    /** Free trial days when Play offers this account the trial (yearly only); null otherwise. */
    val trialDays: Int?,
)

enum class RestoreResult { DONE, NONE, FAILED }

/**
 * Play Billing (T098, REQ-PAY-001). Purchases are checked on the device only: Play returns what this
 * account owns now. The last answer is kept so the app, the widget and background work know the tier
 * without waiting for Play (no flash of locks on start).
 */
class Store private constructor(private val app: Context) : PurchasesUpdatedListener {
    private val prefs = app.getSharedPreferences("billing", Context.MODE_PRIVATE)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val client = BillingClient.newBuilder(app)
        .setListener(this)
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .enableAutoServiceReconnection()
        .build()

    private val _premium = MutableStateFlow(prefs.getBoolean(KEY_PREMIUM, false))
    val premium: StateFlow<Boolean> = _premium

    /** The owned subscription's product id, for "Manage subscription"; null without one. */
    val subscription: String? get() = prefs.getString(KEY_SUBSCRIPTION, null)

    private suspend fun connect(): Boolean {
        if (client.isReady) return true
        return suspendCancellableCoroutine { done ->
            client.startConnection(object : BillingClientStateListener {
                override fun onBillingSetupFinished(result: BillingResult) {
                    if (done.isActive) done.resume(result.responseCode == BillingClient.BillingResponseCode.OK)
                }
                override fun onBillingServiceDisconnected() {
                    if (done.isActive) done.resume(false)
                }
            })
        }
    }

    /** The paywall options in paywall order; empty when Play has no products for this app (yet). */
    suspend fun options(): List<PayOption> {
        if (!connect()) return emptyList()
        val subs = details(BillingClient.ProductType.SUBS, Products.SUBSCRIPTIONS.toList())
        val inapp = details(BillingClient.ProductType.INAPP, listOf(Products.LIFETIME))
        val all = (subs + inapp).associateBy { it.productId }
        return Products.ALL.mapNotNull { id -> all[id]?.let(::option) }
    }

    private suspend fun details(type: String, ids: List<String>): List<ProductDetails> {
        val params = QueryProductDetailsParams.newBuilder().setProductList(
            ids.map { QueryProductDetailsParams.Product.newBuilder().setProductId(it).setProductType(type).build() },
        ).build()
        val result = client.queryProductDetails(params)
        return if (result.billingResult.responseCode == BillingClient.BillingResponseCode.OK) {
            result.productDetailsList.orEmpty()
        } else {
            emptyList()
        }
    }

    private fun option(d: ProductDetails): PayOption? {
        d.oneTimePurchaseOfferDetails?.let { return PayOption(d.productId, it.formattedPrice, d, it.offerToken, null) }
        val offers = d.subscriptionOfferDetails.orEmpty()
        // Play lists only the offers this account may get, so a free first phase means the trial is open.
        val trial = offers.firstOrNull { o -> o.pricingPhases.pricingPhaseList.firstOrNull()?.priceAmountMicros == 0L }
            .takeIf { d.productId == Products.YEARLY }
        val offer = trial ?: offers.firstOrNull { it.offerId == null } ?: offers.firstOrNull() ?: return null
        val phases = offer.pricingPhases.pricingPhaseList
        val recurring = phases.lastOrNull() ?: return null
        val trialDays = trial?.let { phases.first().let { f -> TrialLength.days(f.billingPeriod, f.billingCycleCount) } }
        return PayOption(d.productId, recurring.formattedPrice, d, offer.offerToken, trialDays)
    }

    /** Opens Play's purchase sheet; the result arrives in [onPurchasesUpdated]. */
    fun buy(activity: Activity, option: PayOption) {
        val product = BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(option.details)
        option.offerToken?.let { product.setOfferToken(it) }
        client.launchBillingFlow(activity, BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(product.build())).build())
    }

    override fun onPurchasesUpdated(result: BillingResult, purchases: MutableList<Purchase>?) {
        if (result.responseCode == BillingClient.BillingResponseCode.OK) scope.launch { refresh() }
    }

    /** Asks Play what this account owns, acknowledges new purchases and stores the tier. */
    suspend fun refresh(): RestoreResult {
        if (!connect()) return RestoreResult.FAILED
        val owned = mutableListOf<Purchase>()
        for (type in listOf(BillingClient.ProductType.SUBS, BillingClient.ProductType.INAPP)) {
            val result = client.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(type).build())
            if (result.billingResult.responseCode != BillingClient.BillingResponseCode.OK) return RestoreResult.FAILED
            owned += result.purchasesList
        }
        // Play refunds purchases that are not acknowledged within three days.
        owned.filter { it.purchaseState == Purchase.PurchaseState.PURCHASED && !it.isAcknowledged }.forEach {
            client.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(it.purchaseToken).build())
        }
        // A suspended subscription (payment problem) is owned but grants nothing until it is fixed.
        val mine = owned.map { p ->
            OwnedPurchase(
                products = p.productsList.map { it.productId },
                purchased = p.purchaseState == Purchase.PurchaseState.PURCHASED && !p.isSuspended,
                autoRenewing = p.productsList.any { it.isAutoRenewing == true },
            )
        }
        val premium = Entitlements.grantsPremium(mine)
        val subscription = mine.firstOrNull { it.purchased && it.products.any { id -> id in Products.SUBSCRIPTIONS } }
            ?.products?.firstOrNull { it in Products.SUBSCRIPTIONS }
        prefs.edit().putBoolean(KEY_PREMIUM, premium).putString(KEY_SUBSCRIPTION, subscription).apply()
        _premium.value = premium
        return if (premium) RestoreResult.DONE else RestoreResult.NONE
    }

    /** Play's own page for this subscription (cancel, change plan, payment method). */
    fun manageUrl(): String =
        "https://play.google.com/store/account/subscriptions?package=${app.packageName}" +
            (subscription?.let { "&sku=$it" } ?: "")

    companion object {
        private const val KEY_PREMIUM = "premium"
        private const val KEY_SUBSCRIPTION = "subscription"
        @Volatile private var instance: Store? = null

        fun get(context: Context): Store =
            instance ?: synchronized(this) { instance ?: Store(context.applicationContext).also { instance = it } }

        /** The last known tier, without connecting to Play (background work, the widget). */
        fun premium(context: Context): Boolean =
            context.getSharedPreferences("billing", Context.MODE_PRIVATE).getBoolean(KEY_PREMIUM, false)
    }
}
