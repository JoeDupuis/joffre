package io.dupuis.joffre

import android.content.Intent
import android.os.Bundle
import android.view.View
import androidx.activity.enableEdgeToEdge
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import dev.hotwire.navigation.activities.HotwireActivity
import dev.hotwire.navigation.navigator.NavigatorConfiguration

class TurboActivity : HotwireActivity() {
    val nativeMoves get() = intent.getBooleanExtra(NATIVE_MOVES, false)

    override fun navigatorConfigurations() = listOf(
        NavigatorConfiguration(
            name = "main",
            startLocation = "${BuildConfig.SITE}/",
            navigatorHostId = R.id.navigator_host
        )
    )

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_turbo)
        ViewCompat.setOnApplyWindowInsetsListener(findViewById<View>(R.id.navigator_host)) { view, insets ->
            val room = insets.getInsets(
                WindowInsetsCompat.Type.systemBars() or
                    WindowInsetsCompat.Type.displayCutout() or
                    WindowInsetsCompat.Type.ime()
            )
            view.setPadding(room.left, room.top, room.right, room.bottom)
            WindowInsetsCompat.CONSUMED
        }
    }

    override fun onNavigatorReady(navigator: dev.hotwire.navigation.navigator.Navigator) {
        intent.data?.let { navigator.route(it.toString()) }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.data?.let { delegate.currentNavigator?.route(it.toString()) }
    }

    companion object {
        const val NATIVE_MOVES = "native_moves"
    }
}
