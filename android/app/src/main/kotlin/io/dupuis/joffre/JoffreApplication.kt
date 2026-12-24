package io.dupuis.joffre

import android.app.Application
import android.content.Context
import dev.hotwire.core.config.Hotwire
import dev.hotwire.core.logging.HotwireLogLevel
import dev.hotwire.core.turbo.config.PathConfiguration
import dev.hotwire.core.turbo.webview.HotwireWebView
import dev.hotwire.navigation.config.defaultFragmentDestination
import dev.hotwire.navigation.config.registerFragmentDestinations

class JoffreApplication : Application() {
    override fun onCreate() {
        super.onCreate()

        Hotwire.defaultFragmentDestination = PageFragment::class
        Hotwire.registerFragmentDestinations(PageFragment::class)
        Hotwire.config.webViewDebuggingEnabled = BuildConfig.DEBUG
        Hotwire.config.webAuthenticationEnabled = true
        Hotwire.config.logger.logLevel = if (BuildConfig.DEBUG) HotwireLogLevel.DEBUG else HotwireLogLevel.NONE
        Hotwire.config.makeCustomWebView = { context: Context ->
            HotwireWebView(context).apply { settings.mediaPlaybackRequiresUserGesture = false }
        }
        Hotwire.loadPathConfiguration(this, PathConfiguration.Location(assetFilePath = "path-configuration.json"))
    }
}
