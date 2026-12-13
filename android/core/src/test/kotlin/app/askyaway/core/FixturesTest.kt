package app.askyaway.core

import kotlin.test.Test
import kotlin.test.assertNotNull

class FixturesTest {
    @Test
    fun sharedFixturesAreOnTheTestClasspath() {
        assertNotNull(javaClass.getResource("/sky/amsterdam_overcast_day.json"))
        assertNotNull(javaClass.getResource("/city-search.json"))
        assertNotNull(javaClass.getResource("/place-files/krakow.json"))
    }
}
