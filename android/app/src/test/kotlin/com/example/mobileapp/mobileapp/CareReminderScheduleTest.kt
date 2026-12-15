package com.example.mobileapp.mobileapp

import java.util.Calendar
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test

class CareReminderScheduleTest {
    private fun time(day: Int, hour: Int, minute: Int = 0): Long = Calendar.getInstance().apply {
        clear()
        set(2026, Calendar.DECEMBER, day, hour, minute)
    }.timeInMillis

    private fun reminder() = JSONObject().put("enabled", true).put("hour", 7).put("minute", 0)
        .put("intervalDays", 1).put("daysOfWeek", JSONArray("[1,2,3,4,5,6,7]"))

    @Test fun dailyReminderMovesToNextDayAfterItsTime() {
        assertEquals(time(4, 7), CareReminderNotifications.nextTime(reminder(), time(4, 6)))
        assertEquals(time(5, 7), CareReminderNotifications.nextTime(reminder(), time(4, 7)))
    }

    @Test fun disabledAndEmptyWeekdayRemindersAreNotScheduled() {
        assertNull(CareReminderNotifications.nextTime(reminder().put("enabled", false), time(4, 6)))
        assertNull(CareReminderNotifications.nextTime(reminder().put("daysOfWeek", JSONArray()), time(4, 6)))
    }

    @Test fun mondayOnlyReminderSkipsWeekend() {
        assertEquals(time(7, 7), CareReminderNotifications.nextTime(
            reminder().put("daysOfWeek", JSONArray("[1]")), time(4, 8)))
    }

    @Test fun intervalReminderRetainsItsAnchorDateAndClockTime() {
        val record = reminder().put("intervalDays", 3).put("nextTriggerAt", time(4, 7))
        assertEquals(time(7, 7), CareReminderNotifications.nextTime(record, time(4, 8)))
        assertEquals(time(10, 7), CareReminderNotifications.nextTime(record, time(8, 8)))
    }

    @Test fun calendarAppointmentFiresOnceAtItsSelectedTime() {
        val selected = time(9, 14, 25)
        val record = reminder().put("intervalDays", 0).put("nextTriggerAt", selected)
        assertEquals(selected, CareReminderNotifications.nextTime(record, time(8, 6)))
        assertNull(CareReminderNotifications.nextTime(record, selected))
        assertNull(CareReminderNotifications.nextTime(record, time(10, 6)))
        assertNull(CareReminderNotifications.nextTime(record.put("enabled", false), time(8, 6)))
    }
}
