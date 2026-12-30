/// Aspetto delle pagine piccole servite ai telefoni (avvisi, collegamenti scaduti): Ora blu, o Cinema dove il
/// browser è Safari per iPhone. Uguale a `SMALL_PAGE_STYLE` in `LocalHttpServer.kt`.
let smallPageStyle = ":root{color-scheme:dark;" +
    "--b:#0d1530;--c:#303d77;--l:#4f5f9c;--f:#fff9f0;--m:#cfd7f0;--a:#78c2ff;--o:#0d1530;--k:#5fddb4;--e:#ff9fa8;--r:18px}" +
    "@supports(-webkit-touch-callout:none){:root{--b:#17100c;--c:#40322a;--l:transparent;--f:#fff;--m:#dedae0;--a:#fff;--o:#14100c;--k:#7df09a;--e:#ffb3b6;--r:28px}}" +
    "html{background:var(--b)}" +
    "body{box-sizing:border-box;min-height:100vh;margin:0;padding:68px 20px 32px;font:17px/1.5 system-ui,-apple-system,sans-serif;color:var(--f);" +
    "background:radial-gradient(circle at 16px 17px,#bfa2ff 4px,#bfa2ff33 5px 9px,transparent 10px)," +
    "radial-gradient(circle at 49px 26px,#ffc145 4px,#ffc14533 5px 9px,transparent 10px)," +
    "radial-gradient(circle at 82px 29px,#5fddb4 4px,#5fddb433 5px 9px,transparent 10px)," +
    "radial-gradient(circle at 115px 26px,#78c2ff 4px,#78c2ff33 5px 9px,transparent 10px)," +
    "radial-gradient(circle at 148px 17px,#ff8db8 4px,#ff8db833 5px 9px,transparent 10px)," +
    "linear-gradient(#0a1026,#16204a 62%,#29295c);background-size:165px 44px,165px 44px,165px 44px,165px 44px,165px 44px,auto;background-repeat:repeat-x,repeat-x,repeat-x,repeat-x,repeat-x,no-repeat;background-position:50% 0}" +
    "@supports(-webkit-touch-callout:none){body{padding-top:40px;background:radial-gradient(130% 56% at 50% 0,#5a3418,transparent) no-repeat}}" +
    "main{max-width:420px;margin:0 auto}" +
    "h1{font-size:1.8rem;line-height:1.2;margin:.2em 0 .5em}" +
    "p{color:var(--m)}"
