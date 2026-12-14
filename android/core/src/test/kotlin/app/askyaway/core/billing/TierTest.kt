package app.askyaway.core.billing

import app.askyaway.core.places.Place
import app.askyaway.core.places.PlaceCity
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** REQ-PLC-003 and REQ-PAY-001 tier rules (port of the Swift tier and Entitlement tests). */
class TierTest {
    private val city = PlaceCity("1", "X", null, "NL", 0.0, 0.0, "Europe/Amsterdam")
    private fun place(id: String, created: String, order: Int) = Place(id, id, city, order = order, createdAt = created)

    // Listed by order; created in a different order.
    private val places = listOf(
        place("c", "2026-12-03T00:00:00Z", 0),
        place("a", "2026-12-01T00:00:00Z", 1),
        place("b", "2026-12-02T00:00:00Z", 2),
    )

    @Test
    fun theFirstTwoCreatedStayLiveOnFree() {
        assertEquals(setOf("a", "b"), PlaceLimit.liveOnFree(places))
        assertTrue(PlaceLimit.isLocked(places[0], places, premium = false))
        assertFalse(PlaceLimit.isLocked(places[1], places, premium = false))
        assertFalse(PlaceLimit.isLocked(places[0], places, premium = true))
    }

    @Test
    fun aThirdPlaceNeedsPremium() {
        assertTrue(PlaceLimit.canAdd(places.take(1), premium = false))
        assertFalse(PlaceLimit.canAdd(places.take(2), premium = false))
        assertTrue(PlaceLimit.canAdd(places, premium = true))
    }

    @Test
    fun deletingTheLivePlaceMakesTheOldestRemainingLive() {
        val left = places.filter { it.id != "a" }
        assertEquals(setOf("b", "c"), PlaceLimit.liveOnFree(left))
    }

    @Test
    fun onlyCompletedPurchasesOfOurProductsGrantPremium() {
        assertFalse(Entitlements.grantsPremium(emptyList()))
        assertFalse(Entitlements.grantsPremium(listOf(OwnedPurchase(listOf(Products.YEARLY), purchased = false))), "pending")
        assertFalse(Entitlements.grantsPremium(listOf(OwnedPurchase(listOf("other.app.product"), purchased = true))))
        assertTrue(Entitlements.grantsPremium(listOf(OwnedPurchase(listOf(Products.LIFETIME), purchased = true))))
        assertFalse(Entitlements.activeSubscription(listOf(OwnedPurchase(listOf(Products.LIFETIME), purchased = true))))
        assertTrue(Entitlements.activeSubscription(listOf(OwnedPurchase(listOf(Products.MONTHLY), purchased = true))))
    }

    @Test
    fun trialDaysFromTheBillingPeriod() {
        assertEquals(14, TrialLength.days("P14D"))
        assertEquals(14, TrialLength.days("P2W"))
        assertEquals(14, TrialLength.days("P1W", cycles = 2))
        assertNull(TrialLength.days("P1M"))
        assertNull(TrialLength.days("P1Y"))
    }
}
