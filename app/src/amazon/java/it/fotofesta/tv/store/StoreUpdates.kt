package it.fotofesta.tv.store

import androidx.activity.ComponentActivity

/** Sull'Amazon Appstore gli aggiornamenti li installa Fire OS da solo: qui non c'è nulla da fare. */
@Suppress("UNUSED_PARAMETER")
class StoreUpdates(activity: ComponentActivity) {
    fun start() = Unit

    fun setIdle(free: Boolean) = Unit

    fun onLeave() = Unit

    fun stop() = Unit
}
