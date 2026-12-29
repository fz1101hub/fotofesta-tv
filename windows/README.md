# FotoFesta per Windows

App nativa per Windows 10 (dalla 1809) e Windows 11, scritta in C# con WinUI 3: colonna di icone che si allarga con i nomi, materiale Mica, tema chiaro o scuro come Windows, schermo intero.

È la prima tappa: mostra le foto e i video del PC. Le foto degli invitati, i giochi e gli spettacoli ci sono solo nelle app per TV e Mac.

| Funzione | Come |
| --- | --- |
| Home «Cinema» | Una foto della raccolta in uso a tutta finestra, il titolo, «Avvia slideshow» e gli album più recenti |
| Cartelle e album | Parte da Immagini; se ne aggiungono altre con «Aggiungi una cartella» o trascinandole sulla finestra. Ogni cartella con foto o video è un album |
| Slideshow | Schermo intero, dissolvenza, movimento lento, sfondo sfocato, bordi neri o schermo pieno, video, orologio. Lo schermo resta acceso |
| Tastiera | Frecce per cambiare foto, spazio per la pausa, Esc per uscire, F11 per lo schermo intero |
| Lingue | Italiano, inglese, francese, spagnolo e tedesco |

L’app legge soltanto le cartelle scelte e non si collega a Internet. I file che OneDrive tiene solo in rete si scaricano quando lo slideshow li mostra; per le copertine si preferiscono quelli già sul PC. Le foto HEIC e AVIF e alcuni video chiedono le estensioni gratuite di Microsoft Store: quello che Windows non apre si salta.

## Provarla

Nella pagina Actions, workflow «Windows CI», scarica `FotoFesta-Windows`, estrai la cartella e apri `FotoFesta.exe`: non serve installare niente. L’app non è firmata, quindi SmartScreen avvisa al primo avvio («Ulteriori informazioni», poi «Esegui comunque»). Pubblicata sul Microsoft Store la firma lo Store.

Impostazioni e un eventuale `errore.txt` stanno in `%LOCALAPPDATA%\FotoFesta`.

## Sviluppo

Serve .NET 10 SDK. Il nucleo si prova ovunque; l’app si avvia solo su Windows, ma su Linux e macOS si controlla che compili, perché l’interfaccia è tutta in C# senza file XAML.

```
dotnet run --project FotoFesta.Core.Tests
dotnet build FotoFesta
```

- `FotoFesta.Core`: ricerca degli album, ordine dello slideshow, movimento, impostazioni e testi (`Strings/*.json`), senza dipendenze da Windows.
- `FotoFesta`: le schermate.
- `scripts/screenshots.ps1`: apre l’app in ogni situazione e fotografa la finestra; lo usa la CI.
