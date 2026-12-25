package it.fotofesta.tv.guests

import java.util.Calendar
import java.util.TimeZone

/** Azzeramento notturno: quando una festa va chiusa, anche se all'ora stabilita la TV era spenta. */
object NightlyReset {
    /**
     * Vero se dall'inizio della festa ([startedAtMillis]) è passata l'ora [hour]. Con la TV spenta o in
     * standby a quell'ora, la festa del giorno prima si chiude alla riaccensione.
     */
    fun due(nowMillis: Long, startedAtMillis: Long, hour: Int, zone: TimeZone = TimeZone.getDefault()): Boolean {
        if (hour !in 0..23) return false
        // Molte TV si accendono con l'orologio sbagliato finché non lo leggono dalla rete.
        if (nowMillis < MIN_CLOCK || startedAtMillis < MIN_CLOCK) return false
        val last = Calendar.getInstance(zone).apply {
            timeInMillis = nowMillis
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (timeInMillis > nowMillis) add(Calendar.DAY_OF_YEAR, -1)
        }
        return startedAtMillis < last.timeInMillis
    }

    /** 1° gennaio 2024: prima di allora l'app non esisteva. */
    private const val MIN_CLOCK = 1_704_067_200_000L
}
