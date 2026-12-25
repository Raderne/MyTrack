package com.mytrack.mytrack

import android.app.Activity
import android.app.AlarmManager
import android.app.AlertDialog
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import org.json.JSONObject
import kotlin.math.max
import kotlin.math.min

// Home-screen widgets in the Blocks look (claude.ai artifact NyNEKmHuZPtEBqYnuDHtLs, bottom row). The app writes a JSON snapshot via home_widget (lib/habits/system.dart);
// these providers render it and refresh themselves once a minute while any widget exists.
// The interval rule and formatting mirror lib/habits/logic.dart.

private const val HOUR = 3_600_000L
private const val MINUTE = 60_000L
private const val TEXT = 0xFFF6F0FF.toInt()
private const val INK = 0xFF1D1030.toInt() // on bright lilac
private const val BRIGHT = 0xFFCBBCFF.toInt()
private const val BIG = 0xFFD9CEFF.toInt()
private const val ROSE = 0xFFFF9C9F.toInt()
private const val HAND_PALM = 0xe57e
private const val PLUS = 0xe3d4
private const val SHORT = 130 // dp; a widget this low drops its second line of extras

/** What a habit looks like: no bar yet, the first hour after a slip, filling up toward the bar, or past it. */
enum class Look { FIRST, SLIPPED, ON_THE_WAY, PAST }

class Habit(val id: Int, val name: String, val icon: Int, val last: Long, val target: Long?, val base: Int, val label: String) {
    fun el(now: Long) = now - last
    fun beat(now: Long) = target != null && el(now) > target
    fun streak(now: Long) = base + if (beat(now)) 1 else 0
    fun look(now: Long) = when {
        target == null -> Look.FIRST
        beat(now) -> Look.PAST
        el(now) < HOUR -> Look.SLIPPED
        else -> Look.ON_THE_WAY
    }
    /** How far the fill reaches, of 1000. None on a first gap (no bar) or past the bar (all bright). */
    fun progress(now: Long) = if (target == null || beat(now)) 0 else (el(now) * 1000 / max(1, target)).toInt()
    fun shortStatus(now: Long) = when (look(now)) {
        Look.FIRST -> "This sets the bar"
        Look.PAST -> "${fmt(el(now) - target!!)} past ${label.lowercase()}"
        Look.SLIPPED -> "Slipped ${clock(last)}"
        Look.ON_THE_WAY -> "${fmt(target!! - el(now))} to go"
    }
    // The app's words (HabitView.statusText), but for the first hour after a slip.
    fun statusText(now: Long) = when (look(now)) {
        Look.FIRST -> "First gap, this sets the bar"
        Look.PAST -> "${fmt(el(now) - target!!)} past your ${if (label == "Best") "best" else "last gap"}"
        Look.SLIPPED -> "Slipped at ${clock(last)}"
        Look.ON_THE_WAY -> "${fmt(target!! - el(now))} to ${if (label == "Best") "a new best" else "beat your last"}"
    }
    fun targetText() = if (target == null) "" else "$label ${fmt(target)}"
}

private fun clock(at: Long) = SimpleDateFormat("h:mm a", Locale.ENGLISH).format(Date(at))

fun fmt(ms0: Long): String {
    val ms = max(0L, ms0)
    val m = ms / MINUTE; val h = m / 60; val d = h / 24
    return when {
        d > 0 -> "${d}d ${h % 24}h"
        h > 0 -> "${h}h ${"%02d".format(m % 60)}m"
        else -> "${m}m ${"%02d".format(ms / 1000 % 60)}s"
    }
}

class WidgetState(val seconds: Boolean, val habits: List<Habit>)

private fun state(data: SharedPreferences) = parseState(data.getString("state", null))

fun parseState(json: String?): WidgetState {
    val o = JSONObject(json ?: "{}")
    val a = o.optJSONArray("habits")
    val habits = (0 until (a?.length() ?: 0)).map {
        val h = a!!.getJSONObject(it)
        Habit(h.getInt("id"), h.getString("name"), h.getInt("icon"), h.getLong("last"),
            if (h.isNull("target")) null else h.getLong("target"), h.getInt("base"), h.optString("label", "Best"))
    }
    return WidgetState(o.optBoolean("seconds", true), habits)
}

private fun choices(ctx: Context) = ctx.getSharedPreferences("mytrack_widgets", Context.MODE_PRIVATE)

private fun dp(ctx: Context, v: Float) = (v * ctx.resources.displayMetrics.density).toInt()

private var phosphor: Typeface? = null

/** Draws a Phosphor glyph (the app's bundled icon font) to a bitmap; RemoteViews can't use custom fonts. */
private fun glyph(ctx: Context, code: Int, sizeDp: Float, color: Int): Bitmap {
    val tf = phosphor ?: Typeface.createFromAsset(ctx.assets, "flutter_assets/assets/fonts/Phosphor.ttf").also { phosphor = it }
    val px = dp(ctx, sizeDp)
    val b = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
    val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = tf; textSize = px.toFloat(); this.color = color; textAlign = Paint.Align.CENTER }
    Canvas(b).drawText(String(Character.toChars(code)), px / 2f, px / 2f - (p.descent() + p.ascent()) / 2, p)
    return b
}

private fun link(ctx: Context, action: String, id: Int): PendingIntent =
    HomeWidgetLaunchIntent.getActivity(ctx, MainActivity::class.java, Uri.parse("mytrack://$action?id=$id"))

/** Elapsed time: live seconds (Chronometer) under an hour when enabled, minute-refreshed text otherwise. */
private fun elapsed(v: RemoteViews, h: Habit, now: Long, seconds: Boolean) {
    val el = h.el(now)
    val live = seconds && el < HOUR
    v.setViewVisibility(R.id.time, if (live) View.GONE else View.VISIBLE)
    v.setViewVisibility(R.id.chrono, if (live) View.VISIBLE else View.GONE)
    if (live) v.setChronometer(R.id.chrono, SystemClock.elapsedRealtime() - el, null, true)
    else v.setTextViewText(R.id.time, if (el < HOUR) "${el / MINUTE}m" else fmt(el))
}

/** What every habit tile shares: its ground and fill, icon and name, status, and a tap that opens the habit.
 *  Returns the colours for the big number and for everything else. */
private fun tile(ctx: Context, v: RemoteViews, h: Habit, now: Long, ground: Int, bright: Int, iconDp: Float): Pair<Int, Int> {
    val look = h.look(now)
    val text = if (look == Look.PAST) INK else TEXT
    v.setInt(R.id.root, "setBackgroundResource", if (look == Look.PAST) bright else ground)
    v.setProgressBar(R.id.bar, 1000, h.progress(now), false)
    v.setImageViewBitmap(R.id.icon, glyph(ctx, h.icon, iconDp, text))
    v.setTextViewText(R.id.name, h.name)
    v.setTextColor(R.id.name, text)
    v.setTextViewText(R.id.status, h.shortStatus(now))
    v.setTextColor(R.id.status, text)
    v.setOnClickPendingIntent(R.id.root, link(ctx, "open", h.id))
    return when (look) { Look.PAST -> INK; Look.SLIPPED -> ROSE; else -> BIG } to text
}

private fun clockTile(ctx: Context, v: RemoteViews, h: Habit, now: Long, seconds: Boolean, ground: Int, bright: Int, iconDp: Float) {
    val (big, _) = tile(ctx, v, h, now, ground, bright, iconDp)
    v.setTextColor(R.id.time, big)
    v.setTextColor(R.id.chrono, big)
    elapsed(v, h, now, seconds)
}

private fun hand(ctx: Context, v: RemoteViews, h: Habit, now: Long) {
    val past = h.look(now) == Look.PAST
    v.setInt(R.id.log, "setBackgroundResource", if (past) R.drawable.w_hand_ink else R.drawable.w_hand)
    v.setImageViewBitmap(R.id.log, glyph(ctx, HAND_PALM, 24f, if (past) BRIGHT else INK))
    v.setOnClickPendingIntent(R.id.log, link(ctx, "log", h.id))
}

/** The full sentence and the bar, where there's room for them (widget_big). */
private fun wide(v: RemoteViews, h: Habit, now: Long) {
    v.setTextViewText(R.id.status, h.statusText(now))
    v.setTextViewText(R.id.target, h.targetText())
    v.setTextColor(R.id.target, if (h.look(now) == Look.PAST) INK else TEXT)
}

/** When widgets next need redrawing: the next minute, or sooner when a habit beats its bar or ends its first hour. */
fun nextTick(habits: List<Habit>, now: Long): Long {
    val minute = (now / MINUTE + 1) * MINUTE
    return habits.flatMap { h -> listOfNotNull(h.last + HOUR, h.target?.let { h.last + it + 1 }) }
        .filter { it > now }.minOrNull()?.let { min(minute, it) } ?: minute
}

/** The habit a single-habit widget shows: the one picked for it, or the first habit if it was never
 *  picked or has been deleted. Null (the "no habits yet" state) when there are no habits. */
fun pick(habits: List<Habit>, chosen: Int): Habit? = habits.firstOrNull { it.id == chosen } ?: habits.firstOrNull()

abstract class MyTrackWidget : HomeWidgetProvider() {
    abstract val layout: Int
    /** [height] in dp, 0 if the launcher doesn't say. */
    abstract fun fill(ctx: Context, v: RemoteViews, s: WidgetState, h: Habit, now: Long, height: Int)

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray, data: SharedPreferences) {
        val s = state(data); val now = System.currentTimeMillis()
        for (id in ids) {
            val h = pick(s.habits, choices(ctx).getInt("w$id", -1))
            val v = RemoteViews(ctx.packageName, layout)
            dress(ctx, v, s, h, now, height(ctx, mgr, id))
            mgr.updateAppWidget(id, v)
        }
        // All of them, not just [ids]: there's one alarm per class, so adding or resizing one would stop the others.
        val all = mgr.getAppWidgetIds(ComponentName(ctx, javaClass))
        if (all.isNotEmpty()) tick(ctx, all, nextTick(s.habits, now))
    }

    fun dress(ctx: Context, v: RemoteViews, s: WidgetState, h: Habit?, now: Long, height: Int) {
        val empty = h == null
        v.setViewVisibility(R.id.empty, if (empty) View.VISIBLE else View.GONE)
        v.setViewVisibility(R.id.body, if (empty) View.GONE else View.VISIBLE)
        v.setViewVisibility(R.id.plus, if (height in 1 until SHORT) View.GONE else View.VISIBLE)
        v.setImageViewBitmap(R.id.plus, glyph(ctx, PLUS, 24f, INK))
        v.setOnClickPendingIntent(R.id.empty, HomeWidgetLaunchIntent.getActivity(ctx, MainActivity::class.java))
        if (h != null) fill(ctx, v, s, h, now, height)
    }

    /** Resized: the streak's size and the list's rows depend on the height. */
    override fun onAppWidgetOptionsChanged(ctx: Context, mgr: AppWidgetManager, id: Int, options: Bundle) =
        onUpdate(ctx, mgr, intArrayOf(id), es.antonborri.home_widget.HomeWidgetPlugin.getData(ctx))

    private fun height(ctx: Context, mgr: AppWidgetManager, id: Int) = mgr.getAppWidgetOptions(id).getInt(
        if (ctx.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE) AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT
        else AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)

    /** Re-run onUpdate at [at]. Exact, or a bar beaten mid-minute shows up to ~1.5 min late (inexact alarms get a
     *  window); RTC (not _WAKEUP): a sleeping phone isn't woken just for this. */
    private fun tick(ctx: Context, ids: IntArray, at: Long) {
        val i = Intent(ctx, javaClass).setAction(AppWidgetManager.ACTION_APPWIDGET_UPDATE)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
        val pi = PendingIntent.getBroadcast(ctx, 0, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val am = ctx.getSystemService(AlarmManager::class.java)
        if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) am.setExact(AlarmManager.RTC, at, pi)
        else am.set(AlarmManager.RTC, at, pi)
    }
}

/** 2×2: how long since the last slip. Named for the ring it once drew; placed widgets are tied to the class name. */
class RingWidget : MyTrackWidget() {
    override val layout = R.layout.widget_ring
    override fun fill(ctx: Context, v: RemoteViews, s: WidgetState, h: Habit, now: Long, height: Int) =
        clockTile(ctx, v, h, now, s.seconds, R.drawable.w_field, R.drawable.w_bright, 20f)
}

/** 2×2: gaps in a row that beat the bar. */
class StreakWidget : MyTrackWidget() {
    override val layout = R.layout.widget_streak
    override fun fill(ctx: Context, v: RemoteViews, s: WidgetState, h: Habit, now: Long, height: Int) {
        val (big, text) = tile(ctx, v, h, now, R.drawable.w_field, R.drawable.w_bright, 20f)
        val n = "${h.streak(now)}"
        v.setTextViewText(R.id.streak, n)
        v.setTextColor(R.id.streak, big)
        v.setTextColor(R.id.unit, text)
        val most = if (n.length < 3) 68 else 52
        val size = if (height == 0) most else (height - 84).coerceIn(24, most)
        v.setTextViewTextSize(R.id.streak, TypedValue.COMPLEX_UNIT_DIP, size.toFloat())
        v.setTextViewText(R.id.unit, if (height in 1 until SHORT) "in a row" else "in a\nrow")
        v.setViewPadding(R.id.unit, 0, 0, 0, dp(ctx, size * 0.19f)) // down to the number's own baseline
    }
}

/** 4×2: one habit with a quick-log button. */
class QuickWidget : MyTrackWidget() {
    override val layout = R.layout.widget_quick
    override fun fill(ctx: Context, v: RemoteViews, s: WidgetState, h: Habit, now: Long, height: Int) {
        clockTile(ctx, v, h, now, s.seconds, R.drawable.w_field, R.drawable.w_bright, 22f)
        wide(v, h, now)
        hand(ctx, v, h, now)
        v.setViewVisibility(R.id.foot, if (height in 1 until SHORT) View.GONE else View.VISIBLE)
    }
}

/** How many habits the list shows and how tall each row is, in dp, in a widget [height] dp tall. */
fun rows(habits: Int, height: Int): Pair<Int, Int> {
    val room = (if (height == 0) 372 else height) - 44 // padding and the header
    val n = min(habits, (room / 52).coerceIn(1, 5)) // ponytail: 5 rows fill a 4×4; a scrolling list needs a RemoteViewsService
    return n to room / n - 4
}

/** 4×4: every habit as a block, tap ✋ to log. */
class ListWidget : MyTrackWidget() {
    override val layout = R.layout.widget_list
    override fun fill(ctx: Context, v: RemoteViews, s: WidgetState, h: Habit, now: Long, height: Int) {
        v.setTextViewText(R.id.beaten, "${s.habits.count { it.beat(now) }} of ${s.habits.size} past ${s.habits[0].label.lowercase()}")
        v.removeAllViews(R.id.rows)
        val (n, tall) = rows(s.habits.size, height)
        for ((i, x) in s.habits.take(n).withIndex()) {
            val big = n == 1 && tall >= 140
            val r = RemoteViews(ctx.packageName, if (big) R.layout.widget_row_big else if (tall >= 96) R.layout.widget_row else R.layout.widget_row_small)
            clockTile(ctx, r, x, now, s.seconds, if (i % 2 == 0) R.drawable.w_row else R.drawable.w_row_alt, R.drawable.w_row_bright, if (big) 22f else if (tall >= 96) 20f else 18f)
            if (big) wide(r, x, now)
            hand(ctx, r, x, now)
            v.addView(R.id.rows, r)
        }
    }
}

/** Picks which habit a single-habit widget shows; runs when the widget is added, and again from the
 *  launcher's widget settings (reconfigurable). Backing out cancels adding the widget. */
class WidgetConfig : Activity() {
    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        val done = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        setResult(RESULT_CANCELED, done)
        // With a configure activity the system skips the widget's first onUpdate; without this it keeps
        // the layout's sample text and never starts its minute tick.
        fun ok() {
            val provider: ComponentName? = AppWidgetManager.getInstance(this).getAppWidgetInfo(id)?.provider
            if (provider != null) sendBroadcast(Intent(AppWidgetManager.ACTION_APPWIDGET_UPDATE).setComponent(provider)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, intArrayOf(id)))
            setResult(RESULT_OK, done)
            finish()
        }
        val habits = state(es.antonborri.home_widget.HomeWidgetPlugin.getData(this)).habits
        if (habits.isEmpty()) return ok() // widget shows "add a habit" until there is one
        AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Dialog_Alert)
            .setTitle("Show which habit?")
            .setItems(habits.map { it.name }.toTypedArray()) { _, i ->
                choices(this).edit().putInt("w$id", habits[i].id).apply()
                ok()
            }
            .setOnCancelListener { finish() }
            .show()
    }
}
