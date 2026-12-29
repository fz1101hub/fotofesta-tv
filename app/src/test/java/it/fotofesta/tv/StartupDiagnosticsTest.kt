package it.fotofesta.tv

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StartupDiagnosticsTest {
    @Test
    fun `the report names classes and methods but never the message`() {
        val report = StartupDiagnostics.describe(IllegalStateException("token segreto", SecurityException("http://192.168.1.5/?k=chiave")))
        assertTrue(report.startsWith("java.lang.IllegalStateException"))
        assertTrue(report.contains("java.lang.SecurityException"))
        assertTrue(report.contains("StartupDiagnosticsTest"))
        assertFalse(report.contains("segreto"))
        assertFalse(report.contains("chiave"))
    }
}
