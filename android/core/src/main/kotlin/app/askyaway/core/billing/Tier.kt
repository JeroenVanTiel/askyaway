// Tiers (spec 6.5, REQ-PLC-003, REQ-PAY-001). Port of the Swift AppModel tier rules and Entitlement.
// Purchases are checked on the device only: Play Billing returns the purchases this account owns now
// (active subscriptions and the lifetime purchase); refunded and expired ones are not returned.
package app.askyaway.core.billing

import app.askyaway.core.places.Place

object Products {
    const val YEARLY = "askyaway.premium.yearly"
    const val MONTHLY = "askyaway.premium.monthly"
    const val LIFETIME = "askyaway.premium.lifetime"

    /** Paywall order: yearly first (the default), then monthly and lifetime. */
    val ALL = listOf(YEARLY, MONTHLY, LIFETIME)
    val SUBSCRIPTIONS = setOf(YEARLY, MONTHLY)
}

/** One purchase as Play Billing reports it. */
data class OwnedPurchase(val products: List<String>, val purchased: Boolean, val autoRenewing: Boolean = false)

object Entitlements {
    /** Premium while any completed (not pending) purchase of one of our products is owned. */
    fun grantsPremium(purchases: List<OwnedPurchase>): Boolean =
        purchases.any { p -> p.purchased && p.products.any { it in Products.ALL } }

    /** A monthly or yearly subscription is owned: Settings offers "Manage subscription". */
    fun activeSubscription(purchases: List<OwnedPurchase>): Boolean =
        purchases.any { p -> p.purchased && p.products.any { it in Products.SUBSCRIPTIONS } }
}

object PlaceLimit {
    /** Free allows two places; premium is unlimited. */
    const val FREE = 2

    fun canAdd(places: List<Place>, premium: Boolean) = premium || places.size < FREE

    /** The places that stay live on free: the first ones created (not the first in the list). */
    fun liveOnFree(places: List<Place>): Set<String> =
        places.sortedWith(compareBy({ it.createdAt }, { it.order })).take(FREE).map { it.id }.toSet()

    /** On free, every place after the first two created shows a lock state; nothing is deleted. */
    fun isLocked(place: Place, places: List<Place>, premium: Boolean) = !premium && place.id !in liveOnFree(places)
}

object TrialLength {
    /**
     * Days in an ISO 8601 billing period of days or weeks ("P14D", "P2W"); null for months and years,
     * which vary in days (the copy says days).
     */
    fun days(period: String, cycles: Int = 1): Int? {
        val m = Regex("^P(\\d+)([DW])$").find(period) ?: return null
        val n = m.groupValues[1].toInt()
        return (if (m.groupValues[2] == "W") n * 7 else n) * cycles.coerceAtLeast(1)
    }
}
