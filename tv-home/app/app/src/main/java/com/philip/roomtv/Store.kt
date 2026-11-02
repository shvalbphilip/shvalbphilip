package com.philip.roomtv

import android.content.Context

/** Keeps Philip's choices across restarts. Values are typed by a one-letter prefix: b, i or s. */
class Store(ctx: Context) {
    private val prefs = ctx.getSharedPreferences("roomtv", Context.MODE_PRIVATE)

    fun str(key: String, def: String): String = prefs.getString("s.$key", def) ?: def
    fun int(key: String, def: Int): Int = prefs.getInt("i.$key", def)
    fun bool(key: String, def: Boolean): Boolean = prefs.getBoolean("b.$key", def)
    fun list(key: String, def: List<String>): List<String> =
        prefs.getString("l.$key", null)?.split(',')?.filter { it.isNotEmpty() } ?: def

    /** Reads the saved TV values over the defaults, keeping each default's type. */
    fun tv(defaults: Map<String, Any>): Map<String, Any> = defaults.mapValues { (k, d) ->
        when (d) {
            is Boolean -> prefs.getBoolean("b.tv.$k", d)
            is Int -> prefs.getInt("i.tv.$k", d)
            else -> prefs.getString("s.tv.$k", d.toString()) ?: d
        }
    }

    fun save(values: Map<String, Any>, lists: Map<String, List<String>>, tv: Map<String, Any>) {
        val e = prefs.edit()
        fun put(key: String, v: Any) = when (v) {
            is Boolean -> e.putBoolean("b.$key", v)
            is Int -> e.putInt("i.$key", v)
            else -> e.putString("s.$key", v.toString())
        }
        values.forEach { (k, v) -> put(k, v) }
        lists.forEach { (k, v) -> e.putString("l.$k", v.joinToString(",")) }
        tv.forEach { (k, v) -> put("tv.$k", v) }
        e.apply()
    }
}
