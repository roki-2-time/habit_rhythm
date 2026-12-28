package kz.study.habit_rhythm

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import java.util.Calendar

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val reminders = read(context)
        if (intent.action != ACTION) {
            reminders.values.forEach { schedule(context, it) }
            return
        }

        val id = intent.data?.lastPathSegment ?: return
        val reminder = reminders[id] ?: return
        schedule(context, reminder)
        val manager = context.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Habit Rhythm", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        val open = PendingIntent.getActivity(
            context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val notification = if (Build.VERSION.SDK_INT >= 26) {
            Notification.Builder(context, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        manager.notify(id, 1, notification
            .setSmallIcon(R.drawable.ic_reminder)
            .setContentTitle(reminder.title)
            .setSubText("Habit Rhythm")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build())
    }

    private data class Reminder(val id: String, val title: String, val minute: Int)

    companion object {
        private const val ACTION = "kz.study.habit_rhythm.REMIND"
        private const val CHANNEL = "habits"
        private const val STORE = "habit_reminders"

        private fun preferences(context: Context) =
            context.getSharedPreferences(STORE, Context.MODE_PRIVATE)

        private fun read(context: Context): Map<String, Reminder> {
            val items = JSONArray(preferences(context).getString("items", "[]"))
            return (0 until items.length()).associate { index ->
                val row = items.getJSONArray(index)
                val id = row.getString(0)
                id to Reminder(id, row.getString(1), row.getInt(2))
            }
        }

        fun sync(context: Context, arguments: List<*>) {
            val old = read(context)
            val desired = arguments.map { value ->
                val row = value as Map<*, *>
                Reminder(row["id"] as String, row["title"] as String, row["minute"] as Int)
            }.associateBy { it.id }

            val items = JSONArray()
            desired.values.forEach { reminder ->
                items.put(JSONArray().put(reminder.id).put(reminder.title).put(reminder.minute))
            }
            check(preferences(context).edit().putString("items", items.toString()).commit())

            val alarm = context.getSystemService(AlarmManager::class.java)
            (old.keys - desired.keys).forEach { id ->
                alarm.cancel(pending(context, id))
            }
            desired.values.filter { old[it.id] != it }.forEach { schedule(context, it) }
        }

        private fun pending(context: Context, id: String): PendingIntent {
            val intent = Intent(context, ReminderReceiver::class.java)
                .setAction(ACTION)
                .setData(Uri.Builder().scheme("habit-rhythm").authority("reminder").appendPath(id).build())
            return PendingIntent.getBroadcast(
                context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        private fun schedule(context: Context, reminder: Reminder) {
            val now = Calendar.getInstance()
            val next = (now.clone() as Calendar).apply {
                set(Calendar.HOUR_OF_DAY, reminder.minute / 60)
                set(Calendar.MINUTE, reminder.minute % 60)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
                if (timeInMillis <= now.timeInMillis) add(Calendar.DAY_OF_YEAR, 1)
            }
            val alarm = context.getSystemService(AlarmManager::class.java)
            alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next.timeInMillis, pending(context, reminder.id))
        }
    }
}
