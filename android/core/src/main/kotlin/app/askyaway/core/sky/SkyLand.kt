package app.askyaway.core.sky

/** Landscapes drawn under the sky (sky art v3), by the land code in column 9 of the city index. */
enum class SkyLand {
    // Declaration order is the land code of city-index.v1.
    HILLS, MOUNTAINS, COAST, DUNES, CITY;

    companion object {
        /** Land code to landscape; unknown or missing codes are hills. */
        fun fromCode(code: Int?): SkyLand = code?.let { entries.getOrNull(it) } ?: HILLS
    }
}
