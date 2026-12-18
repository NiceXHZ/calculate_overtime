package com.liu.overtime.data

import android.content.Context
import android.util.AtomicFile
import com.liu.overtime.domain.*
import kotlinx.serialization.json.*
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.time.LocalDate

private const val LIMIT = 262_144
private const val WEEK = 7 * 86_400_000L
private const val HOUR = 3_600_000L
private const val FILE_NAME = "chinese-days.json"

data class HolidayCalendar(
    val days: Map<LocalDate, Holiday>,
    val updated: Long = 0,
    val refreshFailed: Boolean = false,
) {
    val years: Set<Int> = days.keys.mapTo(mutableSetOf()) { it.year }

    fun message(year: Int): String = when {
        year !in years -> "$year 年节假日未就绪，暂按周一至周五计算，请联网更新"
        refreshFailed -> "更新失败，继续使用本地节假日安排"
        updated == 0L -> "已应用内置 $year 年节假日；可联网更新"
        else -> "已应用中国法定节假日与调休"
    }
}

class HolidayStore(
    private val context: Context,
    private val now: () -> Long = System::currentTimeMillis,
    private val fetch: (String) -> ByteArray = ::download,
) {
    companion object {
        private val cacheLock = Any()
        private val refreshLock = Any()
        private val sources = listOf(
            "https://registry.npmmirror.com/chinese-days/latest/files/dist/chinese-days.json",
            "https://cdn.jsdelivr.net/npm/chinese-days/dist/chinese-days.json",
        )
    }

    private val cache = AtomicFile(File(context.cacheDir, FILE_NAME))
    private val preferences = context.getSharedPreferences("holidays", Context.MODE_PRIVATE)

    internal fun parseSnapshot(bytes: ByteArray): HolidayCalendar {
        require(bytes.size <= LIMIT)
        val root = Json.parseToJsonElement(bytes.decodeToString(throwOnInvalidSequence = true)).jsonObject
        val days = mutableMapOf<LocalDate, Holiday>()
        val counts = mutableMapOf<Int, Int>()
        val workYears = mutableSetOf<Int>()
        for (key in listOf("holidays", "workdays")) {
            val off = key == "holidays"
            for ((raw, label) in root.getValue(key).jsonObject) {
                require(raw.length == 10 && label.jsonPrimitive.isString)
                val date = LocalDate.parse(raw)
                require(date.year >= 2004 && date !in days)
                val name = label.jsonPrimitive.content.split(',').getOrNull(1).orEmpty()
                days[date] = Holiday(off, if (off) name.ifBlank { "节假日" }
                    else if (name.isBlank()) "调休上班" else "$name · 调休上班")
                if (off) counts[date.year] = counts.getOrDefault(date.year, 0) + 1
                else workYears.add(date.year)
            }
        }
        val last = counts.keys.max()
        require(last >= 2027 && workYears.all { it <= last })
        for (year in 2004..last) {
            require(counts.getOrDefault(year, 0) >= 20 && year in workYears)
            require(days[LocalDate.of(year, 1, 1)]?.off == true && days[LocalDate.of(year, 10, 1)]?.off == true)
        }
        return HolidayCalendar(days)
    }

    internal fun parse(text: String, year: Int): Map<LocalDate, Holiday> {
        val root = BackupJson.parseToJsonElement(text).jsonObject
        require(root["year"]?.jsonPrimitive?.intOrNull == year) { "节假日年份不匹配" }
        val days = root["days"]?.jsonArray ?: error("节假日数据无效")
        require(days.isNotEmpty()) { "节假日数据为空" }
        val result = days.associate { item ->
            val obj = item.jsonObject
            require(!obj.getValue("isOffDay").jsonPrimitive.isString) { "节假日类型无效" }
            LocalDate.parse(obj.getValue("date").jsonPrimitive.content) to Holiday(
                obj.getValue("isOffDay").jsonPrimitive.boolean,
                obj.getValue("name").jsonPrimitive.content + if (obj.getValue("isOffDay").jsonPrimitive.boolean) "" else " · 调休上班"
            )
        }
        require(result.keys.any { it.year == year }) { "缺少对应年份的节假日" }
        return result
    }

    fun read(): HolidayCalendar {
        val saved = synchronized(cacheLock) {
            runCatching {
                val bytes = cache.openRead().use { it.readLimited(LIMIT) }
                parseSnapshot(bytes).copy(updated = cache.baseFile.lastModified())
            }.getOrNull()
        }
        return saved ?: runCatching {
            parseSnapshot(context.assets.open(FILE_NAME).use { it.readLimited(LIMIT) })
        }.getOrElse { fallback() }
    }

    // Only packaged notices are trusted here. Old yearly cache files are obsolete.
    internal fun fallback() = HolidayCalendar(buildMap {
        for (year in 2025..2026) {
            runCatching {
                val bytes = context.assets.open("holidays-$year.json").use { it.readLimited(LIMIT) }
                putAll(parse(bytes.decodeToString(), year))
            }
        }
    })

    private fun save(bytes: ByteArray) = synchronized(cacheLock) {
        val output = cache.startWrite()
        try {
            output.write(bytes)
            cache.finishWrite(output)
        } catch (e: Exception) {
            cache.failWrite(output)
            throw e
        }
        cache.baseFile.lastModified()
    }

    fun refresh(active: HolidayCalendar, manual: Boolean): HolidayCalendar = synchronized(refreshLock) {
        // Another activity may have completed a refresh while this one waited.
        val current = if (cache.baseFile.lastModified() > active.updated) {
            read().takeIf { it.updated > active.updated && it.years.containsAll(active.years) } ?: active
        } else active
        val timestamp = now()
        val attempted = preferences.getLong("lastAttempt", 0)
        fun recent(time: Long, interval: Long) = time != 0L && timestamp - time in 0 until interval
        if (!manual && (recent(current.updated, WEEK) || recent(attempted, HOUR))) return current
        preferences.edit().putLong("lastAttempt", timestamp).commit()
        val minimumYear = current.years.maxOrNull() ?: 2027
        for (source in sources) {
            try {
                val bytes = fetch(source)
                val calendar = parseSnapshot(bytes)
                if (calendar.years.max() < minimumYear) continue
                return calendar.copy(updated = save(bytes))
            } catch (_: Exception) {
                // Try the other mirror without changing the active calendar.
            }
        }
        current.copy(refreshFailed = true)
    }
}

private fun download(url: String): ByteArray {
    val connection = URL(url).openConnection() as HttpURLConnection
    return try {
        connection.useCaches = false
        connection.connectTimeout = 8000
        connection.readTimeout = 8000
        require(connection.responseCode == 200)
        connection.inputStream.use { it.readLimited(LIMIT) }
    } finally {
        connection.disconnect()
    }
}
