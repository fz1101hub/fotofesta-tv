/// Aspetto delle pagine piccole servite ai telefoni (avvisi, collegamenti scaduti): Ora blu, o Cinema dove il
/// browser è Safari per iPhone. Uguale a `SMALL_PAGE_STYLE` in `LocalHttpServer.kt`.
let smallPageStyle = ":root{color-scheme:dark;" +
    "--b:#0e1431;--c:#272f59;--l:#8791bf;--f:#f1f1ff;--m:#c6cbe6;--a:#8fccff;--o:#00263f;--k:#6fe0bb;--e:#ffb3ba;--r:29px}" +
    "@supports(-webkit-touch-callout:none){:root{--b:#17100c;--c:#40322a;--l:transparent;--f:#fff;--m:#dedae0;--a:#fff;--o:#14100c;--k:#7df09a;--e:#ffb3b6}}" +
    "html{background:var(--b)}" +
    "body{box-sizing:border-box;min-height:100vh;margin:0;padding:40px 20px 32px;font:17px/1.5 system-ui,-apple-system,sans-serif;color:var(--f)}" +
    "@supports(-webkit-touch-callout:none){body{background:radial-gradient(130% 56% at 50% 0,#5a3418,transparent) no-repeat}}" +
    "main{max-width:420px;margin:0 auto}" +
    "h1{font-size:1.9rem;line-height:1.15;letter-spacing:-.015em;margin:.2em 0 .5em}" +
    "p{color:var(--m)}"
