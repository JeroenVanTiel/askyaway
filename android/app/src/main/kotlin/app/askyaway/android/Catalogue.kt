package app.askyaway.android

import android.content.Context

/**
 * Copy from docs/strings by catalogue key, with {name} placeholders filled by name, like iOS and web.
 * An unknown key returns the key itself, so a missing string shows up in review instead of crashing.
 */
fun Context.catalogue(key: String, vararg args: Pair<String, String>): String =
    catalogueOrNull(key, args.toMap()) ?: key

/** The text for a key, or null when the catalogue lacks it, so a screen never shows a raw key. */
fun Context.catalogueOrNull(key: String, args: Map<String, String> = emptyMap()): String? {
    val id = catalogueIds[key] ?: return null
    // {app} is the brand everywhere unless a caller passes its own.
    val all = if ("app" in args) args else args + ("app" to getString(R.string.web__brand))
    return all.entries.fold(getString(id)) { text, (name, value) -> text.replace("{$name}", value) }
}
