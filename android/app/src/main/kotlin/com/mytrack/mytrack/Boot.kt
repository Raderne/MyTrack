package com.mytrack.mytrack

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDateTime
import java.time.ZoneId

/**
 * Stands in front of the notification plugin's boot receiver. A powered-off phone misses its alarms, and on boot the
 * plugin re-arms every saved reminder, so all the overdue ones fire at once. This first drops the overdue ones except
 * the latest of each kind ([kindOf]), and drops overdue breaks past 30 min (the app counts those as missed).
 */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        runCatching { prune(context, System.currentTimeMillis()) }
        ScheduledNotificationBootReceiver().onReceive(context, intent)
    }

    private fun prune(context: Context, now: Long) {
        val prefs = context.getSharedPreferences(KEY, Context.MODE_PRIVATE)
        val saved = JSONArray(prefs.getString(KEY, null) ?: return)
        val list = (0 until saved.length()).map { saved.getJSONObject(it) }
        val keep = keepOnBoot(list.map { Triple(it.optString("payload").ifEmpty { null }, whenOf(it), it) }, now)
        if (keep.size < list.size) prefs.edit().putString(KEY, JSONArray(keep).toString()).commit()
    }

    companion object {
        // The plugin's SharedPreferences file and key for its saved reminders (flutter_local_notifications 22).
        private const val KEY = "scheduled_notifications"
        private const val MISSED = 30 * 60_000L

        private fun whenOf(o: JSONObject): Long = runCatching {
            LocalDateTime.parse(o.getString("scheduledDateTime")).atZone(ZoneId.of(o.getString("timeZoneName")))
                .toInstant().toEpochMilli()
        }.getOrDefault(Long.MAX_VALUE) // not a one-off reminder: leave it to the plugin

        /** A break's reminders are one kind; anything else is its link without the time (one per habit). */
        fun kindOf(payload: String?): String = payload.orEmpty().substringBefore('#').replace(Regex("[?&]at=\\d+"), "")

        /** Pure, for tests: the future reminders, plus the latest overdue one of each kind (not a break past 30 min). */
        fun <T> keepOnBoot(saved: List<Triple<String?, Long, T>>, now: Long): List<T> {
            val latest = saved.filter { it.second <= now }.groupBy { kindOf(it.first) }.values.map { g -> g.maxBy { it.second } }
                .filter { !it.first.orEmpty().startsWith("mytrack://break") || now - it.second <= MISSED }.toSet()
            return saved.filter { it.second > now || it in latest }.map { it.third }
        }
    }
}
