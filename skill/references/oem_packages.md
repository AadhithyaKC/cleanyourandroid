# Cross-OEM Telemetry, Tracker, Ad & Lock-Screen Magazine Packages

Filter `adb shell pm list packages -e` against the matching vendor block below. Always verify before removing.

## Universal / Cross-Brand Bloat & Trackers
- Meta background stubs: `com.facebook.services`, `com.facebook.system`, `com.facebook.appmanager`, `com.facebook.katana`
- Lock Screen Ads (Glance): `com.glance.internet`, `com.glance.lockscreenM`
- Digital Wellbeing (optional RAM saver): `com.google.android.apps.wellbeing`
- Google Ad Services / Telemetry: `com.google.android.adservices.api`, `com.google.mainline.adservices`

## Oppo / Realme / OnePlus (ColorOS / Realme UI / OxygenOS / HeyTap)
- Lock Screen Magazine: `com.heytap.pictorial`
- HeyTap Ads, Browser, Cloud & Store: `com.heytap.browser`, `com.heytap.themestore`, `com.heytap.cloud`, `com.heytap.music`, `com.heytap.mcs`, `com.heytap.openid`, `com.heytap.usercenter`, `com.heytap.habit.analysis`, `com.heytap.datamigration`, `com.heytap.cast`
- Analytics, Crash & Profiling Daemons: `com.nearme.statistics.rom`, `com.nearme.atlas`, `com.oppo.atlas`, `com.oplus.crashbox`, `com.oplus.onetrace`, `com.coloros.logkit`, `com.oppo.qualityprotect`, `com.coloros.deepthinker`, `com.coloros.athena`, `com.oppo.oppopowermonitor`, `com.oplus.postmanservice`, `com.oppo.lfeh`
- Non-Essential Utilities: `com.oppo.quicksearchbox`, `com.coloros.oshare`, `com.coloros.karaoke`, `com.coloros.focusmode`, `com.coloros.childrenspace`, `com.realme.wellbeing`, `com.realme.movieshot`, `com.oppo.operationManual`, `com.oppoex.afterservice`, `com.coloros.healthcheck`, `com.coloros.healthservice`, `com.coloros.wifibackuprestore`, `com.coloros.apprecover`, `android.autoinstalls.config.oppo`

## Xiaomi / Redmi / POCO (MIUI / HyperOS)
- MSA (MIUI System Ads) & Analytics: `com.miui.msa.global`, `com.miui.analytics`, `com.miui.daemon`, `com.xiaomi.joyose`, `com.miui.bugreport`, `com.miui.miservice`
- Lock Screen Wallpaper Carousel: `com.miui.android.fashiongallery`
- Bloat & Telemetry Apps: `com.miui.hybrid`, `com.miui.hybrid.accessory`, `com.mi.globalbrowser`, `com.miui.player`, `com.miui.videoplayer`, `com.xiaomi.mipicks`, `com.xiaomi.glgm`, `com.miui.yellowpage`, `com.miui.cloudservice`, `com.miui.cloudbackup`

## Samsung (One UI)
- Telemetry, Diagnostics & Ads: `com.samsung.android.da.daagent`, `com.samsung.android.rubin.app`, `com.samsung.android.diagnostics`, `com.samsung.android.mapsagent`, `com.sec.android.diagmonagent`, `com.samsung.android.app.spage` (Samsung Free / Discover), `com.samsung.android.game.gamehome`, `com.samsung.android.game.gametools`, `com.samsung.android.aremoji`, `com.samsung.android.bixby.agent`, `com.samsung.android.app.tips`

## Vivo / iQOO (Funtouch OS / OriginOS)
- Ads, Browser & Telemetry: `com.vivo.browser`, `com.vivo.appstore`, `com.vivo.assistant`, `com.vivo.abe`, `com.vivo.pem`, `com.vivo.pushservice`, `com.bbk.iqoo.logsystem`, `com.vivo.magazine` (Lock Screen Magazine), `com.vivo.gamespace`

## Motorola (MyUX / Hello UI)
- Telemetry & Moto Bloat: `com.motorola.ccc.devicemanagement`, `com.motorola.ccc.mainplm`, `com.motorola.ccc.notification`, `com.motorola.inappreview`, `com.motorola.genie`, `com.motorola.demo`, `com.motorola.brapps`
