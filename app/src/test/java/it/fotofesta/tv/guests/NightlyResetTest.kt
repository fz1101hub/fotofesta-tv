package it.fotofesta.tv.guests

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.TimeZone

class NightlyResetTest {
    private val zone = TimeZone.getTimeZone("Europe/Rome")

    private fun at(text: String) = LocalDateTime.parse(text).atZone(ZoneId.of("Europe/Rome")).toInstant().toEpochMilli()

    private fun due(now: String, started: String, hour: Int = 5) =
        NightlyReset.due(at(now), at(started), hour, zone = zone)

    @Test
    fun `the party ends at the chosen hour`() {
        assertFalse(due("2026-12-26T04:59:59", "2026-12-25T21:00:00"))
        assertTrue(due("2026-12-26T05:00:05", "2026-12-25T21:00:00"))
    }

    @Test
    fun `a TV that was off at that hour catches up when it is turned on`() {
        assertTrue(due("2026-12-26T11:30:00", "2026-12-25T21:00:00"))
        assertTrue(due("2026-12-27T02:00:00", "2026-12-25T21:00:00"))
    }

    @Test
    fun `a party started after the reset goes on`() {
        assertFalse(due("2026-12-26T11:30:00", "2026-12-26T05:00:03"))
        assertFalse(due("2026-12-26T23:59:00", "2026-12-26T18:00:00"))
    }

    @Test
    fun `choosing an hour that has already passed does not end the running party`() {
        val started = at("2026-12-25T21:00:00")
        val chosen = at("2026-12-26T12:00:00")
        assertFalse(NightlyReset.due(at("2026-12-26T12:00:20"), started, 5, chosen, zone))
        assertTrue(NightlyReset.due(at("2026-12-27T05:00:05"), started, 5, chosen, zone))
    }

    @Test
    fun `off, or with a clock that is not set yet`() {
        assertFalse(due("2026-12-26T11:30:00", "2026-12-25T21:00:00", hour = -1))
        assertFalse(due("1970-01-01T05:00:00", "2026-12-25T21:00:00"))
        assertFalse(due("2026-12-26T11:30:00", "1970-01-01T00:10:00"))
    }
}
