package com.example.mobileapp.mobileapp

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import java.util.Calendar
import org.json.JSONArray
import org.json.JSONObject

/** Persists scheduled reminders and delivered messages across process restarts. */
object CareReminderNotifications {
    var onDelivered: (() -> Unit)? = null
    private const val STORE = "care_reminder_notifications"
    private const val ACTIVE_ACCOUNT = "active_account"
    private const val CHANNEL = "care_reminders"
    private const val VIBRATION_CHANNEL = "care_reminders_vibrate"
    private const val SHOW_NOTIFICATIONS = "show_notifications"
    private const val VIBRATE = "vibrate"
    private const val CATEGORIES = "categories"
    private const val REMINDERS = "reminders"
    private val categories = setOf("results", REMINDERS, "notices", "support", "other")
    private fun prefs(context: Context) = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
    private fun manager(context: Context) = context.getSystemService(NotificationManager::class.java)
    private fun accountPrefs(context: Context, accountId: String) =
        context.getSharedPreferences("${STORE}_$accountId", Context.MODE_PRIVATE)
    private fun activeAccount(context: Context) = prefs(context).getString(ACTIVE_ACCOUNT, null)
    private fun reminders(store: SharedPreferences) = JSONArray(store.getString("reminders", "[]"))

    private fun channelFor(vibrate: Boolean) = if (vibrate) VIBRATION_CHANNEL else CHANNEL

    fun language(context: Context): String {
        val saved = prefs(context).getString("language", "system")
        val code = if (saved == "system") context.resources.configuration.locales[0].language else saved
        return when (code) {
            "en", "zh", "ja", "ko" -> code
            else -> "vi"
        }
    }

    fun setLanguage(context: Context, language: String?) {
        prefs(context).edit().putString("language", language).apply()
        if (Build.VERSION.SDK_INT >= 26) {
            for (vibrate in listOf(false, true)) {
                if (manager(context).getNotificationChannel(channelFor(vibrate)) != null) {
                    createChannel(context, vibrate)
                }
            }
        }
    }

    private fun createChannel(context: Context, vibrate: Boolean) {
        if (Build.VERSION.SDK_INT < 26) return
        val (name, details) = when (language(context)) {
            "en" -> (if (vibrate) "Care reminders (vibrate)" else "Care reminders") to "Oral care reminders enabled in BreathCare"
            "zh" -> (if (vibrate) "护理提醒（振动）" else "护理提醒") to "BreathCare 口腔护理提醒"
            "ja" -> (if (vibrate) "ケアのリマインダー（振動）" else "ケアのリマインダー") to "BreathCare の口腔ケア通知"
            "ko" -> (if (vibrate) "관리 알림 (진동)" else "관리 알림") to "BreathCare 구강 관리 알림"
            else -> (if (vibrate) "Nhắc nhở chăm sóc (có rung)" else "Nhắc nhở chăm sóc") to "Lịch chăm sóc răng miệng đã bật trong BreathCare"
        }
        manager(context).createNotificationChannel(
            NotificationChannel(channelFor(vibrate), name, NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = details
                enableVibration(vibrate)
            }
        )
    }

    private fun enabled(context: Context, vibrate: Boolean): Boolean {
        createChannel(context, false)
        if (vibrate) createChannel(context, true)
        if (Build.VERSION.SDK_INT >= 33 && context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)
            != PackageManager.PERMISSION_GRANTED) return false
        if (!manager(context).areNotificationsEnabled()) return false
        if (Build.VERSION.SDK_INT < 26) return true
        return setOf(CHANNEL, channelFor(vibrate)).all { id ->
            manager(context).getNotificationChannel(id)?.importance != NotificationManager.IMPORTANCE_NONE
        }
    }

    private fun selectedCategories(store: SharedPreferences?) =
        store?.getStringSet(CATEGORIES, categories) ?: categories

    private fun allowsReminders(store: SharedPreferences) =
        store.getBoolean(SHOW_NOTIFICATIONS, true) && REMINDERS in selectedCategories(store)

    @Synchronized fun setPreferences(
        context: Context, accountId: String?, showNotifications: Boolean, vibrate: Boolean,
        selectedCategories: List<String>
    ): Boolean {
        if (accountId == null || accountId != activeAccount(context)) return false
        val store = accountPrefs(context, accountId)
        val saved = store.edit().putBoolean(SHOW_NOTIFICATIONS, showNotifications)
            .putBoolean(VIBRATE, vibrate)
            .putStringSet(CATEGORIES, categories.intersect(selectedCategories.toSet())).commit()
        if (saved && !allowsReminders(store)) manager(context).cancelAll()
        return saved
    }

    private fun pending(context: Context, accountId: String?, id: String): PendingIntent {
        val intent = Intent(context, CareReminderReceiver::class.java).apply {
            val uri = Uri.Builder().scheme("breathcare").authority("reminder")
            if (accountId != null) uri.appendPath(accountId)
            data = uri.appendPath(id).build()
            putExtra("id", id)
            putExtra("account_id", accountId)
        }
        return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    @Synchronized fun selectAccount(context: Context, accountId: String?, usesLegacyData: Boolean) {
        require(accountId == null || accountId.matches(Regex("[A-Za-z0-9_-]{32}")))
        val settings = prefs(context)
        val previousId = activeAccount(context)
        if (settings.getBoolean("scoped", false) && previousId == accountId) return
        val previous = previousId?.let { accountPrefs(context, it) } ?: settings
        val alarms = context.getSystemService(AlarmManager::class.java)
        val old = reminders(previous)
        for (i in 0 until old.length()) {
            alarms.cancel(pending(context, previousId, old.getJSONObject(i).getString("id")))
        }
        manager(context).cancelAll()
        val settingsEdit = settings.edit().putBoolean("scoped", true).remove("reminders")
        if (accountId == null) {
            settingsEdit.remove(ACTIVE_ACCOUNT)
        } else {
            val store = accountPrefs(context, accountId)
            if (usesLegacyData && !settings.getBoolean("legacy_inbox_migrated", false)) {
                val transfer = store.edit()
                settings.getString("inbox", null)?.let { transfer.putString("inbox", it) }
                settings.all.forEach { (key, value) ->
                    if (key.startsWith("last_") && value is Long) {
                        transfer.putLong(key, value)
                        settingsEdit.remove(key)
                    }
                }
                check(transfer.commit())
                settingsEdit.remove("inbox").putBoolean("legacy_inbox_migrated", true)
            }
            settingsEdit.putString(ACTIVE_ACCOUNT, accountId)
        }
        check(settingsEdit.commit())
        reschedule(context)
    }

    @Synchronized fun isActiveAccount(context: Context, accountId: String?) =
        accountId != null && accountId == activeAccount(context)

    @Synchronized fun sync(context: Context, accountId: String?, values: List<Map<String, Any?>>) {
        if (accountId == null || accountId != activeAccount(context)) return
        val store = accountPrefs(context, accountId)
        val alarms = context.getSystemService(AlarmManager::class.java)
        val old = reminders(store)
        val next = JSONArray()
        for (value in values) next.put(JSONObject(value))
        val previous = (0 until old.length()).associate { old.getJSONObject(it).getString("id") to old.getJSONObject(it) }
        val updated = (0 until next.length()).associate { next.getJSONObject(it).getString("id") to next.getJSONObject(it) }
        for ((id, record) in previous) {
            if (record.toString() != updated[id]?.toString()) alarms.cancel(pending(context, accountId, id))
        }
        check(store.edit().putString("reminders", next.toString()).commit())
        for ((id, record) in updated) {
            if (record.toString() != previous[id]?.toString()) schedule(context, accountId, store, record)
        }
    }

    fun nextTime(reminder: JSONObject, after: Long): Long? {
        if (!reminder.optBoolean("enabled")) return null
        val configuredInterval = reminder.optInt("intervalDays", 1)
        val seed = reminder.optLong("nextTriggerAt", 0)
        if (configuredInterval == 0) return seed.takeIf { it > after }
        val interval = configuredInterval.coerceAtLeast(1)
        val candidate = Calendar.getInstance().apply {
            timeInMillis = if (interval > 1 && seed > 0) seed else after
            set(Calendar.HOUR_OF_DAY, reminder.optInt("hour", 7).coerceIn(0, 23))
            set(Calendar.MINUTE, reminder.optInt("minute", 0).coerceIn(0, 59))
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        while (candidate.timeInMillis <= after) candidate.add(Calendar.DATE, interval)
        val days = reminder.optJSONArray("daysOfWeek") ?: JSONArray("[1,2,3,4,5,6,7]")
        if (days.length() == 0) return null
        repeat(7) {
            val weekday = (candidate.get(Calendar.DAY_OF_WEEK) + 5) % 7 + 1
            if ((0 until days.length()).any { days.optInt(it) == weekday }) return candidate.timeInMillis
            candidate.add(Calendar.DATE, interval)
        }
        return null
    }

    private fun schedule(context: Context, accountId: String, store: SharedPreferences, reminder: JSONObject) {
        val now = System.currentTimeMillis()
        val last = store.getLong("last_${reminder.getString("id")}", 0)
        val time = nextTime(reminder, maxOf(now, last)) ?: return
        context.getSystemService(AlarmManager::class.java).setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP, time, pending(context, accountId, reminder.getString("id"))
        )
    }

    @Synchronized fun reschedule(context: Context) {
        val accountId = activeAccount(context) ?: return
        val store = accountPrefs(context, accountId)
        val all = reminders(store)
        for (i in 0 until all.length()) schedule(context, accountId, store, all.getJSONObject(i))
    }

    @Synchronized fun deliver(context: Context, accountId: String?, id: String) {
        if (accountId == null || accountId != activeAccount(context)) return
        val store = accountPrefs(context, accountId)
        val all = reminders(store)
        val reminder = (0 until all.length()).map { all.getJSONObject(it) }
            .firstOrNull { it.getString("id") == id && it.optBoolean("enabled") } ?: return
        val now = System.currentTimeMillis()
        val last = store.getLong("last_$id", 0)
        if (reminder.optInt("intervalDays", 1) == 0) {
            val scheduled = reminder.optLong("nextTriggerAt", 0)
            if (scheduled <= last || scheduled > now) return
        } else if (now - last < 60_000) {
            return
        }
        val message = JSONObject().put("id", "$id:$now").put("title", reminder.getString("title"))
            .put("body", reminder.optString("description")).put("receivedAt", now).put("read", false)
            .put("category", REMINDERS)
        val inbox = JSONArray().put(message)
        val previous = JSONArray(store.getString("inbox", "[]"))
        for (i in 0 until minOf(previous.length(), 99)) inbox.put(previous.getJSONObject(i))
        store.edit().putString("inbox", inbox.toString()).putLong("last_$id", now).commit()
        onDelivered?.invoke()
        val vibrate = store.getBoolean(VIBRATE, false)
        if (allowsReminders(store) && enabled(context, vibrate)) {
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)!!
                .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra("care_reminder_open", true)
                .putExtra("care_reminder_account", accountId)
            val click = PendingIntent.getActivity(context, 100, launch, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            val builder = if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(context, channelFor(vibrate))
            } else {
                Notification.Builder(context).apply { if (vibrate) setVibrate(longArrayOf(0, 250)) }
            }
            val suffix = language(context).replaceFirstChar { it.uppercaseChar() }
            val title = message.getString("title")
            val body = message.getString("body")
            val displayBody = reminder.optString("description$suffix", body)
            val notification = builder.setSmallIcon(R.drawable.ic_care_notification)
                .setContentTitle(reminder.optString("title$suffix", title))
                .setContentText(displayBody)
                .setStyle(Notification.BigTextStyle().bigText(displayBody))
                .setContentIntent(click).setAutoCancel(true).build()
            manager(context).notify(id.hashCode(), notification)
        }
        schedule(context, accountId, store, reminder)
    }

    @Synchronized fun state(context: Context): Map<String, Any> {
        val store = activeAccount(context)?.let { accountPrefs(context, it) }
        val vibrate = store?.getBoolean(VIBRATE, false) ?: false
        val list = JSONArray(store?.getString("inbox", "[]") ?: "[]")
        val entries = (0 until list.length()).map { index ->
            val entry = list.getJSONObject(index)
            mapOf("id" to entry.getString("id"), "title" to entry.getString("title"),
                "body" to entry.getString("body"), "receivedAt" to entry.getLong("receivedAt"),
                "read" to entry.optBoolean("read"), "category" to entry.optString("category", REMINDERS))
        }
        return mapOf("enabled" to enabled(context, vibrate), "items" to entries,
            "preferences" to mapOf(
                "showNotifications" to (store?.getBoolean(SHOW_NOTIFICATIONS, true) ?: true),
                "vibrate" to vibrate,
                "categories" to selectedCategories(store).toList()
            )
        )
    }

    @Synchronized fun markRead(context: Context) {
        val accountId = activeAccount(context) ?: return
        val store = accountPrefs(context, accountId)
        if (!store.getBoolean(SHOW_NOTIFICATIONS, true)) return
        val selected = selectedCategories(store)
        val inbox = JSONArray(store.getString("inbox", "[]"))
        for (i in 0 until inbox.length()) {
            val entry = inbox.getJSONObject(i)
            if (entry.optString("category", REMINDERS) in selected) entry.put("read", true)
        }
        store.edit().putString("inbox", inbox.toString()).commit()
    }
}

class CareReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getStringExtra("id")
        if (id == null) CareReminderNotifications.reschedule(context)
        else CareReminderNotifications.deliver(context, intent.getStringExtra("account_id"), id)
    }
}
