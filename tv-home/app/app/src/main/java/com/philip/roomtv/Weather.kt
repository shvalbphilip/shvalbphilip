package com.philip.roomtv

import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/** Where each city is, for Open-Meteo. Same order as [CITIES]. */
val CITY_COORDS = listOf(32.0853 to 34.7818, 32.3215 to 34.8532, 31.7683 to 35.2137, 32.7940 to 34.9896)

/** One Open-Meteo reading. Times are the city's local "yyyy-MM-ddTHH:mm" strings, as Open-Meteo sends them. */
data class LiveWx(
    val city: Int, val at: Long,
    val temp: Double, val feels: Double, val code: Int, val day: Boolean, val hum: Int, val wind: Double,
    val hourTimes: List<String>, val hourTemps: List<Double>, val hourCodes: List<Int>, val hourDay: List<Boolean>,
    val dayDates: List<String>, val dayHi: List<Double>, val dayLo: List<Double>
)

/**
 * Open-Meteo: free, no account and no key. The only thing Room TV ever asks the internet for.
 * Runs on a background thread; returns null on any failure so the screens keep the last reading.
 */
fun fetchWeather(city: Int): LiveWx? = runCatching {
    val (lat, lon) = CITY_COORDS[city]
    val url = URL(
        "https://api.open-meteo.com/v1/forecast?latitude=$lat&longitude=$lon" +
            "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day" +
            "&hourly=temperature_2m,weather_code,is_day&daily=temperature_2m_max,temperature_2m_min" +
            "&timezone=auto&forecast_days=7"
    )
    val conn = (url.openConnection() as HttpURLConnection).apply { connectTimeout = 8000; readTimeout = 8000 }
    val body = try { conn.inputStream.bufferedReader().use { it.readText() } } finally { conn.disconnect() }
    val j = JSONObject(body)
    val cur = j.getJSONObject("current")
    val h = j.getJSONObject("hourly")
    val d = j.getJSONObject("daily")
    fun strs(o: JSONObject, k: String) = o.getJSONArray(k).let { a -> List(a.length()) { a.getString(it) } }
    fun nums(o: JSONObject, k: String) = o.getJSONArray(k).let { a -> List(a.length()) { a.optDouble(it, 0.0) } }
    fun ints(o: JSONObject, k: String) = o.getJSONArray(k).let { a -> List(a.length()) { a.optInt(it, 0) } }
    LiveWx(
        city, System.currentTimeMillis(),
        cur.getDouble("temperature_2m"), cur.getDouble("apparent_temperature"), cur.getInt("weather_code"),
        cur.getInt("is_day") == 1, cur.getInt("relative_humidity_2m"), cur.getDouble("wind_speed_10m"),
        strs(h, "time"), nums(h, "temperature_2m"), ints(h, "weather_code"), ints(h, "is_day").map { it == 1 },
        strs(d, "time"), nums(d, "temperature_2m_max"), nums(d, "temperature_2m_min")
    )
}.getOrNull()

/** WMO weather codes in plain words. */
fun condition(code: Int, day: Boolean): String = when (code) {
    0 -> if (day) "Sunny" else "Clear night"
    1 -> if (day) "Mostly sunny" else "Mostly clear"
    2 -> "Partly cloudy"
    3 -> "Cloudy"
    45, 48 -> "Fog"
    51, 53, 55, 56, 57 -> "Drizzle"
    61, 63, 65, 66, 67 -> "Rain"
    71, 73, 75, 77, 85, 86 -> "Snow"
    80, 81, 82 -> "Showers"
    95, 96, 99 -> "Thunderstorms"
    else -> "Cloudy"
}

/** Codes 2 and up get the cloud icon; clear skies get the sun or the moon. */
fun cloudy(code: Int) = code >= 2
