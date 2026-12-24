package io.dupuis.joffre

import android.net.Uri
import com.google.androidbrowserhelper.trusted.LauncherActivity

class ChromeActivity : LauncherActivity() {
    override fun getLaunchingUrl(): Uri = Uri.parse("${BuildConfig.SITE}/games")
}
