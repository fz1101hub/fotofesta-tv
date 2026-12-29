package it.fotofesta.tv.data

import android.content.Context
import android.net.Uri
import android.os.Build
import android.util.Log
import it.fotofesta.tv.appServices
import it.fotofesta.tv.files.FileBrowser
import it.fotofesta.tv.files.toUsbPhotoItem
import it.fotofesta.tv.guests.toPhotoItem
import it.fotofesta.tv.model.PhotoItem
import it.fotofesta.tv.model.combineWithGuests
import it.fotofesta.tv.network.NetworkFolder
import it.fotofesta.tv.smb.SmbFolder
import it.fotofesta.tv.smb.SmbLogin
import java.io.File
import java.io.IOException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Raccolta attiva dell'ultima sorgente scelta (Google Foto, cartella USB, di rete o condivisa, album
 * iCloud, foto demo), con le foto approvate degli invitati se la festa è in corso. La usa il
 * salvaschermo, che gira senza l'interfaccia dell'app.
 */
class ActiveCollection(private val context: Context) {
    suspend fun load(): List<PhotoItem> = withContext(Dispatchers.IO) {
        val settings = SettingsRepository(context)
        val photos = when (settings.loadLastSource()) {
            // Le foto Google si caricano da Google durante il salvaschermo: serve la connessione.
            // Una selezione scaduta presso Google viene tolta dall'archivio al primo caricamento fallito.
            "GOOGLE" -> context.appServices.googleSelection.current()?.toPhotos().orEmpty()
            "USB" -> settings.loadUsbFolder()?.let(::scanFolder)
                ?: settings.loadUsbTree()?.let { scanUsb(Uri.parse(it)) }.orEmpty()
            // Le foto in rete si caricano dal server di casa: serve che sia acceso.
            "NETWORK" -> settings.loadNetworkFolder()?.let(::scanNetwork).orEmpty()
            // Le cartelle condivise si leggono dal computer o dal NAS: serve che sia acceso.
            "SMB" -> settings.loadSmbFolder()?.let { scanSmb(it, settings.loadSmbPassword()) }.orEmpty()
            // Le foto di iCloud si caricano da Apple durante il salvaschermo: serve la connessione.
            "ICLOUD" -> settings.loadICloudToken()?.let { loadICloud(it) }.orEmpty()
            else -> emptyList()
        }
        // All'avvio a freddo del salvaschermo le foto di una festa interrotta si stanno ancora riprendendo.
        val party = context.appServices.guests
        withTimeoutOrNull(3_000) { party.ready.first { it } }
        // Con il rullino usa e getta non ancora sviluppato le foto restano nascoste anche qui.
        val skipped = context.appServices.curator.skipped.value
        val guests = party.visiblePhotos().filterNot { it.id in skipped }.map { it.toPhotoItem(context) }
        // Il salvaschermo mostra solo le foto: un video acceso da solo nella notte non è un salvaschermo.
        val stills = photos.filterNot { it.video }
        combineWithGuests(
            base = stills.ifEmpty { DemoPhotos.load(context) },
            baseIsDemo = stills.isEmpty(),
            guests = guests,
            partyActive = false,
        )
    }

    /** Cartella scelta con il browser interno; vuota se il disco è scollegato o il permesso revocato. */
    private fun scanFolder(path: String): List<PhotoItem> = runCatching {
        FileBrowser(FileBrowser.imageExtensions(Build.VERSION.SDK_INT)).scanPhotos(File(path)).map { it.toUsbPhotoItem() }
    }.getOrDefault(emptyList())

    /** Cartella di un server della rete di casa; vuota se il server è spento o irraggiungibile. */
    private fun scanNetwork(folder: NetworkFolder): List<PhotoItem> = runCatching {
        val media = context.appServices.networkMedia
        val server = media.find(folder.udn, folder.location) ?: return@runCatching emptyList()
        try {
            media.scanPhotos(server, folder.containerId)
        } catch (failure: IOException) {
            // Il server ricordato non risponde (ha cambiato indirizzo dopo lo standby): si ricerca una volta.
            media.forget(folder.udn)
            val found = media.find(folder.udn, folder.location) ?: throw failure
            media.scanPhotos(found, folder.containerId)
        }
    }.onFailure { Log.w("ActiveCollection", "Cartella di rete non disponibile", it) }.getOrDefault(emptyList())

    /** Cartella condivisa (SMB); vuota se il computer è spento o l'accesso non vale più. */
    private fun scanSmb(folder: SmbFolder, password: String): List<PhotoItem> = runCatching {
        val shares = context.appServices.smbShares
        shares.remember(folder.location, SmbLogin(folder.user, password, folder.domain))
        shares.scanPhotos(folder.location)
    }.onFailure { Log.w("ActiveCollection", "Cartella condivisa non disponibile", it) }.getOrDefault(emptyList())

    /** Album condiviso di iCloud; vuoto se non si legge (link non più pubblico, niente rete). */
    private suspend fun loadICloud(token: String): List<PhotoItem> = try {
        val services = context.appServices
        val album = services.icloudClient.album(token)
        services.icloudStream.use(album)
        album.toPhotos()
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (failure: Exception) {
        Log.w("ActiveCollection", "Album iCloud non disponibile", failure)
        emptyList()
    }

    private suspend fun scanUsb(treeUri: Uri): List<PhotoItem> = try {
        UsbPhotoRepository(context).scan(treeUri)
    } catch (cancelled: CancellationException) {
        throw cancelled
    } catch (failure: Exception) {
        // Disco scollegato o permesso revocato: il salvaschermo ripiega sulle foto demo.
        Log.w("ActiveCollection", "Cartella USB non disponibile", failure)
        emptyList()
    }
}
