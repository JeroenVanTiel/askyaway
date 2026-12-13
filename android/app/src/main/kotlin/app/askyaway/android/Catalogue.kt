package app.askyaway.android

import android.content.Context

/**
 * Copy from docs/strings by catalogue key, with {name} placeholders filled by name, like iOS and web.
 * An unknown key returns the key itself, so a missing string shows up in review instead of crashing.
 */
fun Context.catalogue(key: String, vararg args: Pair<String, String>): String {
    val id = catalogueIds[key] ?: return key
    return args.fold(getString(id)) { text, (name, value) -> text.replace("{$name}", value) }
}
