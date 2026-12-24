package io.dupuis.joffre

import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import androidx.navigation.NavOptions
import androidx.navigation.navOptions
import dev.hotwire.core.turbo.config.PathConfigurationProperties
import dev.hotwire.core.turbo.visit.VisitAction
import dev.hotwire.navigation.destinations.HotwireDestinationDeepLink
import dev.hotwire.navigation.fragments.HotwireWebFragment

@HotwireDestinationDeepLink(uri = "hotwire://fragment/page")
class PageFragment : HotwireWebFragment() {
    private val nativeMoves get() = (activity as? TurboActivity)?.nativeMoves == true

    override fun onCreateView(inflater: LayoutInflater, container: ViewGroup?, savedInstanceState: Bundle?): View? =
        inflater.inflate(R.layout.fragment_page, container, false)

    override fun customNavigationOptions(
        newLocation: String,
        newPathProperties: PathConfigurationProperties,
        action: VisitAction
    ): NavOptions? {
        if (nativeMoves) return null

        return navOptions {
            anim {
                enter = 0
                exit = 0
                popEnter = 0
                popExit = 0
            }
        }
    }
}
