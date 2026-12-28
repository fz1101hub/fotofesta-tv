package it.fotofesta.tv.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.FolderOpen
import androidx.compose.material.icons.rounded.Groups
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import it.fotofesta.tv.R
import it.fotofesta.tv.model.GuestsUiState
import it.fotofesta.tv.model.GuideStep

/**
 * Guida iniziale in tre passi: quali foto mostrare, accendere la festa, provare il QR con il proprio
 * telefono. Si può saltare, e rivedere dalle impostazioni.
 */
@Composable
fun GuideScreen(
    step: GuideStep,
    guests: GuestsUiState,
    essential: Boolean,
    showGoogle: Boolean,
    onGuests: () -> Unit,
    onFolder: () -> Unit,
    onGoogle: () -> Unit,
    onStartParty: () -> Unit,
    onBack: () -> Unit,
    /** Fine della guida; true per far partire subito lo slideshow della festa. */
    onFinish: (Boolean) -> Unit,
) {
    // Il filo si accende quando la festa è partita.
    Box(Modifier.fillMaxSize().stage()) {
        Garland(lit = guests.active)
        Column(Modifier.fillMaxSize().padding(horizontal = 48.dp, vertical = 27.dp)) {
            Row(Modifier.fillMaxWidth().padding(top = 18.dp), verticalAlignment = Alignment.CenterVertically) {
                BrandMark()
                Spacer(Modifier.weight(1f))
                StepDots(step)
            }
            Column(Modifier.fillMaxSize().padding(top = 36.dp), verticalArrangement = Arrangement.spacedBy(26.dp)) {
                val kicker = stringResource(R.string.guide_step, step.ordinal + 1, GuideStep.entries.size)
                when (step) {
                    GuideStep.PHOTOS -> {
                        SectionTitle(kicker, stringResource(R.string.guide_photos_title), stringResource(R.string.guide_photos_body), large = true)
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            SourceTile(
                                stringResource(R.string.guide_guests_title),
                                stringResource(R.string.guide_guests_body),
                                Icons.Rounded.Groups,
                                Lights.Coral,
                                onGuests,
                                Modifier.weight(1f).initialFocus(),
                            )
                            SourceTile(
                                stringResource(R.string.home_folders_title),
                                stringResource(R.string.guide_folder_body),
                                Icons.Rounded.FolderOpen,
                                Lights.Amber,
                                onFolder,
                                Modifier.weight(1f),
                            )
                            if (showGoogle) {
                                SourceTile(
                                    stringResource(R.string.home_google_title),
                                    stringResource(R.string.home_tile_google_body),
                                    Icons.Rounded.Cloud,
                                    Lights.Sky,
                                    onGoogle,
                                    Modifier.weight(1f),
                                )
                            }
                        }
                        TvButton(stringResource(R.string.guide_skip), { onFinish(false) }, ghost = true)
                    }
                    GuideStep.PARTY -> {
                        SectionTitle(
                            kicker,
                            stringResource(R.string.guide_party_title),
                            stringResource(if (guests.active) R.string.guide_party_running else R.string.guide_party_body),
                            large = true,
                        )
                        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Step(1, stringResource(R.string.guests_step_1))
                            Step(2, stringResource(R.string.guests_step_2))
                            Step(3, stringResource(R.string.guests_step_3))
                        }
                        Row(Modifier.padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                            TvButton(
                                stringResource(if (guests.active) R.string.guide_next else R.string.home_start_party),
                                onStartParty,
                                modifier = Modifier.initialFocus(),
                                icon = if (guests.active) Icons.AutoMirrored.Rounded.ArrowForward else Icons.Rounded.Groups,
                            )
                            TvButton(stringResource(R.string.guide_later), { onFinish(false) })
                            TvButton(stringResource(R.string.action_back), onBack, ghost = true)
                        }
                    }
                    GuideStep.QR -> Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(44.dp)) {
                        Box(Modifier.width(250.dp).height(250.dp), contentAlignment = Alignment.Center) {
                            val url = guests.url
                            if (url != null) {
                                HangingPrint(244.dp, 228.dp, 0f, Lights.Coral, Modifier.wire()) {
                                    QrCode(url, stringResource(R.string.guests_qr_send), Modifier.background(Color.White), size = 204.dp, padding = 12.dp)
                                }
                            } else {
                                WaitingOrProblem(guests, TextAlign.Center)
                            }
                        }
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(18.dp)) {
                            SectionTitle(kicker, stringResource(R.string.guide_qr_title), stringResource(R.string.guide_qr_body), large = true)
                            if (guests.url != null) {
                                val received = guests.shown + guests.pending.size > 0
                                Text(
                                    stringResource(if (received) R.string.guide_qr_received else R.string.guide_qr_waiting),
                                    style = MaterialTheme.typography.titleMedium,
                                    color = if (received) Accent else TextSecondary,
                                )
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                                TvButton(
                                    stringResource(R.string.action_start_slideshow),
                                    { onFinish(true) },
                                    modifier = Modifier.initialFocus(),
                                    icon = Icons.Rounded.PlayArrow,
                                )
                                TvButton(stringResource(R.string.guide_home), { onFinish(false) })
                            }
                            if (essential) {
                                Text(stringResource(R.string.guide_essential_note), style = MaterialTheme.typography.bodyMedium, color = TextSecondary)
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Un punto per passo; quello in corso è più largo. */
@Composable
private fun StepDots(step: GuideStep) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        GuideStep.entries.forEach {
            Box(
                Modifier.size(width = if (it == step) 26.dp else 9.dp, height = 9.dp)
                    .background(if (it <= step) Accent else SurfaceRaised, CircleShape)
            )
        }
    }
}
