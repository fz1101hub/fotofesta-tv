package it.fotofesta.tv

import android.app.Activity
import android.app.Application
import android.content.Context
import android.graphics.Color
import android.graphics.Typeface
import android.os.Build
import android.os.Process
import android.os.SystemClock
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/**
 * Se l'app si chiude per un errore appena aperta, all'avvio dopo MainActivity mostra il tipo di
 * errore con widget nativi di Android, che funzionano anche se l'interfaccia Compose non parte su
 * quella TV: basta una foto dello schermo per capire cosa correggere. Niente va in rete, e resta solo
 * l'ultimo rapporto, senza il testo dell'errore (che potrebbe contenere indirizzi o nomi).
 */
internal object StartupDiagnostics {
    private const val PREFS = "fotofesta_startup_diagnostics"
    private const val LAST_CRASH = "last_uncaught_exception"
    private const val MAX_FRAMES = 12
    /** Solo gli errori dell'avvio: uno a metà festa non deve fermare chi riapre l'app. */
    private const val STARTUP_MS = 30_000L
    /** Dopo questo tempo l'app riprova da sola: in un locale nessuno ha il telecomando in mano. */
    private const val AUTO_RETRY_MS = 20_000L

    fun install(application: Application) {
        val startedAt = SystemClock.elapsedRealtime()
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                if (SystemClock.elapsedRealtime() - startedAt < STARTUP_MS) save(application, describe(error))
            } catch (_: Throwable) {
                // Salvare il rapporto non deve impedire al sistema di chiudere l'app come sempre.
            }
            if (previous != null) previous.uncaughtException(thread, error) else Process.killProcess(Process.myPid())
        }
    }

    /** Classi e metodi dell'errore e delle sue cause, senza messaggi. */
    internal fun describe(error: Throwable): String =
        generateSequence(error) { it.cause }.take(3).joinToString("\n") { cause ->
            cause.javaClass.name + cause.stackTrace.take(MAX_FRAMES).joinToString("") { "\n  ${it.className}.${it.methodName}:${it.lineNumber}" }
        }

    // Scrittura sincrona voluta: subito dopo Android chiude il processo.
    @android.annotation.SuppressLint("ApplySharedPref")
    private fun save(context: Context, report: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(LAST_CRASH, report).commit()
    }

    /** L'errore dell'avvio precedente, una volta sola. */
    @android.annotation.SuppressLint("ApplySharedPref")
    fun takeLastCrash(context: Context): String? {
        val preferences = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val report = preferences.getString(LAST_CRASH, null) ?: return null
        preferences.edit().remove(LAST_CRASH).commit()
        return report
    }

    /** Schermata con l'errore e il pulsante per riprovare; dopo venti secondi si riprova da soli. */
    fun showRecovery(activity: Activity, report: String, retry: () -> Unit) {
        val density = activity.resources.displayMetrics.density
        fun dp(value: Int): Int = (value * density).toInt()
        val column = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.rgb(13, 15, 19))
            setPadding(dp(48), dp(28), dp(48), dp(28))
        }
        fun text(value: String, size: Float, color: Int) = TextView(activity).apply {
            text = value
            textSize = size
            setTextColor(color)
            setPadding(0, 0, 0, dp(12))
            column.addView(this)
        }
        text(activity.getString(R.string.startup_error_title), 26f, Color.WHITE).setTypeface(null, Typeface.BOLD)
        text(activity.getString(R.string.startup_error_body), 17f, Color.LTGRAY)
        var done = false
        val once = {
            if (!done && !activity.isFinishing) {
                done = true
                retry()
            }
        }
        val button = Button(activity).apply {
            text = activity.getString(R.string.startup_error_retry)
            setOnClickListener { once() }
        }
        column.addView(button, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        val version = "FotoFesta ${BuildConfig.VERSION_NAME} · Android ${Build.VERSION.RELEASE} (${Build.VERSION.SDK_INT}) · ${Build.MANUFACTURER} ${Build.MODEL}"
        text("\n$version\n$report", 13f, Color.rgb(255, 193, 69)).typeface = Typeface.MONOSPACE
        activity.setContentView(ScrollView(activity).apply {
            isFillViewport = true
            addView(column, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        })
        button.requestFocus()
        button.postDelayed(once, AUTO_RETRY_MS)
    }
}
