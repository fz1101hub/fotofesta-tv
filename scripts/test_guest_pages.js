// Prova le pagine dei telefoni (shared/assets/guest) in Chromium con una TV finta.
// Uso: node scripts/test_guest_pages.js [parte del nome]   (serve Playwright)
// Le prove si alternano fra iPhone e Android; TELEFONO=iphone|android le fa tutte su uno,
// SHOTS=cartella salva le schermate.
"use strict";
const http = require("http");
const fs = require("fs");
const path = require("path");
const { chromium, devices } = require("playwright");

const DIR = path.join(__dirname, "..", "shared", "assets", "guest");
const CONFIG = { maxWidth: 1920, maxHeight: 1080, fit: "contain", quality: 0.88, maxBytes: 8e6, maxPixels: 16e6, maxSide: 4096, approval: false, videoSeconds: 30, maxVideoBytes: 6e7 };
const JPEG = Buffer.from("/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAP//////////////////////////////////////////////////////////////////////////////////////wgALCAABAAEBAREA/8QAFBABAAAAAAAAAAAAAAAAAAAAAP/aAAgBAQABPxA=", "base64");
const POLICY = "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src 'self' blob: data:; media-src 'self' blob:; font-src data:; connect-src 'self'";

const CALENDAR_POLICY = "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; font-src data:; connect-src 'self'; form-action 'none'; base-uri 'none'; frame-ancestors 'none'; img-src 'self' blob: data:; media-src blob:";

/** Calendario a sorpresa di sei caselle: la prima già aperta, la seconda con una foto scelta. */
const calendar = () => ({
  title: "Il nostro Avvento", maxSide: 1920, maxVideoBytes: 3e6, chunk: 1000,
  boxes: [1, 2, 3, 4, 5, 6].map((n) => ({ n, day: "2026-12-0" + n, kind: n === 2 ? "photo" : "surprise", note: "", opened: n === 1, picture: n === 2 })),
});

/** Stato della TV finta, cambiato dalle prove. */
function freshTv() {
  return {
    down: false, status: 200, uploads: [], uploadStatus: 200, uploadBody: { status: "shown", id: "f1", receipt: "r1" },
    actions: [], commands: [], commandStatus: 200, requests: {}, photoRequests: 0, parallel: 0, maxParallel: 0,
    party: { features: { reactions: true, messages: true, songs: true, wall: true }, game: { round: null }, party: {}, play: null, setup: null, disco: null, phoneWall: null, host: true },
    host: { slideshow: true, playing: true, title: "Festa", pendingPhotos: [], pendingMessages: [], songs: [], setup: { name: "", schedule: [], guests: [], kids: [], sponsors: [] } },
    wall: { count: 0, photos: [], messages: [], title: "Festa" }, wallStatus: 200, actionStatus: 200, recapStatus: 200, souvenirStatus: 200, bookStatus: 200,
  };
}

/** Ogni prova ha la sua TV: così vanno insieme senza disturbarsi. */
const tvServer = (tv) => http.createServer((request, response) => {
  if (tv.down) { request.socket.destroy(); return; }
  const url = new URL(request.url, "http://tv");
  tv.requests[url.pathname] = (tv.requests[url.pathname] || 0) + 1;
  const chunks = [];
  request.on("data", (chunk) => chunks.push(chunk));
  request.on("end", () => {
    const body = Buffer.concat(chunks);
    const json = (status, value) => { response.writeHead(status, { "Content-Type": "application/json" }); response.end(JSON.stringify(value)); };
    const page = (file) => {
      response.writeHead(200, { "Content-Type": "text/html; charset=utf-8", "Content-Security-Policy": POLICY });
      response.end(fs.readFileSync(path.join(DIR, file), "utf8").replace("__FOTOFESTA_CONFIG__", JSON.stringify(CONFIG)));
    };
    const jpeg = () => { response.writeHead(200, { "Content-Type": "image/jpeg" }); response.end(JPEG); };
    switch (url.pathname) {
      case "/":
        if (!tv.calendar) return page("index.html");
        response.writeHead(200, { "Content-Type": "text/html; charset=utf-8", "Content-Security-Policy": CALENDAR_POLICY });
        return response.end(fs.readFileSync(path.join(DIR, "calendar.html")));
      case "/state": return json(tv.calendarStatus || 200, tv.calendar || {});
      case "/photo":
        tv.parallel++; tv.maxParallel = Math.max(tv.maxParallel, tv.parallel); tv.photoRequests++;
        return setTimeout(() => { tv.parallel--; jpeg(); }, 15);
      case "/media": {
        const query = Object.fromEntries(url.searchParams);
        if (tv.mediaDown > 0) { tv.mediaDown--; request.socket.destroy(); return; }
        if (tv.mediaError) return json(tv.mediaError.status, { error: tv.mediaError.error });
        tv.pieces = tv.pieces || [];
        tv.pieces.push(Object.assign({ size: body.length, head: body.subarray(0, 3).toString("hex") }, query));
        const box = tv.calendar.boxes[query.n - 1];
        if (Number(query.at) + body.length < Number(query.total)) return json(200, { status: "more", at: Number(query.at) + body.length });
        box.kind = query.kind; box.picture = true;
        return json(200, { status: "ok" });
      }
      case "/note": tv.calendar.boxes[url.searchParams.get("n") - 1].note = body.toString(); return json(200, { status: "ok" });
      case "/clear": Object.assign(tv.calendar.boxes[url.searchParams.get("n") - 1], { kind: "surprise", picture: false }); return json(200, { status: "ok" });
      case "/consent": return page("google.html");
      case "/start": return json(200, { url: "https://accounts.google.com/o/oauth2/v2/auth?prova=1" });
      case "/status": return json(200, { picker: "https://photos.google.com/picker/prova" });
      case "/wall": return page("wall.html");
      case "/door": return page("door.html");
      case "/party": return json(tv.status, tv.status === 200 ? tv.party : { error: "key" });
      case "/photos":
        tv.uploads.push({ player: request.headers["x-fotofesta-player"], sender: request.headers["x-fotofesta-sender"], body });
        return json(tv.uploadStatus, tv.uploadBody);
      case "/photos/delete": return json(200, { status: "deleted" });
      case "/party/action":
        if (tv.busy > 0) { tv.busy--; return json(429, { error: "busy" }); }
        tv.actions.push(Object.fromEntries(new URLSearchParams(body.toString()))); return json(tv.actionStatus, { status: "ok" });
      case "/game/answer": return json(200, { status: "ok" });
      case "/party/host/login": return json(200, { token: "gettone" });
      case "/party/host":
        if (request.method === "GET") return json(200, tv.host);
        tv.commands.push(Object.fromEntries(new URLSearchParams(body.toString())));
        return json(tv.commandStatus, { status: "ok" });
      case "/party/host/photo":
        if (tv.photosDown) { tv.photoRequests++; return request.socket.destroy(); }
        tv.parallel++; tv.photoRequests++; tv.maxParallel = Math.max(tv.maxParallel, tv.parallel);
        return setTimeout(() => { tv.parallel--; jpeg(); }, 60);
      case "/party/album.zip":
        if (tv.albumBusy) return json(503, { error: "busy" });
        response.writeHead(200, { "Content-Type": "application/zip", "Content-Disposition": 'attachment; filename="FotoFesta.zip"' });
        if (request.method === "GET") tv.albums = (tv.albums || 0) + 1;
        return response.end(request.method === "HEAD" ? undefined : "zip");
      case "/recap": return page("recap.html");
      case "/party/recap.mp4":
        if (tv.recapStatus !== 200) return json(tv.recapStatus, { error: "x" });
        response.writeHead(200, { "Content-Type": "video/mp4", "Content-Disposition": 'attachment; filename="FotoFesta.mp4"' });
        if (request.method === "GET" && url.searchParams.get("dl") === "1") tv.films = (tv.films || 0) + 1;
        return response.end(request.method === "HEAD" ? undefined : "mp4");
      case "/souvenir": return page("souvenir.html");
      case "/party/souvenir.jpg":
        if (tv.souvenirStatus !== 200) return json(tv.souvenirStatus, { error: "x" });
        response.writeHead(200, Object.assign({ "Content-Type": "image/jpeg" }, url.searchParams.get("dl") === "1" ? { "Content-Disposition": 'attachment; filename="FotoFesta.jpg"' } : {}));
        return response.end(request.method === "HEAD" ? undefined : JPEG);
      case "/book": return page("book.html");
      case "/party/book.jpg":
        if (tv.bookStatus !== 200) return json(tv.bookStatus, { error: "x" });
        return jpeg();
      case "/party/book.pdf":
        if (tv.bookStatus !== 200) return json(tv.bookStatus, { error: "x" });
        response.writeHead(200, Object.assign({ "Content-Type": "application/pdf" }, url.searchParams.get("dl") === "1" ? { "Content-Disposition": 'attachment; filename="FotoFesta.pdf"' } : {}));
        return response.end(request.method === "HEAD" ? undefined : "%PDF-1.4");
      case "/wall/state": return json(tv.wallStatus, tv.wall);
      case "/wall/photo": return jpeg();
      case "/party/qr.svg": response.writeHead(200, { "Content-Type": "image/svg+xml" }); return response.end('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9"><path d="M0 0h9v9H0z"/></svg>');
      default: return json(404, { error: "not_found" });
    }
  });
});

const tests = [];
const test = (name, run, options = {}) => tests.push({ name, run, options });
function equal(actual, expected, what) {
  const a = JSON.stringify(actual), b = JSON.stringify(expected);
  if (a !== b) throw new Error((what || "valore") + ": atteso " + b + ", trovato " + a);
}
const until = async (check, what, timeout = 9000) => {
  const end = Date.now() + timeout;
  for (;;) {
    let value = null;
    try { value = await check(); } catch (e) {}
    if (value) return value;
    if (Date.now() > end) throw new Error("tempo scaduto: " + what);
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
};
const text = (page, id) => page.evaluate((id) => document.getElementById(id).textContent, id);
const visible = (page, id) => page.evaluate((id) => { const e = document.getElementById(id); return !!e && !!(e.offsetWidth || e.offsetHeight) && getComputedStyle(e).visibility !== "hidden"; }, id);
const pick = (page) => page.setInputFiles("#files", { name: "foto.jpg", mimeType: "image/jpeg", buffer: JPEG });
/** Passa a una sezione della pagina, come farebbe un dito. */
const tab = (page, name) => page.click("#tabs button[data-tab=" + name + "]");
const tabNow = (page) => page.evaluate(() => document.body.dataset.tab);
const login = async (page) => { await until(() => page.evaluate(() => !document.getElementById("host").hidden), "regia"); await tab(page, "festa"); await until(() => visible(page, "hostOpen"), "regia"); await page.click("#hostOpen"); await page.fill("#hostPin", "123456"); await page.click("#hostEnter"); await until(() => visible(page, "hostPanel"), "pannello"); };

test("festa finita: avviso, niente giochi, niente altre richieste", async (page, tv) => {
  await until(() => visible(page, "react"), "reazioni");
  tv.status = 401;
  await until(async () => (await text(page, "bannerText")).includes("non è più valido"), "avviso");
  equal(await visible(page, "react"), false, "reazioni");
  const before = tv.requests["/party"];
  await page.waitForTimeout(2500);
  equal(tv.requests["/party"], before, "richieste dopo la fine");
});

test("TV spenta: avviso, richieste più rare, poi riprende da sola", async (page, tv) => {
  await until(() => visible(page, "react"), "reazioni");
  tv.down = true;
  await until(async () => (await text(page, "bannerText")).includes("non risponde") && await visible(page, "banner"), "avviso", 12000);
  tv.down = false;
  await until(async () => !(await visible(page, "banner")), "avviso tolto", 9000);
});

test("tre minuti senza telefoni: la coda riparte da sola", async (page, tv) => {
  await until(() => visible(page, "pick"), "pulsante");
  tv.uploadStatus = 423;
  await pick(page);
  await until(() => tv.uploads.length === 1, "primo invio");
  await until(() => visible(page, "banner"), "avviso");
  tv.uploadStatus = 200;
  await until(() => tv.uploads.length === 2, "secondo invio senza toccare nulla", 12000);
  await until(async () => !(await visible(page, "banner")), "avviso tolto");
});

test("regia: Salvato solo se la TV ha salvato, il testo non si perde", async (page, tv) => {
  await login(page);
  await page.evaluate(() => { document.getElementById("setupBox").open = true; });
  tv.commandStatus = 400;
  await page.fill("#setupChapter", "La torta");
  await page.click("#setupChapterSave");
  await until(async () => (await text(page, "setupStatus")) === "Invio non riuscito", "errore");
  equal(await page.inputValue("#setupChapter"), "La torta", "campo");
  await page.fill("#hostAnnounce", "Si taglia la torta");
  await page.click("#hostAnnounceSend");
  await until(() => visible(page, "hostStatus"), "errore dell'annuncio");
  equal(await page.inputValue("#hostAnnounce"), "Si taglia la torta", "annuncio");
  tv.commandStatus = 200;
  await page.click("#setupChapterSave");
  await until(async () => (await text(page, "setupStatus")).startsWith("Salvato"), "salvato");
  equal(await page.inputValue("#setupChapter"), "", "campo svuotato");
});

test("regia: le righe da approvare restano ferme e le miniature arrivano una alla volta", async (page, tv) => {
  tv.host.pendingPhotos = Array.from({ length: 6 }, (_, i) => ({ id: "f" + i, sender: "Nonna $& Zoè dal nome lunghissimo" }));
  await login(page);
  await until(() => page.evaluate(() => document.querySelectorAll("#hostPending img[src^='blob:']").length === 6), "miniature");
  equal(tv.maxParallel, 1, "miniature insieme");
  equal(await page.evaluate(() => document.querySelector("#hostPending .text").textContent), "Foto di Nonna $& Zoè dal nome lunghissimo", "nome");
  await page.evaluate(() => { window.first = document.querySelector("#hostPending .item"); });
  await page.waitForTimeout(4500);
  equal(await page.evaluate(() => window.first === document.querySelector("#hostPending .item")), true, "riga ricreata");
  equal(tv.photoRequests, 6, "miniature riscaricate");
  const width = await page.evaluate(() => document.querySelector("#hostPending .text").getBoundingClientRect().width);
  if (width < 120) throw new Error("nome illeggibile: " + width + " px");
  await page.click("#hostPending .yes");
  await until(() => tv.commands.some((c) => c.command === "approve_photo" && c.id === "f0"), "approvazione");
}, { viewport: { width: 360, height: 740 } });

test("regia: una miniatura persa si richiede da sola", async (page, tv) => {
  tv.photosDown = true;
  tv.host.pendingPhotos = [{ id: "f1", sender: "Anna" }];
  await login(page);
  await until(() => tv.photoRequests > 0, "prima richiesta");
  tv.photosDown = false;
  await until(() => page.evaluate(() => !!document.querySelector("#hostPending img[src]")), "miniatura", 12000);
});

test("storico: la pagina dice che le foto restano solo quando è acceso", async (page, tv) => {
  await until(async () => (await text(page, "privacy")).includes("cancellate a fine festa"), "testo di base");
  tv.party.features.history = true;
  await until(async () => (await text(page, "privacy")).includes("conserva su quel dispositivo"), "avviso");
  tv.party.features.history = false;
  await until(async () => (await text(page, "privacy")).includes("cancellate a fine festa"), "testo di base di nuovo");
});

test("album: se la TV è occupata lo dice, altrimenti scarica", async (page, tv) => {
  tv.party.features.album = true;
  tv.albumBusy = true;
  await tab(page, "festa");
  await until(() => visible(page, "albumLink"), "pulsante");
  await page.click("#albumLink");
  await until(async () => (await text(page, "takeStatus")).includes("riprova tra un minuto"), "avviso");
  equal(tv.albums || 0, 0, "scaricamenti");
  tv.albumBusy = false;
  const download = page.waitForEvent("download");
  await page.click("#albumLink");
  equal((await download).suggestedFilename(), "FotoFesta.zip", "file");
  equal(await text(page, "takeStatus"), "", "avviso tolto");
});

test("video ricordo: il pulsante c'è solo quando il video è pronto", async (page, tv) => {
  tv.party.features.album = false;
  await until(() => visible(page, "react"), "reazioni");
  await tab(page, "festa");
  equal(await visible(page, "recapLink"), false, "prima");
  tv.party.recap = true;
  await until(() => visible(page, "recapLink"), "pulsante");
  await page.click("#recapLink");
  await until(() => visible(page, "film"), "pagina del video");
});

test("video ricordo: si scarica, avvisa se la TV è occupata e quando non c'è più", async (page, tv) => {
  equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, "larghezza");
  tv.recapStatus = 503;
  await page.click("#save");
  await until(async () => (await text(page, "status")).includes("riprova tra un minuto"), "occupata");
  tv.recapStatus = 200;
  const download = page.waitForEvent("download");
  await page.click("#save");
  equal((await download).suggestedFilename(), "FotoFesta.mp4", "file");
  equal(tv.films, 1, "scaricamenti");
  tv.recapStatus = 404;
  await page.click("#save");
  await until(async () => (await text(page, "status")).includes("non c’è più"), "tolto");
  equal(await visible(page, "save"), false, "pulsante");
}, { path: "/recap?k=chiave" });

test("ricordo della festa: pulsante, immagine, salvataggio e quando non c'è più", async (page, tv) => {
  tv.party.features.album = false;
  await until(() => visible(page, "react"), "reazioni");
  await tab(page, "festa");
  equal(await visible(page, "souvenirLink"), false, "prima");
  tv.party.souvenir = true;
  await until(() => visible(page, "souvenirLink"), "pulsante");
  // TV occupata: l'immagine arriva da sola appena si libera.
  tv.souvenirStatus = 503;
  await page.click("#souvenirLink");
  await until(() => visible(page, "save"), "pagina");
  tv.souvenirStatus = 200;
  await until(() => page.evaluate(() => { const i = document.getElementById("picture"); return !!i && i.complete && i.naturalWidth > 0; }), "immagine");
  equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, "larghezza");
  const download = page.waitForEvent("download");
  await page.click("#save");
  equal((await download).suggestedFilename(), "FotoFesta.jpg", "file");
  tv.souvenirStatus = 404;
  await page.click("#save");
  await until(async () => (await text(page, "status")).includes("non c’è più"), "tolto");
  equal(await visible(page, "picture"), false, "immagine tolta");
});

test("fotolibro: pulsante, copertina, PDF da salvare e quando non c'è più", async (page, tv) => {
  tv.party.features.album = false;
  await until(() => visible(page, "react"), "reazioni");
  await tab(page, "festa");
  equal(await visible(page, "bookLink"), false, "prima");
  tv.party.book = true;
  await until(() => visible(page, "bookLink"), "pulsante");
  // TV occupata: la copertina arriva da sola appena si libera.
  tv.bookStatus = 503;
  await page.click("#bookLink");
  await until(() => visible(page, "save"), "pagina");
  tv.bookStatus = 200;
  await until(() => page.evaluate(() => { const i = document.getElementById("picture"); return !!i && i.complete && i.naturalWidth > 0; }), "copertina");
  equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, "larghezza");
  equal(await page.getAttribute("#open", "href"), "/party/book.pdf?k=chiave", "apertura");
  const download = page.waitForEvent("download");
  await page.click("#save");
  equal((await download).suggestedFilename(), "FotoFesta.pdf", "file");
  tv.bookStatus = 404;
  await page.click("#save");
  await until(async () => (await text(page, "status")).includes("non c’è più"), "tolto");
  equal(await visible(page, "open"), false, "apertura tolta");
});

test("cabina: nessun nome, un ospite nuovo a ogni foto, errori visibili, regia chiusa", async (page, tv) => {
  tv.uploadBody = { status: "shown" };
  tv.party.party = { shots: { left: 0, limit: 1, disposable: false } };
  equal(await page.evaluate(() => Object.keys(localStorage).some((k) => k.startsWith("fotofesta.host."))), false, "gettone della regia");
  await page.waitForTimeout(1800);
  await pick(page); await until(() => tv.uploads.length === 1, "prima foto");
  await pick(page); await until(() => tv.uploads.length === 2, "seconda foto");
  equal(tv.uploads.map((u) => u.sender || null), [null, null], "nomi");
  equal(tv.uploads[0].player !== tv.uploads[1].player, true, "ospiti diversi");
  tv.uploadStatus = 507;
  await pick(page);
  await until(async () => (await text(page, "boothStatus")).includes("spazio"), "errore in cabina");
}, { path: "/?k=chiave&cabina=1", storage: { "fotofesta.sender": "Chi organizza", "fotofesta.host.chiave": "gettone" } });

test("quiz: la risposta data resta dopo aver ricaricato", async (page, tv) => {
  tv.party.game = { round: "r1", question: "Chi è?", choices: ["A", "B"], open: true, answer: null, poll: false, tally: null, points: 0 };
  await until(() => visible(page, "game"), "domanda");
  await page.click("#gameChoices button:nth-child(2)");
  await until(async () => (await text(page, "gameStatus")).includes("inviata"), "inviata");
  await page.reload();
  await until(() => page.evaluate(() => { const b = document.querySelectorAll("#gameChoices button")[1]; return b && b.classList.contains("mine") && b.disabled; }), "risposta ricordata");
});

test("disegni: Cancella arriva alla TV", async (page, tv) => {
  tv.party.play = { now: Date.now(), coins: 0, game: { round: "d1", kind: "draw_guess", you: true, input: "draw", secret: "gatto" } };
  await until(() => visible(page, "playDraw"), "foglio");
  await page.click("#drawClear");
  await until(() => tv.actions.some((a) => a.drawing === "7,0,0"), "foglio bianco");
});

test("caccia al QR: la TV occupata non fa perdere il codice", async (page, tv) => {
  await until(() => tv.actions.length >= 1, "primo tentativo");
  tv.actionStatus = 200;
  await until(async () => (await text(page, "treasureStatus")).includes("trovato"), "trovato");
}, { path: "/?k=chiave&t=codice", tv: { actionStatus: 503 } });

test("scaletta: dopo mezzanotte non è passata", async (page, tv) => {
  tv.party.setup = { name: "Festa", schedule: [{ time: "20:00", title: "Aperitivo" }, { time: "23:30", title: "Torta" }, { time: "01:00", title: "Balli" }] };
  await tab(page, "festa");
  await until(() => visible(page, "schedule"), "scaletta");
  equal(await page.evaluate(() => Array.from(document.querySelectorAll("#scheduleList li")).map((li) => li.className)), ["past", "", ""], "passati");
}, { clock: "2026-12-31T22:00:00" });

test("silent disco: se il telefono blocca l'audio lo dice", async (page, tv) => {
  await page.evaluate(() => { HTMLMediaElement.prototype.play = () => Promise.reject(Object.assign(new Error("x"), { name: "NotAllowedError" })); });
  tv.party.disco = { on: true, track: null, position: 0, playing: false };
  await tab(page, "festa");
  await until(() => visible(page, "discoToggle"), "disco");
  await page.click("#discoToggle");
  await until(async () => (await text(page, "discoStatus")).includes("attesa"), "attesa");
  tv.party.disco = { on: true, track: "t1", position: 0, playing: true };
  await until(async () => (await text(page, "discoStatus")).includes("Ascolta"), "tocca di nuovo");
});

test("parete: foto tolte, festa finita e ripresa", async (page, tv) => {
  tv.wall = { count: 1, title: "Festa", photos: [{ id: "p1", sender: "Anna" }], messages: [] };
  await until(() => page.evaluate(() => document.querySelectorAll(".photo.on").length === 1), "foto in mostra");
  tv.wall = { count: 0, title: "Festa", photos: [], messages: [] };
  await until(() => page.evaluate(() => document.querySelectorAll(".photo.on").length === 0 && !document.querySelector(".photo[src]")), "foto tolta");
  tv.wallStatus = 401;
  await until(async () => (await text(page, "emptyTitle")).includes("finita"), "festa finita");
  equal(await visible(page, "send"), false, "QR ancora visibile");
}, { path: "/wall?k=chiave" });

test("parete: script leggibile dai browser di molti anni fa", async () => {
  const html = fs.readFileSync(path.join(DIR, "wall.html"), "utf8");
  const script = html.slice(html.indexOf("<script>") + 8, html.lastIndexOf("</script>"));
  const modern = script.match(/=>|\bconst\b|\blet\b|\basync\b|\bfetch\(|`|\?\.|\bnew (Set|Map|URLSearchParams)\b/);
  if (modern) throw new Error("sintassi moderna: " + modern[0]);
}, { path: "/wall?k=chiave" });

/** Lingue diverse: stesse voci, stessi segnaposto (%s, %n…), e i plurali non lasciano buchi. */
async function sameTexts(page, name) {
  const problems = await page.evaluate(`(() => {
    const texts = ${name}, found = [];
    const marks = (value) => (String(value).match(/%[a-z0-9]/g) || []).sort().join(" ");
    for (const [code, own] of Object.entries(texts)) {
      for (const [key, model] of Object.entries(texts.it)) {
        const value = own[key];
        if (key === "one" || key === "many") { if (value === undefined && !own.before) found.push(code + "." + key + " manca"); continue; }
        if (typeof value !== typeof model || Array.isArray(value) !== Array.isArray(model)) { found.push(code + "." + key + " manca"); continue; }
        if (Array.isArray(model)) { if (value.length !== model.length) found.push(code + "." + key + " elenco diverso"); }
        else if (typeof model === "function") {
          for (const n of [0, 1, 2, 5, 12, 21, 22, 25]) {
            const text = value(n, 30);
            if (/%|undefined|NaN/.test(text) || !text.includes(String(n)) || (model.length > 1 && !text.includes("30"))) found.push(code + "." + key + "(" + n + "): " + text);
          }
        } else if (!value.trim() || marks(value) !== marks(model)) found.push(code + "." + key + ": " + value);
      }
      for (const key of Object.keys(own)) if (!(key in texts.it) && key !== "before") found.push(code + "." + key + " in più");
    }
    return found;
  })()`);
  if (problems.length) throw new Error(name + ": " + problems.join("; "));
}

/** Una foto grigia di [width] × [height], abbastanza grande da decorare. */
const greyPhoto = async (page, width, height) => Buffer.from(await page.evaluate(([width, height]) => {
  const canvas = document.createElement("canvas");
  canvas.width = width; canvas.height = height;
  const context = canvas.getContext("2d");
  context.fillStyle = "#808080";
  context.fillRect(0, 0, width, height);
  return canvas.toDataURL("image/png").split(",")[1];
}, [width, height]), "base64");
/** Misure e colori ([x, y] da 0 a 1) del JPEG arrivato alla TV. */
const colors = (page, body, points) => page.evaluate(async ([data, points]) => {
  const image = new Image();
  image.src = "data:image/jpeg;base64," + data;
  await image.decode();
  const canvas = document.createElement("canvas");
  canvas.width = image.naturalWidth; canvas.height = image.naturalHeight;
  const context = canvas.getContext("2d");
  context.drawImage(image, 0, 0);
  return { width: canvas.width, height: canvas.height, at: points.map(([x, y]) => Array.from(context.getImageData(Math.floor(x * (canvas.width - 1)), Math.floor(y * (canvas.height - 1)), 1, 1).data.slice(0, 3))) };
}, [body.toString("base64"), points]);
const near = (color, wanted, what) => { if (color.some((value, i) => Math.abs(value - wanted[i]) > 24)) throw new Error(what + ": atteso circa " + wanted + ", trovato " + color); };
const decorate = async (page, width, height) => {
  await page.setInputFiles("#decorFile", { name: "io.png", mimeType: "image/png", buffer: await greyPhoto(page, width, height) });
  await until(() => visible(page, "editor"), "editor");
};

test("adesivi e cornice: arrivano alla TV dentro la foto, dove li si è messi", async (page, tv) => {
  tv.party.setup = { name: "Giulia & Marco $& <b>" };
  await until(async () => (await text(page, "eventName")) !== "", "nome della festa");
  await decorate(page, 1600, 1200);
  equal(await page.evaluate(() => document.activeElement.id), "editorClose", "fuoco");
  equal(await page.isDisabled("#editorTurn"), true, "attrezzi senza adesivi");
  // Il cilindro, trascinato in alto a sinistra.
  await page.click("#stickerTray button:nth-child(1)");
  const box = await page.locator("#editorCanvas").boundingBox();
  await page.mouse.move(box.x + box.width * 0.5, box.y + box.height * 0.4);
  await page.mouse.down();
  await page.mouse.move(box.x + box.width * 0.35, box.y + box.height * 0.3, { steps: 4 });
  await page.mouse.move(box.x + box.width * 0.25, box.y + box.height * 0.25, { steps: 4 });
  await page.mouse.up();
  await page.click("#editorLarger");
  await page.click("#stickerTray button:nth-child(6)");
  await page.fill("#editorText", "Viva gli sposi, che festa!");
  await page.click("#editorAddBalloon");
  await page.fill("#editorText", "Che ridere");
  await page.click("#editorFrames button:nth-of-type(2)");
  if (process.env.SHOTS) await page.screenshot({ path: process.env.SHOTS + "/adesivi.png" });
  await page.click("#editorSend");
  await until(() => tv.uploads.length === 1, "invio");
  equal(await visible(page, "editor"), false, "editor chiuso");
  if (process.env.SHOTS) fs.writeFileSync(process.env.SHOTS + "/adesivi-tv.jpg", tv.uploads[0].body);
  const sent = await colors(page, tv.uploads[0].body, [[0.19, 0.2], [0.9, 0.5], [0.005, 0.5]]);
  if (sent.width > 1440 || sent.height > 1080 || sent.height < 1000) throw new Error("misure: " + sent.width + " × " + sent.height);
  near(sent.at[0], [31, 35, 43], "cilindro");
  near(sent.at[1], [128, 128, 128], "foto libera");
  near(sent.at[2], [148, 182, 254], "cornice, tra l'azzurro e il lilla");
  await until(async () => (await page.evaluate(() => document.querySelector("#list .state").textContent)).includes("TV"), "conferma");
});

test("adesivi: senza nulla la foto resta com'è, chiudendo non parte, Annulla e tastiera funzionano", async (page, tv) => {
  await decorate(page, 900, 1600);
  await page.click("#stickerTray button:nth-child(4)");
  await page.keyboard.press("Escape");
  equal(await visible(page, "editor"), false, "chiuso con Esc");
  await decorate(page, 900, 1600);
  equal(await page.evaluate(() => editor.items.length), 0, "adesivi della foto prima");
  await page.click("#stickerTray button:nth-child(4)");
  await page.focus("#editorCanvas");
  for (const key of ["ArrowLeft", "ArrowUp", "+", "r"]) await page.keyboard.press(key);
  const item = await page.evaluate(() => ({ x: editor.items[0].x, y: editor.items[0].y, turned: editor.items[0].angle > 0, larger: editor.items[0].size > 0.36 }));
  equal([Math.round(item.x * 100), Math.round(item.y * 100), item.turned, item.larger], [48, 38, true, true], "tastiera");
  await page.keyboard.press("Delete");
  equal(await page.evaluate(() => editor.items.length), 0, "tolto");
  await page.click("#editorSend");
  await until(() => tv.uploads.length === 1, "invio");
  const sent = await colors(page, tv.uploads[0].body, [[0.5, 0.4], [0.01, 0.01]]);
  near(sent.at[0], [128, 128, 128], "centro");
  near(sent.at[1], [128, 128, 128], "angolo");
}, { viewport: { width: 340, height: 640 } });

test("adesivi: due dita ingrandiscono e girano, un telefono in pausa non apre l'editor", async (page, tv) => {
  await decorate(page, 1200, 900);
  await page.click("#stickerTray button:nth-child(12)");
  await page.evaluate(() => {
    const canvas = document.getElementById("editorCanvas"), box = canvas.getBoundingClientRect();
    const fire = (type, id, x, y) => canvas.dispatchEvent(new PointerEvent(type, { pointerId: id, clientX: box.left + box.width * x, clientY: box.top + box.height * y, bubbles: true, cancelable: true }));
    fire("pointerdown", 11, 0.5, 0.4);
    fire("pointerdown", 12, 0.6, 0.4);
    fire("pointermove", 12, 0.5, 0.7);
    fire("pointerup", 12, 0.5, 0.7);
    fire("pointerup", 11, 0.5, 0.4);
  });
  const item = await page.evaluate(() => editor.items[0]);
  if (!(item.size > 0.5) || Math.abs(item.angle - Math.PI / 2) > 0.05) throw new Error("dopo le due dita: " + JSON.stringify(item));
  await page.click("#editorClose");
  tv.party.party = { quiet: 90 };
  await until(() => page.isDisabled("#decorFile"), "pulsante spento");
});

test("festa a tema: colori, adesivi e cornice; il colore di chi organizza passa davanti", async (page, tv) => {
  const accent = () => page.evaluate(() => ["--tint", "--tone-2", "--tone-3"].map((name) => getComputedStyle(document.documentElement).getPropertyValue(name).trim()));
  const plain = await accent();
  tv.party.theme = { key: "christmas", colors: ["#ff7f6e", "#ffd76a", "#58c98a"] };
  await until(async () => (await accent())[0] === "#ff7f6e", "colori del tema");
  equal((await accent()).slice(1), ["#ffd76a", "#58c98a"], "altri colori");
  if (process.env.SHOTS) await page.screenshot({ path: process.env.SHOTS + "/tema-pagina.png" });
  await decorate(page, 1600, 1200);
  equal(await page.isVisible("#editorFrames button:nth-of-type(3)"), true, "cornice a tema");
  equal(await page.evaluate(() => Array.from(document.querySelectorAll("#stickerTray button")).slice(0, 3).map((b) => b.getAttribute("aria-label"))), ["Cappello di Babbo Natale", "Corna di renna", "🎄"], "adesivi del tema davanti");
  await page.click("#stickerTray button:nth-child(1)");
  await page.click("#editorFrames button:nth-of-type(3)");
  if (process.env.SHOTS) await page.screenshot({ path: process.env.SHOTS + "/tema-editor.png" });
  // Il tema cambia mentre si decora: la foto resta con la cornice che si vede.
  tv.party.theme = null;
  await until(async () => (await accent())[0] === plain[0], "colori di prima");
  await page.click("#editorSend");
  await until(() => tv.uploads.length === 1, "invio");
  if (process.env.SHOTS) fs.writeFileSync(process.env.SHOTS + "/tema-tv.jpg", tv.uploads[0].body);
  const sent = await colors(page, tv.uploads[0].body, [[0.004, 0.2], [0.5, 0.15]]);
  if (sent.at[0][0] < 200 || sent.at[0][1] < 100) throw new Error("cornice a tema assente: " + sent.at[0]);
  near(sent.at[1], [128, 128, 128], "foto libera");
  await decorate(page, 1600, 1200);
  equal(await page.isVisible("#editorFrames button:nth-of-type(3)"), false, "senza tema niente cornice a tema");
  equal(await page.evaluate(() => document.querySelector("#stickerTray button").getAttribute("aria-label")), await page.evaluate(() => T.stickers[0]), "adesivi di sempre");
  await page.click("#editorClose");
  // Un tema sconosciuto o con colori strani non cambia niente; il colore scelto dalla regia vince.
  tv.party.theme = { key: "constructor", colors: ["red;}", "#ffd76a", "#58c98a"] };
  tv.party.setup = { name: "Anna", accent: "#00ccff" };
  await until(async () => (await accent())[0] === "#00ccff", "colore della regia");
  equal((await accent()).slice(1), plain.slice(1), "tema sconosciuto");
  tv.party.theme = { key: "halloween", colors: ["#ff9638", "#b98cf5", "#86d66a"] };
  await until(async () => (await accent())[1] === "#b98cf5", "tema con colore della regia");
  equal((await accent())[0], "#00ccff", "la regia passa davanti");
});

/** Una schermata alla volta, fino in fondo alla pagina. */
async function throughPage(page, look) {
  const start = await page.evaluate(() => window.scrollY);
  for (let at = 0; ; ) {
    const end = await page.evaluate((y) => { window.scrollTo(0, y); return new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(() => done(window.scrollY + innerHeight >= document.documentElement.scrollHeight - 1)))); }, at);
    await look();
    if (end) break;
    at += await page.evaluate(() => Math.max(200, innerHeight - 170));
  }
  await page.evaluate((y) => window.scrollTo(0, y), start);
}

/**
 * Le scritte staccano da quello che hanno davvero dietro, foto e sfumature comprese: almeno 4,5 a 1, 3 a 1 se sono
 * grandi. Si fotografa la pagina senza le scritte e si guarda il punto peggiore. Restano fuori quelle spente.
 */
async function legible(page, where) {
  await page.evaluate(() => {
    window.seen = new Set(); window.pale = [];
    document.head.insertAdjacentHTML("beforeend", "<style id='senza'>*, *::before, *::after { transition: none !important; animation: none !important; } .senza * { color: transparent !important; -webkit-text-fill-color: transparent !important; text-shadow: none !important; } .senza svg, .senza #confetti { visibility: hidden !important; }</style>");
  });
  await throughPage(page, async () => {
    const some = await page.evaluate(() => {
      const parse = (color) => { const n = (color.match(/[\d.]+/g) || []).map(Number); return [n[0], n[1], n[2], n.length > 3 ? n[3] : 1]; };
      window.texts = [];
      for (const element of document.querySelectorAll("body *")) {
        if (seen.has(element) || !element.offsetWidth || !element.checkVisibility() || element.closest("script, style, canvas, [hidden]")) continue;
        const nodes = Array.from(element.childNodes).filter((node) => node.nodeType === 3 && /[\p{L}\p{N}]/u.test(node.textContent));
        const style = getComputedStyle(element);
        if (!nodes.length || style.visibility === "hidden") continue;
        let faded = false;
        for (let up = element; up; up = up.parentElement) if (Number(getComputedStyle(up).opacity) < 1) faded = true;
        if (faded) continue;
        const points = [];
        let covered = false;
        for (const node of nodes) {
          const range = document.createRange();
          range.selectNodeContents(node);
          for (const box of range.getClientRects()) for (const x of [0.02, 0.2, 0.4, 0.6, 0.8, 0.98]) for (const y of [0.25, 0.5, 0.75]) {
            const at = [box.left + box.width * x, box.top + box.height * y];
            const top = at[0] >= 0 && at[1] >= 0 && at[0] < innerWidth && at[1] < innerHeight && document.elementFromPoint(at[0], at[1]);
            if (top && (top === element || element.contains(top) || top.contains(element))) points.push(at); else covered = true;
          }
        }
        if (covered || !points.length) continue;
        seen.add(element);
        const size = parseFloat(style.fontSize);
        texts.push({ element, was: element.className + style.color, name: (element.id || element.className || element.tagName) + " «" + element.textContent.trim().slice(0, 30) + "»", color: parse(style.color), points, least: size >= 24 || (size >= 18.6 && Number(style.fontWeight) >= 700) ? 3 : 4.5 });
      }
      if (texts.length) document.documentElement.classList.add("senza");
      return texts.length;
    });
    if (!some) return;
    const picture = "data:image/png;base64," + (await page.screenshot({ animations: "disabled" })).toString("base64");
    await page.evaluate(async (picture) => {
      document.documentElement.classList.remove("senza");
      const image = new Image();
      image.src = picture;
      await image.decode();
      const canvas = document.createElement("canvas"), scale = image.naturalWidth / innerWidth;
      canvas.width = image.naturalWidth; canvas.height = image.naturalHeight;
      const context = canvas.getContext("2d", { willReadFrequently: true });
      context.drawImage(image, 0, 0);
      const data = context.getImageData(0, 0, canvas.width, canvas.height).data;
      const light = (c) => [0.2126, 0.7152, 0.0722].reduce((sum, part, i) => { const v = c[i] / 255; return sum + part * (v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)); }, 0);
      for (const one of texts) {
        // La pagina intanto vive: se la TV ha appena cambiato questo pezzo si guarda al giro dopo.
        if (one.element.className + getComputedStyle(one.element).color !== one.was) { seen.delete(one.element); continue; }
        let worst = 99;
        for (const [x, y] of one.points) {
          const i = (Math.floor(y * scale) * canvas.width + Math.floor(x * scale)) * 4, back = [data[i], data[i + 1], data[i + 2]];
          const a = light([0, 1, 2].map((k) => one.color[k] * one.color[3] + back[k] * (1 - one.color[3]))), b = light(back);
          worst = Math.min(worst, (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05));
        }
        if (worst < one.least) pale.push(one.name + " " + worst.toFixed(2));
      }
    }, picture);
  });
  const pale = await page.evaluate(() => { document.getElementById("senza").remove(); return window.pale; });
  if (pale.length) throw new Error(where + ": poco leggibili: " + pale.join("; "));
}

/** Niente si tocca né si copre: scritte, pulsanti, campi, foto e disegni stanno ognuno al suo posto, dentro lo schermo e dentro il proprio pulsante. */
async function tidy(page, where) {
  const wrong = await page.evaluate(() => {
    const found = [], parts = [];
    const name = (e) => (e.id ? "#" + e.id : e.tagName.toLowerCase() + (typeof e.className === "string" && e.className ? "." + e.className.split(" ")[0] : "")) + (e.textContent.trim() ? " «" + e.textContent.trim().slice(0, 24) + "»" : "");
    const wide = document.documentElement.scrollWidth - document.documentElement.clientWidth;
    if (wide > 0) found.push("la pagina esce di " + wide + " punti");
    const whole = "button, input, textarea, img, canvas, video, svg, .hang i, .pick, .button, .quick label, .box, .announce, #nameBox, #signBox, #list, .clock, .secret, #playList, .drawn, .card90, .choices, .no-game, #treasureStatus, #banner, .panel";
    const scope = document.querySelector("#editor:not([hidden]), .sheet:not([hidden])") || document.body;
    for (const element of scope.querySelectorAll("*")) {
      if (!element.checkVisibility() || element.closest("script, style, [hidden], #lights, #confetti") || element.parentElement.closest("svg")) continue;
      const style = getComputedStyle(element), fixed = !!element.closest("#tabs");
      if (style.visibility === "hidden" || Number(style.opacity) < 0.1) continue;
      // Quello che scorre in un riquadro suo conta solo per la parte che si vede.
      const frame = element.closest(".editor-body") && element.closest(".editor-body").getBoundingClientRect();
      const add = (box, kind) => { if (frame) { const top = Math.max(box.top, frame.top), bottom = Math.min(box.bottom, frame.bottom); box = { left: box.left, right: box.right, width: box.width, top, bottom, height: bottom - top }; } if (box.width > 1 && box.height > 1) parts.push({ element, kind, fixed, left: box.left, right: box.right, top: box.top + scrollY, bottom: box.bottom + scrollY }); };
      if (element.matches(whole)) add(element.getBoundingClientRect(), "whole");
      for (const node of element.childNodes) {
        if (node.nodeType !== 3 || !node.textContent.trim()) continue;
        const range = document.createRange();
        range.selectNodeContents(node);
        // Fra una riga e l'altra il carattere occupa più della riga: conta la parte scritta.
        for (const box of range.getClientRects()) { const cut = box.height * 0.16; add({ left: box.left, right: box.right, top: box.top + cut, bottom: box.bottom - cut, width: box.width, height: box.height - 2 * cut }, "text"); }
        // Tagliate con i puntini si può solo dove è previsto: nomi dei file e simili.
        if (style.overflowX !== "visible" && element.scrollWidth > element.clientWidth + 1 && !element.matches("textarea, input, #list *, .item .text")) found.push(name(element) + " è tagliato");
      }
    }
    const width = document.documentElement.clientWidth;
    for (const one of parts) {
      const row = one.element.closest("#stickerTray, #editorFrames, .tray");
      if (!row && (one.left < -0.5 || one.right > width + 0.5)) found.push(name(one.element) + " esce dallo schermo");
      const home = one.kind === "text" && one.element.closest("button, .pick, .button, .quick label, .card90 i");
      if (home) { const box = home.getBoundingClientRect(); if (one.left < box.left - 0.5 || one.right > box.right + 0.5 || one.top < box.top + scrollY - 0.5 || one.bottom > box.bottom + scrollY + 0.5) found.push(name(home) + ": la scritta esce dal pulsante"); }
    }
    for (let i = 0; i < parts.length; i++) for (let j = i + 1; j < parts.length; j++) {
      const a = parts[i], b = parts[j];
      if (a.fixed !== b.fixed || a.element === b.element || a.element.contains(b.element) || b.element.contains(a.element)) continue;
      const across = Math.min(a.right, b.right) - Math.max(a.left, b.left), down = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
      if (across > 0.5 && down > 0.5) found.push(name(a.element) + " e " + name(b.element) + " si sovrappongono di " + across.toFixed(0) + "×" + down.toFixed(0));
    }
    const main = document.querySelector("main"), tabs = document.getElementById("tabs");
    if (main && scope === document.body) {
      const low = parts.filter((one) => !one.fixed), first = Math.min(...low.map((one) => one.top)), last = Math.max(...low.map((one) => one.bottom));
      if (tabs && tabs.offsetWidth) {
        // In fondo alla pagina la barra di Android sta sotto all'ultima cosa; in cima quella di iPhone sta sopra alla prima.
        const before = scrollY;
        window.scrollTo(0, 1e6);
        const bar = tabs.getBoundingClientRect();
        if (document.documentElement.dataset.os === "android" && last > bar.top + scrollY + 0.5) found.push("la barra in basso copre l'ultima riga");
        window.scrollTo(0, 0);
        if (document.documentElement.dataset.os === "ios" && first < tabs.getBoundingClientRect().bottom) found.push("il selettore copre la prima riga");
        window.scrollTo(0, before);
      }
    }
    return Array.from(new Set(found));
  });
  if (wrong.length) throw new Error(where + ": " + wrong.slice(0, 12).join("; "));
}

const shot = async (page, name) => {
  await tidy(page, name);
  await legible(page, name);
  if (process.env.SHOTS) await page.screenshot({ path: process.env.SHOTS + "/" + name + ".png" });
};

/** Tutto quello che la pagina sa mostrare, insieme: niente deve accavallarsi neanche così. */
function fullParty(tv) {
  Object.assign(tv.party.features, { arrivals: true, album: true });
  Object.assign(tv.party, { recap: true, souvenir: true, book: true });
  tv.party.party = { announcement: { text: "Fra dieci minuti la torta!" }, shots: { left: 12, limit: 24, disposable: false } };
  tv.party.phoneWall = { phase: "joining", slot: null };
  tv.party.disco = { on: true, track: null, position: 0, playing: false };
  tv.party.setup = { name: "Sara compie 40 anni", schedule: [{ time: "20:00", title: "Aperitivo" }, { time: "23:30", title: "Torta" }] };
  tv.party.play = { now: Date.now(), coins: 3, game: { round: "p1", kind: "likely", prompt: "Votate", open: true, voting: true, revealed: false, input: "choice", you: false, secret: "Chi perde sempre le chiavi?", choices: ["Giulia", "Marco", "Sara"], voted: "Marco" },
    bingo: { cells: ["Qualcuno balla scalzo", "Un brindisi in tre", "Qualcuno chiede la password del Wi-Fi", "Un selfie in cinque", "Una mossa di ballo degli anni Ottanta", "Un abbraccio", "Una foto mossa", "Il bis di torta", "Un coro"], marks: [true].concat(Array(8).fill(false)), line: false, full: false, finished: false },
    teams: { names: ["Dalla parte della sposa", "Dalla parte dello sposo"], points: [3, 5], mine: 1, finished: false },
    tombola: { cards: [[4, 0, 21, 0, 40, 0, 63, 0, 85, 0, 12, 0, 33, 45, 0, 0, 71, 88, 9, 0, 27, 38, 0, 56, 69, 0, 0]], drawn: [21, 63], wins: [], won: [], finished: false, choose: true, next: "ambo", count: 1, call: "'A figliola", meaning: "La ragazza nuda" } };
}
const shownNow = (page, id) => until(() => page.evaluate((id) => !document.getElementById(id).hidden, id), id);
const PARTY_PARTS = ["arrive", "phoneWall", "disco", "announcement", "tombolaCount", "team", "bingo", "schedule", "takeHome"];

// Un giro completo per ogni telefono: con il colore di chi organizza, che può essere qualsiasi, e con quello di sempre.
for (const [phone, os] of [["iphone", "ios"], ["android", "android"]]) {
  test("aspetto del telefono: " + phone + ", tutto si legge con ogni colore della festa", async (page, tv) => {
    equal(await page.evaluate(() => document.documentElement.dataset.os), os, "sistema");
    await page.fill("#sender", "Sara");
    await pick(page);
    await until(() => tv.uploads.length === 1, "foto");
    // Il caso peggiore: una foto tutta bianca dietro alle scritte.
    if (os === "ios") await until(() => page.evaluate(() => document.getElementById("scene").style.backgroundImage.startsWith("url")), "la foto mandata fa da sfondo");
    fullParty(tv);
    tv.host.pendingPhotos = [{ id: "f1", sender: "Marco" }];
    tv.host.songs = [{ id: "s1", text: "Bella ciao", sender: "Marco" }];
    await login(page);
    for (const id of PARTY_PARTS.concat("hostSongs", "hostPending")) await shownNow(page, id);
    await until(() => page.evaluate(() => !!document.querySelector("#playChoices .mine")), "risposta scelta");
    await page.evaluate(() => { for (const id of ["setupBox", "signBox"]) document.getElementById(id).open = true; document.getElementById("banner").style.display = "block"; document.getElementById("bannerText").textContent = "La TV non risponde"; document.getElementById("arriveStatus").textContent = "Fatto!"; document.getElementById("signOn").checked = true; });
    for (const accent of [undefined, "#ffc145", "#ff4f9a", "#1b1464", "#f4f4f4", "#101010", "#4cd787"]) {
      tv.party.setup = Object.assign({}, tv.party.setup, { accent });
      await until(() => page.evaluate((wanted) => document.documentElement.style.getPropertyValue("--tint") === wanted, accent || ""), "colore " + accent);
      for (const name of ["foto", "gioca", "festa"]) {
        await tab(page, name);
        await legible(page, name + ", colore " + (accent || "di sempre"));
        if (process.env.SHOTS && (!accent || accent === "#ff4f9a")) await page.screenshot({ path: process.env.SHOTS + "/aspetto-" + phone + "-" + name + (accent ? "-rosa" : "") + ".png" });
      }
    }
  }, { phone, path: "/?k=chiave&arrivo=1", viewport: { width: 360, height: 740 } });

  // Dal telefono più stretto al tablet, con il testo normale e grande, in tutte le lingue.
  for (const locale of ["it-IT", "en-US", "fr-FR", "es-ES", "de-DE", "pt-BR", "ro-RO", "pl-PL", "uk-UA", "zh-CN"]) {
    test("impaginazione: " + phone + " " + locale.slice(0, 2) + ", niente si sovrappone", async (page, tv) => {
      await pick(page);
      await until(() => tv.uploads.length === 1, "foto");
      const wrong = [];
      for (const full of [false, true]) {
        if (full) {
          fullParty(tv);
          tv.host.pendingPhotos = [{ id: "f1", sender: "Marco" }];
          await login(page);
          for (const id of PARTY_PARTS) await shownNow(page, id);
          await page.evaluate(() => { for (const id of ["setupBox", "signBox"]) document.getElementById(id).open = true; });
        }
        for (const [width, height] of [[320, 568], [360, 740], [393, 720], [430, 932], [768, 1024], [740, 360]]) {
          await page.setViewportSize({ width, height });
          for (const size of ["100%", "130%"]) {
            await page.evaluate((size) => { document.documentElement.style.fontSize = size; }, size);
            for (const name of ["foto", "gioca", "festa"]) {
              await tab(page, name);
              await tidy(page, [name, full ? "festa piena" : "festa vuota", width, size].join(", ")).catch((error) => wrong.push(error.message));
              if (process.env.SHOTS && size === "130%" && width === 320) await page.screenshot({ path: process.env.SHOTS + "/stretto-" + phone + "-" + locale.slice(0, 2) + "-" + name + (full ? "-piena" : "") + ".png", fullPage: true });
            }
          }
        }
      }
      if (wrong.length) throw new Error(wrong.length + " impaginazioni sbagliate: " + wrong.slice(0, 6).join("\n        "));
    }, { phone, locale, path: "/?k=chiave&arrivo=1" });
  }
}

test("sezioni: un gioco porta in Gioca, ma non chi scrive né chi conduce", async (page, tv) => {
  await until(() => visible(page, "react"), "Foto");
  await tab(page, "gioca");
  equal(await visible(page, "playEmpty"), true, "nessun gioco");
  await tab(page, "foto");
  const game = (round) => ({ now: Date.now(), coins: 0, game: { round, kind: "likely", prompt: "Votate", open: true, voting: true, revealed: false, input: "choice", you: false, secret: "Chi?", choices: ["Giulia", "Marco"] } });
  tv.party.play = game("a");
  await until(async () => await tabNow(page) === "gioca", "passaggio a Gioca");
  equal([await visible(page, "play"), await visible(page, "playEmpty")], [true, false], "gioco");
  // Chi torna alle foto ci resta, anche se il gioco va avanti.
  await tab(page, "foto");
  tv.party.play = game("b");
  await page.waitForTimeout(2600);
  equal(await tabNow(page), "foto", "si resta dove si è scelto");
  tv.party.play = null;
  await until(() => page.evaluate(() => document.getElementById("play").hidden), "gioco finito");
  // Chi sta scrivendo una dedica non perde la tastiera: ci va appena ha finito.
  await page.click("#quickMessage");
  equal([await tabNow(page), await page.evaluate(() => document.activeElement.id)], ["festa", "messageText"], "dedica");
  tv.party.play = game("c");
  for (let i = 0; i < 6; i++) { await page.type("#messageText", "ciao "); await page.waitForTimeout(500); }
  equal(await tabNow(page), "festa", "mentre scrive");
  equal(await page.evaluate(() => document.querySelector("#tabs [data-tab=gioca]").classList.contains("news")), true, "puntino");
  await until(async () => await tabNow(page) === "gioca", "dopo aver scritto");
  equal(await page.inputValue("#messageText"), "ciao ".repeat(6), "la dedica resta");
  await page.reload();
  await until(() => visible(page, "play"), "dopo aver ricaricato si resta in Gioca");
  // Chi conduce tiene i comandi sotto le dita.
  tv.party.play = null;
  await login(page);
  await until(() => page.evaluate(() => document.getElementById("play").hidden), "gioco finito");
  tv.party.play = game("d");
  await until(() => page.evaluate(() => document.querySelector("#tabs [data-tab=gioca]").classList.contains("news")), "puntino per la regia");
  equal(await tabNow(page), "festa", "la regia non si sposta");
});

for (const [phone, own] of [["iphone", "document.getElementById('scene').style.backgroundImage"], ["android", "document.querySelector('#hang i').style.getPropertyValue('--photo')"]]) {
  test("le foto di questo telefono vestono la pagina: " + phone, async (page, tv) => {
    equal(await page.evaluate(own), "", "all'inizio quelle di sempre");
    await pick(page);
    await until(async () => (await page.evaluate(own)).startsWith("url("), "foto mandata");
    await page.reload();
    await until(() => visible(page, "react"), "di nuovo");
    equal((await page.evaluate(own)).startsWith("url("), true, "dopo aver ricaricato");
    await page.click("#list button");
    await page.click("#list button");
    await until(async () => (await page.evaluate(own)) === "", "tolta dalla TV, tolta anche da qui");
  }, { phone, storage: { "fotofesta.own.altra": "[]" }, tv: { party: Object.assign(freshTv().party, { features: { reactions: true, messages: true, songs: true, delete: true } }) } });
}

test("aspetto del telefono: ogni pagina ha lo stesso stile di base", async () => {
  const model = fs.readFileSync(path.join(DIR, "..", "..", "guest-style", "system.html"), "utf8");
  for (const file of ["index", "calendar", "google", "book", "recap", "souvenir", "door"]) if (!fs.readFileSync(path.join(DIR, file + ".html"), "utf8").includes(model)) throw new Error(file + ".html: lancia scripts/guest_style.py");
});

for (const [locale, phone] of [["it-IT", "iphone"], ["de-DE", "android"], ["fr-FR", "iphone"], ["es-ES", "android"]]) {
  test("consenso di Google: le tre facce della pagina in " + locale.slice(0, 2), async (page) => {
    const root = page.url().split("/?")[0];
    for (const [face, id] of [["", "go"], ["#done", "pick"], ["#cancelled", "cancelledText"]]) {
      await page.goto("about:blank");
      await page.goto(root + "/consent?k=chiave" + face);
      await until(() => visible(page, id), id);
      for (const size of ["130%", "100%"]) { await page.evaluate((size) => { document.documentElement.style.fontSize = size; }, size); await tidy(page, "consenso " + face + " " + size); }
      await shot(page, "consenso-" + phone + "-" + id);
    }
  }, { phone, locale, viewport: { width: 330, height: 640 } });
}

const buttons = (page, id) => page.evaluate((id) => Array.from(document.querySelectorAll("#" + id + " button")).map((b) => b.textContent), id);

test("didascalia vincente: si scrive, si vota, si vede chi ha vinto", async (page, tv) => {
  const game = { round: "d1", kind: "caption", prompt: "Che cosa succede?", open: true, voting: false, revealed: false, input: "text" };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(() => visible(page, "playText"), "campo");
  equal(await page.evaluate(() => document.getElementById("playTextInput").maxLength), 80, "lunghezza");
  await page.fill("#playTextInput", "Chi ha preso l'ultima fetta?");
  await page.click("#playTextSend");
  await until(() => tv.actions.some((a) => a.type === "play" && a.round === "d1" && a.text === "Chi ha preso l'ultima fetta?"), "battuta");
  game.previous = "Chi ha preso l'ultima fetta?";
  await until(async () => (await text(page, "playSecret")) === game.previous, "la propria battuta");
  Object.assign(game, { voting: true, input: "choice", options: [{ id: "e1", text: "Boh $& <i>" }, { id: "e2", text: "Eccomi" }] });
  await until(async () => (await buttons(page, "playChoices")).length === 2, "scelte");
  equal(await buttons(page, "playChoices"), ["Boh $& <i>", "Eccomi"], "battute");
  equal(await visible(page, "playText"), false, "campo durante il voto");
  await page.click("#playChoices button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "e2"), "voto");
  game.voted = "e2";
  await until(() => page.evaluate(() => document.querySelector("#playChoices button:nth-child(2)").classList.contains("mine")), "voto segnato");
  await shot(page, "didascalia");
  Object.assign(game, { voting: false, open: false, revealed: true, input: "none", winner: "Marco $&", answer: "Eccomi" });
  await until(async () => (await text(page, "playInfo")).includes("Marco $&") && (await text(page, "playSecret")) === "Eccomi", "vincitore");
});

test("due verità e una bugia: chi racconta e chi indovina", async (page, tv) => {
  const game = { round: "v1", kind: "truths", prompt: "Quale è falsa?", open: true, voting: false, revealed: false, input: "truths", you: true, special: "Io" };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(() => visible(page, "playTruths"), "modulo");
  await page.fill("#playTruths .truth:nth-child(1) input[type=text]", "Ho nuotato con i delfini");
  await page.fill("#playTruths .truth:nth-child(2) input[type=text]", "Parlo sei lingue");
  await page.click("#playTruthsSend");
  equal(await text(page, "playStatus"), await page.evaluate("T.truthsNeed"), "avviso");
  await page.fill("#playTruths .truth:nth-child(3) input[type=text]", "Sono nata in treno");
  await page.check("#playTruths .truth:nth-child(2) input[type=radio]");
  await page.waitForTimeout(1800);
  equal(await page.inputValue("#playTruths .truth:nth-child(3) input[type=text]"), "Sono nata in treno", "testo dopo un giro");
  await shot(page, "verita");
  await page.click("#playTruthsSend");
  const sent = await until(() => tv.actions.find((a) => a.command === "truths"), "frasi");
  equal([sent.s1, sent.s2, sent.s3, sent.lie], ["Ho nuotato con i delfini", "Parlo sei lingue", "Sono nata in treno", "2"], "frasi");
  Object.assign(game, { round: "v2", you: false, special: "Sara", voting: true, input: "choice", options: [{ id: "0", text: "A" }, { id: "1", text: "B" }, { id: "2", text: "C" }] });
  await until(async () => (await buttons(page, "playChoices")).length === 3, "tre frasi");
  await page.click("#playChoices button:nth-child(1)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "0" && a.round === "v2"), "voto");
  Object.assign(game, { revealed: true, open: false, voting: false, input: "none", answer: "A", right: true });
  await until(async () => (await text(page, "playSecret")) === "A" && (await text(page, "playInfo")) === await page.evaluate("T.truthsRight"), "risultato");
});

test("patata bollente: arriva, si passa, scoppia", async (page, tv) => {
  const game = { round: "p1", kind: "potato", prompt: "Passala!", open: true, voting: false, revealed: false, input: "none", you: false, special: "Marco" };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await text(page, "playInfo")).includes("Marco"), "chi ce l'ha");
  equal(await page.evaluate(() => document.getElementById("play").classList.contains("hot")), false, "non ce l'ho");
  const before = tv.requests["/party"];
  await page.waitForTimeout(3000);
  if (tv.requests["/party"] - before < 4) throw new Error("richieste troppo rare: " + (tv.requests["/party"] - before));
  await page.evaluate(() => scrollTo(0, document.body.scrollHeight));
  Object.assign(game, { you: true, special: "Io", input: "choice", choices: ["Sara", "Marco"] });
  await until(() => page.evaluate(() => { const r = document.getElementById("play").getBoundingClientRect(); return document.getElementById("play").classList.contains("hot") && r.top >= 0 && r.top < innerHeight; }), "in vista");
  await shot(page, "patata");
  await page.click("#playChoices button:nth-child(1)");
  await until(() => tv.actions.some((a) => a.command === "pass" && a.target === "Sara" && a.round === "p1"), "passata");
  Object.assign(game, { you: false, special: "Sara", input: "none", choices: undefined, revealed: true, open: false, secret: "Balla da solo" });
  await until(async () => (await text(page, "playSecret")) === "Balla da solo", "penitenza");
  equal(await page.evaluate(() => document.getElementById("play").classList.contains("hot")), false, "raffreddata");
});

test("chi è più probabile: si vota un nome, poi vince la festa", async (page, tv) => {
  const game = { round: "l1", kind: "likely", prompt: "Votate", open: true, voting: true, revealed: false, input: "choice", you: false, secret: "Chi arriverebbe tardi al suo matrimonio?", choices: ["Giulia", "Marco $&", "Sara"] };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await buttons(page, "playChoices")).length === 3, "nomi");
  equal(await text(page, "playSecret"), game.secret, "domanda");
  await page.click("#playChoices button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "Marco $&" && a.round === "l1"), "voto");
  game.voted = "Marco $&";
  await until(async () => (await text(page, "playInfo")).includes("Marco $&"), "votato");
  await shot(page, "probabile");
  Object.assign(game, { voting: false, open: false, revealed: true, input: "none", choices: undefined, winner: "Marco $& · Sara" });
  await until(async () => (await text(page, "playInfo")).includes("Marco $& · Sara"), "parità");
  equal((await buttons(page, "playChoices")).length, 0, "pulsanti spariti");
  delete game.winner;
  await until(async () => (await text(page, "playInfo")) === await page.evaluate("T.likelyNone"), "nessun voto");
});

test("nomi cose città: si scrive, si consegna, il tempo scade, si contesta", async (page, tv) => {
  const game = { round: "c1", kind: "cities", prompt: "Compilate", open: true, voting: false, revealed: false, input: "cities", you: false, letter: "S", left: 80000, categories: ["Nome", "Cosa", "Città"] };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(() => visible(page, "playCities"), "foglio");
  equal(await page.evaluate(() => document.querySelectorAll("#playSheet input").length), 3, "righe");
  equal(await text(page, "playLetter"), "S", "lettera");
  if (!/^1:(20|19|18)$/.test(await text(page, "playTime"))) throw new Error("tempo: " + await text(page, "playTime"));
  await page.click("#playSheetSend");
  await page.fill("#playSheet label:nth-child(1) input", "Sara");
  await page.press("#playSheet label:nth-child(1) input", "Enter");
  equal(await page.evaluate(() => document.activeElement === document.querySelectorAll("#playSheet input")[1]), true, "Invio passa alla riga dopo");
  equal(tv.actions.filter((a) => a.command === "cities").length, 0, "niente fogli vuoti");
  await page.waitForTimeout(1800);
  equal(await page.inputValue("#playSheet label:nth-child(1) input"), "Sara", "testo dopo un giro");
  await shot(page, "citta");
  await page.click("#playSheetSend");
  const first = await until(() => tv.actions.find((a) => a.command === "cities"), "consegna");
  equal([first.c0, first.c1, first.c2, first.round], ["Sara", "", "", "c1"], "foglio");
  await until(async () => (await text(page, "playStatus")) === await page.evaluate("T.citiesSent"), "avviso");
  // Lo stop della TV: quello che è scritto parte da solo, e se non passa riprova; poi basta.
  const handed = () => tv.actions.filter((a) => a.command === "cities").length;
  await page.fill("#playSheet label:nth-child(3) input", "Siena");
  tv.actionStatus = 429;
  game.left = 0;
  await until(() => handed() === 2, "consegna automatica");
  tv.actionStatus = 200;
  await until(() => handed() === 3, "nuovo tentativo");
  equal(tv.actions.filter((a) => a.command === "cities").pop().c2, "Siena", "foglio corretto");
  await page.waitForTimeout(1600);
  equal(handed(), 3, "poi basta");
  Object.assign(game, { voting: true, input: "cells", left: undefined, cells: [{ id: "1-0", category: 0, text: "Silvio", name: "Marco", off: false }, { id: "1-2", category: 2, text: "<b>Sfizio</b>", name: "Marco", off: false }] });
  await until(() => visible(page, "playCells"), "risposte degli altri");
  equal(await visible(page, "playCities"), false, "foglio chiuso");
  equal(await page.evaluate(() => Array.from(document.querySelectorAll("#playCells h3")).map((h) => h.textContent)), ["Nome", "Città"], "categorie");
  await page.click("#playCells button[data-id='1-2']");
  await until(() => tv.actions.some((a) => a.command === "contest" && a.target === "1-2"), "contestata");
  game.cells[1].off = true;
  await until(() => page.evaluate(() => document.querySelector("#playCells button[data-id='1-2']").getAttribute("aria-pressed") === "true"), "segnata");
  await shot(page, "contesta");
  Object.assign(game, { voting: false, open: false, revealed: true, input: "none", cells: undefined, entries: ["Io · 25", "Marco · 10"], points: 25 });
  await until(async () => (await text(page, "playInfo")).includes("25") && await visible(page, "playList"), "punti");
  equal(await visible(page, "playCells"), false, "contestazioni chiuse");
});

test("mimo: la parola solo a chi mima, indovinata o saltata", async (page, tv) => {
  const game = { round: "m1", kind: "mime", prompt: "Zitti!", open: true, voting: false, revealed: false, input: "none", you: false, special: "Sara", left: 60000, count: 0 };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await text(page, "playInfo")).includes("Sara"), "chi mima");
  equal(await visible(page, "playSecret"), false, "nessuna parola");
  equal(await visible(page, "playSkip"), false, "niente da saltare");
  Object.assign(game, { round: "m2", you: true, special: "Io", input: "mime", secret: "elefante", skips: 2, choices: ["Sara", "Marco"] });
  await until(async () => (await text(page, "playSecret")) === "elefante", "parola");
  equal((await buttons(page, "playChoices")).length, 3, "due nomi e uno sconosciuto");
  await shot(page, "mimo");
  await page.click("#playChoices button:nth-child(1)");
  await until(() => tv.actions.some((a) => a.command === "guessed" && a.target === "Sara" && a.round === "m2"), "indovinata");
  game.secret = "sciare";
  await until(async () => (await text(page, "playSecret")) === "sciare", "parola nuova");
  await page.click("#playChoices button:nth-child(3)");
  await until(() => tv.actions.some((a) => a.command === "guessed" && a.target === ""), "indovinata da non si sa chi");
  await page.click("#playSkip");
  await until(() => tv.actions.some((a) => a.command === "skip"), "saltata");
  game.skips = 0;
  await until(async () => !(await visible(page, "playSkip")), "salti finiti");
  Object.assign(game, { open: false, revealed: true, input: "none", you: true, secret: undefined, count: 2, entries: ["elefante · Sara", "sciare"], answer: "surf" });
  await until(async () => (await text(page, "playInfo")).includes("2") && await visible(page, "playList"), "fine");
  equal(await visible(page, "playClock"), false, "orologio");
});

test("obbligo o verità: chi è di turno sceglie, gli altri giudicano", async (page, tv) => {
  const game = { round: "d1", kind: "dare", prompt: "Coraggio", open: true, voting: false, revealed: false, input: "dare", you: true, special: "Io" };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await buttons(page, "playChoices")).length === 2, "scelta");
  await shot(page, "obbligo");
  await page.click("#playChoices button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "dare" && a.target === "dare" && a.round === "d1"), "obbligo");
  Object.assign(game, { input: "none", choice: "dare", secret: "Balla $&" });
  await until(async () => (await text(page, "playSecret")).endsWith("Balla $&"), "sfida");
  equal((await buttons(page, "playChoices")).length, 0, "non si giudica da soli");
  Object.assign(game, { round: "d2", you: false, special: "Sara", input: "none", choice: undefined, secret: undefined });
  await until(async () => (await text(page, "playInfo")).includes("Sara"), "attesa");
  Object.assign(game, { choice: "truth", secret: "Hai mai mentito?", input: "choice", voting: true });
  await until(async () => (await buttons(page, "playChoices")).length === 2, "giudizio");
  await page.click("#playChoices button:nth-child(1)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "yes" && a.round === "d2"), "superata");
  game.voted = "yes";
  await until(() => page.evaluate(() => document.querySelector("#playChoices button:nth-child(1)").classList.contains("mine")), "voto segnato");
  Object.assign(game, { voting: false, open: false, revealed: true, input: "none", passed: false });
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.dareFailed")).replace("%s", "Sara"), "esito");
});

test("nome: chi lo scrive entra nei giochi senza dover mandare altro", async (page, tv) => {
  await page.waitForTimeout(4500);
  equal(tv.actions, [], "senza nome la TV non sa niente");
  tv.actionStatus = 423;
  await page.fill("#sender", "Zoè");
  await until(() => tv.actions.length === 1, "primo saluto");
  tv.actionStatus = 200;
  await until(() => tv.actions.length === 2, "nel momento sbagliato ci riprova", 15000);
  equal(tv.actions.map((a) => [a.type, a.command, a.name]), [["play", "hello", "Zoè"], ["play", "hello", "Zoè"]], "nome");
  await page.waitForTimeout(4500);
  equal(tv.actions.length, 2, "poi basta");
  await page.fill("#sender", "Zoè Rossi");
  await until(() => tv.actions.length === 3, "nome cambiato");
  equal(tv.actions[2].name, "Zoè Rossi", "nuovo nome");
});

test("preferiresti e quanto mi conosci: due scelte, una persona e le sue risposte", async (page, tv) => {
  const game = { round: "r1", kind: "rather", prompt: "Scegliete", open: true, voting: true, revealed: false, input: "choice", you: false, options: [{ id: "0", text: "Volare" }, { id: "1", text: "Correre $&" }] };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await buttons(page, "playChoices")).length === 2, "due scelte");
  await shot(page, "preferiresti");
  await page.click("#playChoices button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "1" && a.round === "r1"), "votata");
  game.voted = "1";
  await until(() => page.evaluate(() => document.querySelector("#playChoices button:nth-child(2)").classList.contains("mine")), "segnata");
  // La TV ha troppe connessioni aperte: il tocco riparte da solo e arriva una volta sola.
  tv.busy = 2;
  await page.click("#playChoices button:nth-child(1)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "0"), "riprovata da sola");
  await page.waitForTimeout(700);
  equal([tv.busy, tv.actions.filter((a) => a.target === "0").length, await text(page, "playStatus")], [0, 1, await page.evaluate("T.playSent")], "un voto solo, senza errori");
  Object.assign(game, { voting: false, open: false, revealed: true, input: "none", tally: [2, 5] });
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.ratherMost")), "maggioranza");
  equal(await page.evaluate(() => Array.from(document.querySelectorAll("#playList li")).map((li) => li.textContent)), ["Volare · 2 voti", "Correre $& · 5 voti"], "voti");
  game.tally = [5, 5];
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.ratherTie")), "pari");

  Object.assign(game, { round: "k1", kind: "know", open: true, voting: true, revealed: false, input: "none", options: undefined, voted: undefined, tally: undefined });
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.knowName")), "serve il nome");
  game.input = "volunteer";
  await until(async () => (await buttons(page, "playChoices")).length === 1, "tocca a me");
  await page.click("#playChoices button");
  await until(() => tv.actions.some((a) => a.command === "me" && a.round === "k1"), "volontario");
  Object.assign(game, { input: "choice", special: "Io", you: true, secret: "La mia domenica?", options: ["A letto", "Al mare", "In giro", "Al lavoro"].map((text, index) => ({ id: String(index), text })) });
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.knowYou")) && (await buttons(page, "playChoices")).length === 4, "risponde in segreto");
  Object.assign(game, { special: "Sara", you: false });
  await until(async () => (await text(page, "playInfo")).includes("Sara"), "gli altri indovinano");
  await shot(page, "conosci");
  await page.click("#playChoices button:nth-child(3)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "2" && a.round === "k1"), "risposta");
  Object.assign(game, { voted: "2", voting: false, open: false, revealed: true, input: "none", answer: "In giro", right: true });
  await until(async () => (await text(page, "playSecret")) === "In giro" && (await text(page, "playInfo")).startsWith("✅"), "indovinata");
});

test("dizionario pazzo: si inventa, si vota e si scopre quella vera", async (page, tv) => {
  const game = { round: "z1", kind: "dictionary", prompt: "Che cosa vuol dire?", open: true, voting: false, revealed: false, input: "text", secret: "Baluginare" };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await text(page, "playSecret")) === "Baluginare" && await visible(page, "playText"), "parola");
  equal(await page.evaluate(() => document.getElementById("playTextInput").maxLength), 100, "lunghezza");
  await page.fill("#playTextInput", "Ballare al buio $&");
  await page.click("#playTextSend");
  await until(() => tv.actions.some((a) => a.text === "Ballare al buio $&" && a.round === "z1"), "definizione");
  game.previous = "Ballare al buio $&";
  await until(async () => (await text(page, "playInfo")).includes("«Ballare al buio $&»"), "la propria");
  await shot(page, "dizionario");
  Object.assign(game, { voting: true, input: "choice", options: [{ id: "0", text: "Luccicare a tratti" }, { id: "2", text: "Un formaggio" }] });
  await until(async () => (await buttons(page, "playChoices")).length === 2 && !(await visible(page, "playText")), "votazione");
  await page.click("#playChoices button:nth-child(1)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "0" && a.round === "z1"), "votata");
  Object.assign(game, { voting: false, open: false, revealed: true, input: "none", answer: "Luccicare a tratti", right: true, points: 3 });
  await until(async () => (await text(page, "playSecret")) === "Baluginare: Luccicare a tratti" && (await text(page, "playList")).includes("3"), "fine");
});

test("chi ci va più vicino: un numero, oppure la domanda da scrivere", async (page, tv) => {
  const game = { round: "n1", kind: "closest", prompt: "Un numero", open: true, voting: false, revealed: false, input: "number", secret: "Quante ossa ha un adulto?" };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(() => visible(page, "playNumberInput"), "numero");
  equal(await visible(page, "playQuestion"), false, "nessuna domanda da scrivere");
  await page.fill("#playNumberInput", "tanti");
  await page.click("#playNumberSend");
  await until(async () => (await text(page, "playStatus")) === (await page.evaluate("T.closestNeed")), "non è un numero");
  equal(tv.actions.length, 0, "niente alla TV");
  await page.fill("#playNumberInput", "1.200");
  await page.click("#playNumberSend");
  await until(() => tv.actions.some((a) => a.command === "number" && a.target === "1200"), "numero con il punto");
  game.mine = 86400;
  await until(async () => (await text(page, "playInfo")).includes("86.400"), "si può cambiare");
  await shot(page, "vicino");
  Object.assign(game, { open: false, revealed: true, input: "none", answer: 1969, place: 2, distance: 31 });
  await until(async () => (await text(page, "playList")).includes("1969") && (await text(page, "playInfo")).includes("2"), "fine");
  Object.assign(game, { round: "n2", open: true, revealed: false, input: "ask", you: true, special: "Io", secret: undefined, mine: undefined, answer: undefined, place: undefined });
  await until(() => visible(page, "playQuestion"), "domanda");
  await page.fill("#playQuestion", "Quante candeline?");
  await page.click("#playNumberSend");
  await until(async () => (await text(page, "playStatus")) === (await page.evaluate("T.closestAskNeed")), "manca il numero");
  await page.fill("#playNumberInput", "52");
  await shot(page, "domanda");
  await page.click("#playNumberSend");
  await until(() => tv.actions.some((a) => a.command === "ask" && a.text === "Quante candeline?" && a.target === "52" && a.round === "n2"), "domanda mandata");
  Object.assign(game, { input: "none", you: false, special: "Sara" });
  await until(async () => (await text(page, "playInfo")).includes("Sara"), "la scrive un altro");
});

test("parole vietate: chi spiega, chi controlla e chi indovina", async (page, tv) => {
  const forbidden = ["mozzarella", "pomodoro", "forno", "Napoli", "margherita"];
  const game = { round: "v1", kind: "taboo", prompt: "A voce", open: true, voting: false, revealed: false, input: "taboo", you: true, special: "Io", side: 0, turn: 0, scores: [0, 0], left: 60000, count: 0, secret: "Pizza", forbidden, skips: 3 };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await text(page, "playSecret")) === "Pizza", "parola");
  equal(await page.evaluate(() => document.querySelectorAll("#playForbidden li").length), 5, "cinque vietate");
  equal(await visible(page, "playClock"), true, "orologio");
  await shot(page, "vietate");
  await page.click("#playChoices button");
  await until(() => tv.actions.some((a) => a.command === "guessed" && a.round === "v1"), "indovinata");
  await page.click("#playSkip");
  await until(() => tv.actions.some((a) => a.command === "skip"), "saltata");
  Object.assign(game, { round: "v2", you: false, special: "Sara", input: "foul", side: 1, skips: undefined });
  await until(async () => (await text(page, "playInfo")).includes("Sara") && (await text(page, "playInfo")).includes("Squadra B"), "controlla");
  await shot(page, "fallo");
  await page.click("#playChoices button");
  await until(() => tv.actions.some((a) => a.command === "foul" && a.round === "v2"), "fallo");
  Object.assign(game, { input: "none", side: 0, secret: undefined, forbidden: undefined, names: ["Sposa", "Sposo $&"] });
  await until(async () => (await text(page, "playInfo")).includes("Sposa"), "indovina");
  equal(await visible(page, "playSecret"), false, "la parola non si vede");
  equal(await visible(page, "playForbidden"), false, "nemmeno le vietate");
  equal((await buttons(page, "playChoices")).length, 0, "niente da toccare");
  Object.assign(game, { open: false, revealed: true, scores: [3, 1], entries: ["Pizza", "Gatto", "Neve"], burned: ["Treno"] });
  await until(async () => (await text(page, "playList")).includes("Sposo $& · 1"), "punti");
});

test("lupi e villaggio: ruolo segreto, notte, giorno e voto", async (page, tv) => {
  const game = { round: "l1", kind: "wolves", prompt: "Qualcuno mente", open: true, voting: false, revealed: false, input: "seen", phase: "roles", night: 0, left: 45000, role: "wolf", alive: true, mates: ["Marco"], sent: false };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await text(page, "playSecret")).includes("Lupo") && (await text(page, "playList")).includes("Marco"), "ruolo");
  await shot(page, "ruolo");
  await page.click("#playChoices button");
  await until(() => tv.actions.some((a) => a.command === "seen" && a.round === "l1"), "visto");
  game.sent = true;
  await until(async () => (await buttons(page, "playChoices")).length === 0, "si aspetta");
  Object.assign(game, { phase: "night", night: 1, input: "wolves", sent: false, options: [{ id: "2", text: "Sara", votes: 1 }, { id: "4", text: "Nonna" }] });
  await until(async () => (await buttons(page, "playChoices")).length === 2, "vittime");
  equal(await page.evaluate(() => document.querySelector("#playChoices button").textContent), "Sara 🐺", "scelta degli altri lupi");
  await page.click("#playChoices button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "wolves" && a.target === "4"), "vittima");
  Object.assign(game, { role: "seer", mates: undefined, seen: { name: "Marco", wolf: true }, voted: "3" });
  await until(async () => (await text(page, "playInfo")).includes("Marco") && (await buttons(page, "playChoices")).length === 0, "la veggente scopre");
  Object.assign(game, { phase: "day", input: "none", options: undefined, seen: undefined, voted: undefined });
  await until(async () => !(await visible(page, "playSecret")) && await visible(page, "playPeek"), "di giorno il ruolo non si vede");
  await page.click("#playPeek");
  await until(async () => (await text(page, "playSecret")).includes("Veggente"), "ma si può rivedere");
  Object.assign(game, { phase: "vote", input: "wolves", options: [{ id: "2", text: "Sara" }, { id: "-1" }] });
  await until(async () => (await buttons(page, "playChoices")).length === 2, "voto");
  await until(async () => !(await visible(page, "playSecret")), "dopo poco si nasconde da solo");
  await shot(page, "voto");
  await page.click("#playChoices button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "wolves" && a.target === "-1"), "nessuno");
  Object.assign(game, { alive: false, input: "none", options: undefined });
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.wolvesOut")), "fuori");
  Object.assign(game, { phase: "over", open: false, revealed: true, village: true, won: true, roles: [{ name: "Marco", role: "wolf", alive: false }, { name: "Sara", role: "guard", alive: true }] });
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.wolvesWon")) && (await text(page, "playList")).includes("Marco · Lupo"), "fine");
});

test("ripeti la sequenza: i tasti si accendono al momento giusto e la risposta parte da sola", async (page, tv) => {
  const game = { round: "q1", kind: "sequence", prompt: "Guardate", open: true, voting: false, revealed: false, input: "none", phase: "show", level: 1, length: 3, playing: true, sent: false, opens: 60000, left: 70000 };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(() => visible(page, "playPads"), "tasti");
  equal(await page.evaluate(() => document.querySelectorAll("#padGrid button:disabled").length), 4, "ancora spenti");
  Object.assign(game, { phase: "repeat", input: "sequence", opens: 0, left: 9000 });
  await until(() => page.evaluate(() => document.querySelectorAll("#padGrid button:not(:disabled)").length === 4), "accesi");
  await page.click("#padGrid button:nth-child(1)");
  await page.click("#padGrid button:nth-child(4)");
  await shot(page, "sequenza");
  await page.click("#padUndo");
  await page.click("#padGrid button:nth-child(3)");
  equal(tv.actions.length, 0, "non ancora completa");
  await page.click("#padGrid button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "sequence" && a.target === "021" && a.round === "q1"), "mandata");
  Object.assign(game, { input: "none", sent: true });
  await until(async () => !(await visible(page, "playPads")) && (await text(page, "playInfo")).includes("✅"), "giusta");
  Object.assign(game, { phase: "show", level: 2, length: 4, sent: false, opens: 60000 });
  await until(async () => await visible(page, "playPads") && (await text(page, "playTaps")) === "", "secondo livello");
  Object.assign(game, { playing: false });
  await until(async () => !(await visible(page, "playPads")), "fuori");
  Object.assign(game, { phase: "over", open: false, revealed: true, winner: "Sara", won: false });
  await until(async () => (await text(page, "playInfo")).includes("Sara"), "vince");
});

const choiceTexts = (page) => page.evaluate(() => Array.from(document.querySelectorAll("#playChoices button")).map((b) => b.textContent));

test("mercante in fiera: si offre finché ci sono gettoni, poi le proprie carte escono", async (page, tv) => {
  const game = { round: "f1", kind: "merchant", prompt: "Offrite", open: true, voting: false, revealed: false, input: "auction", phase: "sale", lot: 7, bid: 4, bidder: "Sara", purse: 7, top: false, sold: false, left: 12000,
    cards: [{ n: 3, out: false }] };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(() => visible(page, "playChoices"), "offerte");
  equal((await choiceTexts(page)).join("|"), "Offri 5|Offri 6", "nove sono troppi per sette gettoni");
  equal((await text(page, "playInfo")).includes("Sara offre 4"), true, "chi è in testa");
  equal((await text(page, "playList")).trim(), "Carta 3", "la propria carta");
  equal(await visible(page, "playClock"), true, "il tempo");
  await shot(page, "mercante");
  tv.actionStatus = 410;
  await page.click("#playChoices button:nth-child(1)");
  await until(async () => (await text(page, "playStatus")) === (await page.evaluate("T.mercLate")), "qualcuno è stato più veloce");
  tv.actionStatus = 200;
  await page.click("#playChoices button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "bid" && a.target === "6" && a.round === "f1"), "offerta");
  Object.assign(game, { input: "none", top: true, bid: 6, bidder: "Io" });
  await until(async () => (await text(page, "playInfo")).includes("Per ora è tua, per 6") && !(await choiceTexts(page)).length, "in testa");
  Object.assign(game, { phase: "draw", lot: undefined, left: undefined, cards: [{ n: 3, out: true }, { n: 7, out: false }] });
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.mercDraw")) && (await text(page, "playList")).includes("Carta 3 · uscita"), "estrazione");
  Object.assign(game, { cards: [{ n: 3, out: true }, { n: 7, out: true }] });
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.mercLost")), "perse");
  Object.assign(game, { phase: "over", open: false, revealed: true, cards: [{ n: 3, out: true }, { n: 7, out: false, prize: 2 }] });
  await until(async () => (await text(page, "playSecret")).includes("🥈") && (await text(page, "playSecret")).includes("7"), "vince");
});

test("la conferenza: chi parla manda avanti le foto, gli altri giudicano", async (page, tv) => {
  const game = { round: "c1", kind: "talk", prompt: "Massima serietà", open: true, voting: false, revealed: false, input: "go", phase: "ready", you: true, special: "Io", secret: "Storia segreta del divano", step: 0, count: 5 };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await choiceTexts(page)).join() === "Comincio!", "comincia");
  await page.click("#playChoices button");
  await until(() => tv.actions.some((a) => a.command === "go" && a.target === "0"), "cominciata");
  Object.assign(game, { phase: "show", step: 1, left: 20000 });
  await until(async () => (await choiceTexts(page)).join() === "Prossima foto" && (await text(page, "playInfo")).includes("Foto 1 di 5"), "prima foto");
  await shot(page, "conferenza");
  await page.click("#playChoices button");
  await until(() => tv.actions.some((a) => a.command === "go" && a.target === "1"), "seconda foto");
  Object.assign(game, { you: false, special: "Marco", input: "none" });
  await until(async () => (await text(page, "playInfo")).includes("Ascolta Marco") && !(await choiceTexts(page)).length, "chi ascolta");
  Object.assign(game, { phase: "vote", input: "choice", voting: true });
  await until(async () => (await choiceTexts(page)).length === 4, "giudizi");
  equal((await choiceTexts(page))[0], "🏆 Da premio!", "il migliore in cima");
  await page.click("#playChoices button:nth-child(1)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "3"), "giudicata");
  Object.assign(game, { phase: "over", open: false, voting: false, revealed: true, input: "none", mark: 2, left: undefined });
  await until(async () => (await text(page, "playInfo")).includes("👏 Convincente"), "verdetto");
  Object.assign(game, { round: "c2", kind: "dub", open: true, revealed: false, mark: undefined, phase: "show", input: "go", you: true, step: 1, count: 1, left: 40000 });
  await until(async () => (await text(page, "playInfo")) === (await page.evaluate("T.stageDub")) && (await choiceTexts(page)).join() === "Ho finito!", "doppiaggio");
});

test("prima o dopo: i posti hanno le date, con l'ora della TV", async (page, tv) => {
  const at = (...date) => Date.UTC(...date);
  const game = { round: "d1", kind: "timeline", prompt: "Mettetela al suo posto", open: true, voting: false, revealed: false, input: "choice", phase: "guess", grain: "month", level: 2, count: 5, points: 1, left: 20000,
    gaps: [{ id: "2-0", before: at(2019, 2, 1) }, { id: "2-1", after: at(2019, 2, 1), before: at(2021, 6, 31, 23, 30) }, { id: "2-2", after: at(2021, 6, 31, 23, 30) }] };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await choiceTexts(page)).length === 3, "posti");
  equal((await choiceTexts(page)).join("|"), "Prima di marzo 2019|Tra marzo 2019 e luglio 2021|Dopo luglio 2021", "date");
  await shot(page, "prima-o-dopo");
  await page.click("#playChoices button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "2-1"), "scelto");
  Object.assign(game, { phase: "result", input: "none", voted: "2-1", right: true, date: at(2020, 0, 5), left: undefined });
  await until(async () => (await text(page, "playInfo")) === "✅ Giusto!" && (await text(page, "playSecret")).includes("gennaio 2020"), "giusta");
  Object.assign(game, { phase: "guess", input: "choice", voted: undefined, level: 3, grain: "time", left: 20000, gaps: [{ id: "3-0", before: at(2024, 6, 1, 21, 5) }, { id: "3-1", after: at(2024, 6, 1, 21, 5) }] });
  await until(async () => (await choiceTexts(page)).join("|") === "Prima di 21:05|Dopo 21:05", "ore");
  Object.assign(game, { phase: "over", open: false, revealed: true, input: "none", points: 4 });
  await until(async () => (await text(page, "playInfo")).includes("4 su 5"), "fine");
});

test("foto e indizio: un numero e una frase, poi gli altri indovinano", async (page, tv) => {
  const game = { round: "i1", kind: "clue", prompt: "Un indizio", open: true, voting: false, revealed: false, input: "clue", you: true, special: "Io", count: 8 };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => (await choiceTexts(page)).join("") === "12345678" && await visible(page, "playText"), "numeri e frase");
  await page.fill("#playTextInput", "Il silenzio");
  await page.click("#playTextSend");
  await until(async () => (await text(page, "playStatus")) === (await page.evaluate("T.clueSet")), "manca la foto");
  equal(tv.actions.length, 0, "niente alla TV");
  await page.click("#playChoices button:nth-child(3)");
  equal(tv.actions.length, 0, "il numero da solo non parte");
  await shot(page, "indizio");
  await page.click("#playTextSend");
  await until(() => tv.actions.some((a) => a.command === "clue" && a.target === "2" && a.text === "Il silenzio"), "indizio mandato");
  Object.assign(game, { round: "i2", you: false, special: "Sara", input: "none" });
  await until(async () => (await text(page, "playInfo")).includes("Sara sceglie") && !(await visible(page, "playText")), "si aspetta");
  Object.assign(game, { input: "choice", voting: true, secret: "Il silenzio" });
  await until(async () => (await choiceTexts(page)).length === 8, "si vota");
  await page.click("#playChoices button:nth-child(5)");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "4"), "votato");
  Object.assign(game, { open: false, voting: false, revealed: true, input: "none", voted: "4", answer: 5, right: true });
  await until(async () => (await text(page, "playInfo")).includes("Era la foto 5") && (await text(page, "playInfo")).includes("✅"), "indovinato");
});

test("finisci il fumetto: le prime due battute si leggono, la terza si scrive e si vota", async (page, tv) => {
  const game = { round: "b1", kind: "comic", prompt: "L’ultima battuta", open: true, voting: false, revealed: false, input: "text", lines: ["Nessuno si muova.", "Non sento più il piede."], sent: false };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(async () => await visible(page, "playText") && (await text(page, "playList")).includes("Non sento più il piede."), "battute");
  equal(await page.evaluate(() => document.getElementById("playTextInput").maxLength), 80, "corta come una vignetta");
  await shot(page, "fumetto-battuta");
  await page.fill("#playTextInput", "Era il cane.");
  await page.click("#playTextSend");
  await until(() => tv.actions.some((a) => a.text === "Era il cane." && !a.command), "battuta mandata");
  Object.assign(game, { voting: true, input: "choice", options: [{ id: "1", text: "Scappiamo!" }] });
  await until(async () => (await choiceTexts(page)).join() === "Scappiamo!", "si vota");
  await page.click("#playChoices button");
  await until(() => tv.actions.some((a) => a.command === "vote" && a.target === "1"), "votata");
  Object.assign(game, { open: false, voting: false, revealed: true, input: "none", winner: "Sara", won: false, answer: "Scappiamo!" });
  await until(async () => (await text(page, "playSecret")) === "Scappiamo!" && (await text(page, "playInfo")).includes("Sara"), "la migliore");
});

test("disegna e indovina: dopo un po' arriva un aiuto", async (page, tv) => {
  const game = { round: "a1", kind: "draw_guess", prompt: "Indovinate", open: true, voting: false, revealed: false, input: "text", you: false, special: "Sara" };
  tv.party.play = { now: Date.now(), coins: 0, game };
  await until(() => visible(page, "playText"), "si scrive");
  equal(await visible(page, "playSecret"), false, "ancora niente");
  game.hint = "G _ _ _ _";
  await until(async () => (await text(page, "playSecret")) === "Aiuto: G _ _ _ _", "aiuto");
});

test("bingo e squadre: insieme agli altri giochi, la TV dice cosa è segnato", async (page, tv) => {
  const cells = ["Qualcuno balla scalzo", "Un brindisi in tre", "Qualcuno chiede la password del Wi-Fi", "Un selfie in cinque", "Una mossa di ballo degli anni Ottanta", "F", "G", "H", "I"];
  const bingo = { cells, marks: cells.map(() => false), line: false, full: false, finished: false };
  const teams = { names: ["Dalla parte della sposa", "Dalla parte dello sposo $&"], points: [3, 5], mine: -1, finished: false };
  tv.party.play = { now: Date.now(), coins: 4, game: null, bingo, teams };
  await until(() => page.evaluate(() => document.querySelector("#tabs [data-tab=gioca]").classList.contains("news")), "puntino");
  equal(await tabNow(page), "foto", "squadre e bingo non spostano da dove si è");
  await tab(page, "gioca");
  await until(() => visible(page, "bingo"), "bingo");
  equal(await visible(page, "play"), false, "nessun gioco in corso");
  equal(await text(page, "teamInfo"), await page.evaluate("T.teamPick"), "scelta");
  await page.click("#teamList button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "team" && a.target === "1"), "squadra");
  teams.mine = 1;
  await until(async () => (await text(page, "teamInfo")).includes("sposo $&"), "squadra mia");
  await page.click("#bingoCells button:nth-child(5)");
  await until(() => tv.actions.some((a) => a.command === "bingo" && a.target === "4"), "casella");
  bingo.marks[4] = true;
  await until(() => page.evaluate(() => document.querySelector("#bingoCells button:nth-child(5)").getAttribute("aria-pressed") === "true"), "casella segnata");
  await shot(page, "bingo");
  tv.actionStatus = 429;
  await page.click("#bingoCells button:nth-child(1)");
  await until(async () => (await text(page, "bingoInfo")) === await page.evaluate("T.bingoSlow"), "una alla volta");
  tv.actionStatus = 200;
  Object.assign(teams, { finished: true });
  Object.assign(bingo, { finished: true });
  await until(async () => (await text(page, "teamInfo")).includes("sposo $&") && await page.isDisabled("#teamList button:nth-child(1)"), "sfida finita");
  equal(await page.isDisabled("#bingoCells button:nth-child(1)"), true, "bingo finito");
  tv.party.play = null;
  await until(async () => !(await visible(page, "bingo")) && !(await visible(page, "team")), "festa finita");
}, { viewport: { width: 340, height: 700 } });

test("tombola: cartelle che si coprono da sole, premi e chi arriva tardi", async (page, tv) => {
  const first = [4, 0, 21, 0, 40, 0, 63, 0, 85, 0, 12, 0, 33, 45, 0, 0, 71, 88, 9, 0, 27, 38, 0, 56, 69, 0, 0];
  const second = [0, 10, 0, 30, 0, 50, 60, 0, 80, 1, 0, 20, 0, 41, 0, 61, 70, 0, 2, 11, 0, 31, 0, 51, 0, 0, 90];
  const tombola = { cards: [first], drawn: [], wins: [], won: [], finished: false, choose: true, next: "ambo", count: 2 };
  tv.party.play = { now: Date.now(), coins: 0, game: null, tombola };
  await until(() => visible(page, "tombola"), "tombola");
  equal(await text(page, "tombolaInfo"), await page.evaluate("T.tombolaWait"), "si comincia");
  equal(await visible(page, "tombolaDrawn"), false, "nessun numero ancora");
  await page.click("#tombolaCount button:nth-child(2)");
  await until(() => tv.actions.some((a) => a.command === "tombola" && a.target === "2"), "due cartelle");
  tombola.cards = [first, second];
  await until(() => page.evaluate(() => document.querySelectorAll("#tombolaCards .card90").length === 2), "due cartelle sullo schermo");
  equal(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth), true, "nessuno scorrimento laterale");
  Object.assign(tombola, { choose: false, drawn: [21] });
  await until(async () => (await text(page, "tombolaNumber")) === "21", "primo numero");
  equal(await page.evaluate(() => [...document.querySelectorAll("#tombolaCards .hit")].map((c) => c.textContent).join()), "21", "casella coperta da sola");
  equal(await text(page, "tombolaInfo"), await page.evaluate("T.tombolaNext.replace('%s', T.tombolaPrizes[0]) + '. ' + T.tombolaNear"), "manca un numero");
  equal(await visible(page, "tombolaChoose"), false, "le cartelle non si cambiano più");
  equal(await visible(page, "tombolaCall"), false, "senza nome non resta un buco");
  equal(await visible(page, "tombolaMeaning"), false, "né la traduzione");
  Object.assign(tombola, { drawn: [21, 77, 63], call: "’A sposa <b>$&</b>", meaning: "La sposa <i>$&</i>", won: ["ambo"], wins: [{ prize: "ambo", names: ["Giulia $&", "Marco"] }], next: "terno", count: 3 });
  await until(async () => (await text(page, "tombolaInfo")) === await page.evaluate("T.tombolaWon.replace('%s', T.tombolaPrizes[0])"), "ambo mio");
  equal(await text(page, "tombolaWins"), "Ambo: Giulia $& · Marco", "chi ha vinto");
  equal(await text(page, "tombolaBefore"), "77 · 21", "numeri prima");
  equal(await text(page, "tombolaCall"), "’A sposa <b>$&</b>", "come si chiama il numero");
  equal(await text(page, "tombolaMeaning"), "La sposa <i>$&</i>", "che cosa vuol dire");
  await shot(page, "tombola");
  tv.actionStatus = 409;
  tv.party.play = { now: Date.now(), coins: 0, game: null, tombola: { cards: [], drawn: [5, 6, 7], wins: [], won: [], finished: false, choose: false, next: "terno", count: 3 } };
  await until(async () => (await text(page, "tombolaInfo")) === await page.evaluate("T.tombolaLate"), "arriva tardi");
  tv.party.play = null;
  await until(async () => !(await visible(page, "tombola")), "fine");
}, { viewport: { width: 340, height: 740 } });

test("regia: una sfida con i nomi scritti dal telefono", async (page, tv) => {
  await login(page);
  await page.evaluate(() => { document.getElementById("setupBox").open = true; });
  await page.fill("#setupTeams", "Amici di Giulia\n\n");
  await page.click("#setupTeamsSave");
  await page.waitForTimeout(300);
  equal(tv.commands.length, 0, "una squadra sola");
  await page.fill("#setupTeams", "Amici di Giulia\nAmici di Marco");
  await page.click("#setupTeamsSave");
  await until(() => tv.commands.some((c) => c.command === "teams" && c.text === "Amici di Giulia\nAmici di Marco"), "comando");
});

test("regia: descrizioni dei numeri della tombola, scritte qui o sulla TV", async (page, tv) => {
  await login(page);
  await page.evaluate(() => { document.getElementById("setupBox").open = true; });
  const field = () => page.inputValue("#setupTombola");
  tv.host.setup = { ...tv.host.setup, tombola: "90 La paura" };
  await until(async () => (await field()) === "90 La paura", "descrizioni dalla TV");
  const mine = "77 Le gambe di zia Pina\n90 La paura";
  await page.fill("#setupTombola", mine);
  const before = tv.requests["/party/host"];
  tv.host.setup = { ...tv.host.setup, tombola: "90 Un'altra" };
  await until(() => tv.requests["/party/host"] > before + 1, "stato riletto");
  equal(await field(), mine, "non si perde quello che si scrive");
  await page.click("#setupTombolaSave");
  await until(() => tv.commands.some((c) => c.command === "tombola_names" && c.text.replace(/\r/g, "") === mine), "descrizioni mandate");
  tv.host.setup = { ...tv.host.setup, tombola: mine + "\n1 L'Italia" };
  await until(async () => (await field()).endsWith("L'Italia"), "dopo il salvataggio si segue di nuovo la TV");
});

/** Una foto vera, più grande dello schermo della TV. */
const photoFile = async (page, name = "foto.png", width = 3000, height = 2000) => ({
  name, mimeType: "image/png",
  buffer: Buffer.from((await page.evaluate(([w, h]) => {
    const canvas = document.createElement("canvas");
    canvas.width = w; canvas.height = h;
    const context = canvas.getContext("2d");
    for (let i = 0; i < 40; i++) { context.fillStyle = "hsl(" + i * 9 + ",80%,55%)"; context.fillRect(i * w / 40, 0, w / 40, h); }
    return canvas.toDataURL("image/png");
  }, [width, height])).split(",")[1], "base64"),
});

test("calendario: una foto con dedica in una casella, a pezzi e ridotta", async (page, tv) => {
  await page.waitForSelector(".box:nth-child(6)");
  equal(await page.textContent("#title"), "Il nostro Avvento", "titolo");
  await page.click(".box:nth-child(3)");
  await page.fill("#note", "  Il primo Natale insieme ");
  tv.mediaDown = 1;
  await page.setInputFiles("#file", await photoFile(page));
  await page.waitForFunction(() => document.getElementById("boxStatus").textContent === "È sulla TV!");
  equal(tv.calendar.boxes[2].kind, "photo", "casella 3");
  equal(tv.calendar.boxes[2].note, "Il primo Natale insieme", "dedica");
  if (tv.pieces.length < 2) throw new Error("la foto doveva andare a pezzi");
  equal(tv.pieces[0].head, "ffd8ff", "JPEG");
  equal(tv.pieces.map((piece) => Number(piece.at)).join(), tv.pieces.map((_, index) => index * 20000).join(), "pezzi in ordine");
  equal(new Set(tv.pieces.map((piece) => piece.id)).size, 1, "un solo invio");
  await page.click("#surprise");
  await page.waitForFunction(() => document.getElementById("surprise").hidden);
  equal(tv.calendar.boxes[2].kind, "surprise", "di nuovo a sorpresa");
  await page.fill("#note", "");
  await page.click("#close");
  await page.waitForSelector("#sheet", { state: "hidden" });
  equal(tv.calendar.boxes[2].note, "", "dedica tolta");
}, { tv: { calendar: Object.assign(calendar(), { chunk: 20000 }) } });

test("calendario: più foto insieme vanno nelle caselle libere, saltando quelle aperte e scelte", async (page, tv) => {
  await page.waitForSelector("#many:not(:disabled)");
  const photo = await photoFile(page, "a.png", 300, 200);
  await page.setInputFiles("#files", [photo, { name: "rotto.jpg", mimeType: "image/jpeg", buffer: Buffer.from("no") }, photo]);
  await page.waitForFunction(() => /Foto e video mandati: 2/.test(document.getElementById("status").textContent));
  equal(tv.calendar.boxes.map((box) => box.kind[0]).join(""), "spppss", "caselle");
}, { tv: { calendar: calendar() } });

test("calendario: le foto delle caselle arrivano una alla volta, e solo quelle nuove si richiedono", async (page, tv) => {
  const shown = (n) => page.evaluate((i) => document.getElementById("grid").children[i - 1].style.backgroundImage.includes("blob:"), n);
  await until(async () => (await Promise.all([1, 2, 4, 5, 6].map(shown))).every(Boolean), "miniature");
  equal(await shown(3), false, "casella a sorpresa");
  equal(tv.maxParallel, 1, "miniature insieme");
  await page.click(".box:nth-child(4)");
  equal(await page.isVisible("#preview"), true, "anteprima");
  await page.setInputFiles("#file", await photoFile(page, "a.png", 300, 200));
  await page.waitForFunction(() => document.getElementById("boxStatus").textContent === "È sulla TV!");
  await until(() => tv.photoRequests === 6, "si richiede solo quella cambiata");
  await page.click("#surprise");
  await page.waitForSelector("#preview", { state: "hidden" });
}, { tv: { calendar: (() => { const it = calendar(); it.boxes.forEach((box, i) => { if (i !== 2) { box.kind = "photo"; box.picture = true; } }); return it; })() } });

test("calendario: casella già aperta, TV piena, video troppo grande e pagina chiusa", async (page, tv) => {
  await page.waitForSelector(".box:nth-child(6)");
  await page.click(".box:nth-child(1)");
  equal(await page.isVisible("#choose"), false, "aperta: niente scelta");
  equal(await page.isDisabled("#note"), true, "aperta: niente dedica");
  await page.click("#close");
  await page.click(".box:nth-child(4)");
  await page.setInputFiles("#file", { name: "film.mp4", mimeType: "video/mp4", buffer: Buffer.alloc(3000001) });
  await page.waitForFunction(() => /troppo grande/.test(document.getElementById("boxStatus").textContent));
  tv.mediaError = { status: 507, error: "full" };
  await page.setInputFiles("#file", await photoFile(page, "a.png", 300, 200));
  await page.waitForFunction(() => /più spazio/.test(document.getElementById("boxStatus").textContent));
  tv.mediaError = { status: 403, error: "key" };
  await page.setInputFiles("#file", await photoFile(page, "a.png", 300, 200));
  await page.waitForFunction(() => /inquadra di nuovo/.test(document.getElementById("intro").textContent));
  equal(await page.isVisible("#grid"), false, "griglia nascosta");
}, { tv: { calendar: calendar() } });

for (const [locale, code] of [["it-IT", "it"], ["en-US", "en"], ["fr-FR", "fr"], ["es-ES", "es"], ["de-DE", "de"]]) {
  test("calendario: niente esce dallo schermo in " + code, async (page, tv) => {
    tv.calendar.boxes[3].note = "Ciao";
    await page.reload();
    await page.waitForSelector(".box:nth-child(6)");
    equal(await page.evaluate("document.documentElement.lang"), code, "lingua");
    const wide = () => page.evaluate("Math.max(document.documentElement.scrollWidth - document.documentElement.clientWidth, document.querySelector('.panel').scrollWidth - document.querySelector('.panel').clientWidth)");
    if (await wide() > 0) throw new Error("pagina troppo larga");
    await tidy(page, "calendario");
    await legible(page, "calendario");
    if (process.env.SHOTS) await page.screenshot({ path: process.env.SHOTS + "/calendar-" + code + ".png", fullPage: true });
    await page.click(".box:nth-child(2)");
    if (await wide() > 0) throw new Error("casella troppo larga");
    await tidy(page, "casella");
    await legible(page, "casella");
    if (process.env.SHOTS) await page.screenshot({ path: process.env.SHOTS + "/calendar-" + code + "-box.png" });
  }, { locale, viewport: { width: 340, height: 700 }, tv: { calendar: calendar() } });
}

test("lingue: stesse voci e stessi segnaposto in tutte le pagine", async (page) => {
  await sameTexts(page, "TEXTS");
  equal(await page.evaluate("[1, 3, 5, 12, 22].map((n) => TEXTS.pl.votes(n)).join()"), "1 głos,3 głosy,5 głosów,12 głosów,22 głosy", "polacco");
  equal(await page.evaluate("[1, 3, 11, 21, 25].map((n) => TEXTS.uk.votes(n)).join()"), "1 голос,3 голоси,11 голосів,21 голос,25 голосів", "ucraino");
  equal(await page.evaluate("[1, 2, 19, 20, 101].map((n) => TEXTS.ro.votes(n)).join()"), "1 vot,2 voturi,19 voturi,20 de voturi,101 voturi", "romeno");
  const root = page.url().split("/?")[0];
  await page.goto(root + "/door?k=chiave");
  await sameTexts(page, "TEXTS");
  await sameTexts(page, "CARD_TEXTS");
  for (const path of ["/recap?k=chiave", "/souvenir?k=chiave", "/book?k=chiave", "/wall?k=chiave"]) { await page.goto(root + path); await sameTexts(page, "TEXTS"); }
});

test("calendario: stesse voci in tutte le lingue", async (page) => sameTexts(page, "TEXTS"), { tv: { calendar: calendar() } });

// Ogni lingua sul suo telefono: la pagina la riconosce e nessun testo esce dallo schermo più stretto.
for (const [locale, code] of [["de-DE", "de"], ["pt-BR", "pt"], ["ro-RO", "ro"], ["pl-PL", "pl"], ["uk-UA", "uk"], ["zh-CN", "zh"], ["ja-JP", "en"]]) {
  test("lingua " + locale, async (page, tv) => {
    tv.party.features.arrivals = true;
    tv.party.recap = true;
    tv.party.souvenir = true;
    tv.party.book = true;
    const root = page.url().split("/?")[0];
    for (const path of ["/?k=chiave", "/door?k=chiave", "/door?k=chiave&cartoncini=1", "/recap?k=chiave", "/souvenir?k=chiave", "/book?k=chiave", "/wall?k=chiave"]) {
      await page.goto(root + path);
      equal(await page.evaluate("document.documentElement.lang"), code, path);
      await page.waitForTimeout(700);
      const wide = await page.evaluate("document.documentElement.scrollWidth - document.documentElement.clientWidth");
      if (wide > 0) throw new Error(path + ": esce di " + wide + " punti");
      if (!path.startsWith("/wall")) { await tidy(page, path); await legible(page, path); }
      if (process.env.SHOTS) await page.screenshot({ path: process.env.SHOTS + "/" + code + "-" + path.replace(/\W+/g, "_") + ".png", fullPage: true });
      if (path !== "/?k=chiave") continue;
      await decorate(page, 1200, 900);
      await page.click("#editorFrames button:nth-of-type(2)");
      const out = await page.evaluate("document.getElementById('editor').scrollWidth - document.getElementById('editor').clientWidth");
      if (out > 0) throw new Error("editor: esce di " + out + " punti");
      await tidy(page, "editor");
      if (process.env.SHOTS) await page.screenshot({ path: process.env.SHOTS + "/" + code + "-editor.png" });
    }
  }, { locale, viewport: { width: 340, height: 700 } });
}

const PHONES = { iphone: devices["iPhone 15"].userAgent, android: devices["Pixel 7"].userAgent };

async function check(browser, { name, run, options, phone }) {
  const tv = Object.assign(freshTv(), options.tv || {});
  const server = tvServer(tv);
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const context = await browser.newContext({ userAgent: PHONES[phone], locale: options.locale || "it-IT", viewport: options.viewport || { width: 390, height: 844 }, timezoneId: "Europe/Rome" });
  const page = await context.newPage();
  const errors = [];
  page.on("pageerror", (error) => errors.push(String(error)));
  page.on("console", (message) => { if (message.type() === "error" && /Content Security Policy/.test(message.text())) errors.push(message.text()); });
  if (options.clock) await page.clock.install({ time: new Date(options.clock + "+01:00") });
  if (options.storage) await page.addInitScript((storage) => { if (!sessionStorage.getItem("pronto")) { sessionStorage.setItem("pronto", "1"); for (const key of Object.keys(storage)) localStorage.setItem(key, storage[key]); } }, options.storage);
  let passed = true;
  try {
    await page.goto("http://127.0.0.1:" + server.address().port + (options.path || "/?k=chiave"));
    if (options.clock) await page.clock.resume();
    await run(page, tv);
    if (errors.length) throw new Error("errori nella pagina: " + errors.join(" | "));
    console.log("ok      " + name);
  } catch (error) {
    passed = false;
    console.log("FALLITA " + name + " (" + phone + ")" + "\n        " + error.message + (errors.length ? "\n        " + errors.join("\n        ") : ""));
  }
  await context.close();
  server.closeAllConnections();
  server.close();
  return passed;
}

(async () => {
  const browser = await chromium.launch();
  tests.forEach((one, index) => {
    one.phone = one.options.phone || process.env.TELEFONO || (index % 2 ? "android" : "iphone");
  });
  const waiting = tests.filter(({ name }) => !process.argv[2] || name.includes(process.argv[2]));
  let failed = 0;
  // Otto alla volta: quasi tutto il tempo è attesa dei giri della pagina.
  await Promise.all(Array.from({ length: 8 }, async () => {
    while (waiting.length) if (!await check(browser, waiting.shift())) failed++;
  }));
  await browser.close();
  console.log(failed ? failed + " prove fallite" : "Tutte le prove superate");
  process.exit(failed ? 1 : 0);
})();
