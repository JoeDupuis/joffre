package io.dupuis.joffre

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.pm.PackageManager
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.provider.MediaStore
import android.provider.Settings
import android.view.HapticFeedbackConstants
import android.view.View
import android.webkit.CookieManager
import android.webkit.PermissionRequest
import android.webkit.RenderProcessGoneDetail
import android.webkit.ValueCallback
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import android.widget.TextView
import androidx.activity.OnBackPressedCallback
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.core.content.edit
import androidx.core.graphics.ColorUtils
import androidx.core.graphics.toColorInt
import androidx.core.net.toUri
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.isVisible
import androidx.core.view.updateLayoutParams
import androidx.lifecycle.Lifecycle
import androidx.webkit.JavaScriptReplyProxy
import androidx.webkit.WebSettingsCompat
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import com.google.android.material.bottomnavigation.BottomNavigationView
import org.json.JSONObject
import java.io.File
import java.util.Locale

class MainActivity : AppCompatActivity() {
    private val site = BuildConfig.SITE.toUri()
    private val tabPaths = mapOf(
        R.id.tab_home to "/",
        R.id.tab_games to "/games",
        R.id.tab_friends to "/friendships",
        R.id.tab_settings to "/settings"
    )

    private val tabNames = mapOf(
        R.id.tab_home to R.string.tab_home,
        R.id.tab_games to R.string.tab_games,
        R.id.tab_friends to R.string.tab_friends,
        R.id.tab_settings to R.string.tab_settings
    )

    private lateinit var pageHolder: FrameLayout
    private lateinit var tabs: BottomNavigationView
    private lateinit var topStrip: View
    private lateinit var bottomStrip: View
    private lateinit var cover: View
    private lateinit var offline: View
    private var page: WebView? = null
    private var address = BuildConfig.SITE + "/"
    private var pageReady = false
    private var wall = 0
    private var felt = 0
    private var language: String? = null
    private var failed = false
    private val hearsPage by lazy {
        WebViewFeature.isFeatureSupported(WebViewFeature.WEB_MESSAGE_LISTENER) &&
            WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)
    }
    private var crashes = 0
    private var openedAt = 0L

    private val tellPage: (String) -> Unit = { page?.evaluateJavascript("window.dispatchEvent(new Event('joffre:$it'))", null) ?: endCall() }

    private var pendingMedia: PermissionRequest? = null
    private var pendingFiles: ValueCallback<Array<Uri>>? = null
    private var photo: Uri? = null

    private val askForMedia = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        pendingMedia?.let(::answerMedia)
        pendingMedia = null
    }
    private val askForCamera = registerForActivityResult(ActivityResultContracts.RequestPermission()) { allowed ->
        if (allowed) openCamera() else choosePhoto()
    }
    private var pendingAlerts: (() -> Unit)? = null
    private val askForAlerts = registerForActivityResult(ActivityResultContracts.RequestPermission()) {
        val answered = pendingAlerts
        pendingAlerts = null
        answered?.invoke()
    }
    private val takePhoto = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        answerFiles(photo?.takeIf { result.resultCode == Activity.RESULT_OK }?.let { arrayOf(it) })
    }
    private val chooseFile = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        answerFiles(WebChromeClient.FileChooserParams.parseResult(result.resultCode, result.data))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT), SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT))
        super.onCreate(savedInstanceState)
        keepPhonesUpright(resources.configuration)
        setContentView(R.layout.activity_main)

        pageHolder = findViewById(R.id.page_holder)
        tabs = findViewById(R.id.tabs)
        bottomStrip = findViewById(R.id.bottom_strip)
        cover = findViewById(R.id.cover)
        offline = findViewById(R.id.offline)

        topStrip = findViewById(R.id.top_strip)
        wall = getColor(R.color.yellow)
        felt = getColor(R.color.teal)
        getPreferences(MODE_PRIVATE).getString(LANGUAGE, null)?.let(::speak)
        ViewCompat.setOnApplyWindowInsetsListener(findViewById(R.id.screen)) { _, insets ->
            val room = insets.getInsets(
                WindowInsetsCompat.Type.systemBars() or
                    WindowInsetsCompat.Type.displayCutout() or
                    WindowInsetsCompat.Type.ime()
            )
            topStrip.updateLayoutParams { height = room.top }
            bottomStrip.updateLayoutParams { height = room.bottom }
            listOf(pageHolder, tabs).forEach { view ->
                view.updateLayoutParams<FrameLayout.LayoutParams> { setMargins(room.left, if (view == tabs) 0 else room.top, room.right, room.bottom) }
            }
            WindowInsetsCompat.CONSUMED
        }
        ViewCompat.setOnApplyWindowInsetsListener(tabs) { _, insets -> insets }

        tabs.setOnItemSelectedListener { item ->
            tabs.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
            visit(tabPaths.getValue(item.itemId))
            false
        }
        findViewById<View>(R.id.retry).setOnClickListener {
            crashes = 0
            if (page == null) openPage() else load(address)
        }
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() = goBack()
        })

        val reopened = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        address = savedInstanceState?.getString(ADDRESS)
            ?: intent.data?.takeIf { !reopened }?.let(::pageFor)
            ?: address
        Alerts.moved = { page?.evaluateJavascript("window.dispatchEvent(new Event('joffre:alerts'))", null) }
        Alerts.renew(this)
        CallService.tellPage = tellPage
        openPage()
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        keepPhonesUpright(newConfig)
    }

    private fun keepPhonesUpright(configuration: Configuration) {
        requestedOrientation = if (configuration.smallestScreenWidthDp < 600) {
            ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        } else {
            ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = intent.data ?: return
        if (pageFor(link) != null) visit(placeOf(link))
    }

    override fun onResume() {
        super.onResume()
        if (page == null && !offline.isVisible) openPage()
        CallService.start(this)
    }

    override fun onStop() {
        super.onStop()
        CookieManager.getInstance().flush()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString(ADDRESS, address)
    }

    override fun onDestroy() {
        if (isFinishing) Alerts.moved = null
        dropPage()
        if (CallService.tellPage === tellPage) CallService.tellPage = null
        super.onDestroy()
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun openPage() {
        val view = WebView(this)
        WebView.setWebContentsDebuggingEnabled(BuildConfig.DEBUG)
        view.setBackgroundColor(getColor(R.color.teal))
        view.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            mediaPlaybackRequiresUserGesture = false
        }
        if (WebViewFeature.isFeatureSupported(WebViewFeature.WEB_AUTHENTICATION)) {
            WebSettingsCompat.setWebAuthenticationSupport(view.settings, WebSettingsCompat.WEB_AUTHENTICATION_SUPPORT_FOR_APP)
        }
        view.webViewClient = PageClient()
        view.webChromeClient = PagePrompts()

        val origins = setOf(BuildConfig.SITE)
        if (hearsPage) {
            WebViewCompat.addWebMessageListener(view, "joffreApp", origins) { _, message, _, mainFrame, reply ->
                if (mainFrame) message.data?.let { hear(JSONObject(it), reply) }
            }
            val script = resources.openRawResource(R.raw.page).bufferedReader().use { it.readText() }
            WebViewCompat.addDocumentStartJavaScript(view, script, origins)
        }

        page = view
        openedAt = SystemClock.elapsedRealtime()
        pageHolder.addView(view, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT))
        load(address)
    }

    private fun dropPage() {
        endCall()
        page?.let {
            pageHolder.removeView(it)
            it.destroy()
        }
        page = null
        pageReady = false
    }

    private fun load(url: String) {
        address = url
        failed = false
        cover.animate().cancel()
        cover.alpha = 1f
        cover.isVisible = true
        offline.isVisible = false
        page?.loadUrl(url)
    }

    private fun visit(path: String, action: String = "advance") {
        if (!pageReady) return load(BuildConfig.SITE + path)

        if (placeOf(address.toUri()) == path && action == "advance") {
            page?.evaluateJavascript("window.scrollTo({ top: 0, behavior: 'smooth' })", null)
        } else {
            page?.evaluateJavascript("Turbo.visit(${JSONObject.quote(path)}, { action: '$action' })", null)
        }
    }

    private fun placeOf(link: Uri) = listOfNotNull(link.encodedPath, link.encodedQuery).joinToString("?")

    private fun goBack() {
        val history = page?.copyBackForwardList()
        val previous = history?.takeIf { it.currentIndex > 0 }?.getItemAtIndex(history.currentIndex - 1)?.url?.toUri()
        when {
            offline.isVisible || leavesFrom(address.toUri()) -> moveTaskToBack(true)
            !pageReady -> if (page?.canGoBack() == true) page?.goBack() else load(BuildConfig.SITE + "/")
            previous == null || !ours(previous) || signsIn(previous) -> visit("/", "replace")
            else -> page?.evaluateJavascript("history.back()", null)
        }
    }

    private fun leavesFrom(place: Uri) = place.path == "/" || place.path == "/session/new"

    private fun signsIn(place: Uri) =
        listOf("/session", "/sign", "/passkeys").any { place.path.orEmpty().startsWith(it) }

    private fun pageFor(link: Uri) =
        if (ours(link) || link.scheme == "https" && link.authority == FORMER_HOST) BuildConfig.SITE + placeOf(link) else null

    private fun ours(place: Uri) = place.scheme == site.scheme && place.authority == site.authority

    private fun hear(message: JSONObject, reply: JavaScriptReplyProxy) {
        when (message.getString("kind")) {
            "screen" -> {
                if (failed) return
                pageReady = true
                speak(message.optString("language"))
                paint(message)
                showScreen(message.getString("path"), message.getBoolean("tabs"), message.getBoolean("table"))
            }
            "share" -> share(message.optString("title"), listOf(message.optString("text"), message.optString("url")).filter(String::isNotBlank).joinToString("\n"))
            "alert settings" -> openAlertSettings()
            "call" -> showCall(message.optJSONObject("alert"))
            "seen" -> Alerts.clear(this, message.getString("tag"))
            "alerts" -> answerAlerts(message.getString("action"), message.getString("key")) { permission, subscription ->
                reply.postMessage(
                    JSONObject()
                        .put("id", message.getInt("id"))
                        .put("permission", permission)
                        .put("subscription", subscription ?: JSONObject.NULL)
                        .toString()
                )
            }
        }
    }

    private fun endCall() {
        if (CallService.tellPage === tellPage) CallService.stop(this)
    }

    private fun showCall(alert: JSONObject?) {
        if (alert == null) return endCall()

        CallService.show(this, alert, watching = lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED))
        sayIfCallsCanAsk()
        askToShowCalls()
    }

    private fun sayIfCallsCanAsk() {
        page?.evaluateJavascript("if (window.joffreCall) window.joffreCall.asks = ${CallService.canAsk(this)}", null)
    }

    private fun askToShowCalls() {
        val asked = getPreferences(MODE_PRIVATE).getBoolean(ASKED_FOR_CALLS, false)
        if (asked || pendingAlerts != null || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU || has(Manifest.permission.POST_NOTIFICATIONS)) return
        if (!lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) return

        pendingAlerts = {
            if (canExplainAlerts()) getPreferences(MODE_PRIVATE).edit { putBoolean(ASKED_FOR_CALLS, true) }
            CallService.refresh(this)
            sayIfCallsCanAsk()
        }
        askForAlerts.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    private fun answerAlerts(action: String, key: String, answer: (String, JSONObject?) -> Unit) {
        when (action) {
            "enable" -> allowAlerts { blocked ->
                if (alertsAllowed()) {
                    Alerts.enable(this, key) { answer("granted", it) }
                } else {
                    answer(if (blocked) "denied" else "default", null)
                }
            }
            "disable" -> {
                Alerts.disable(this)
                answer(alertsPermission(), null)
            }
            else -> answer(alertsPermission(), Alerts.subscription(this))
        }
    }

    private fun allowAlerts(then: (Boolean) -> Unit) {
        if (alertsAllowed() || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return then(true)

        val asking = pendingAlerts != null
        val refusedBefore = canExplainAlerts()
        val askedAt = SystemClock.elapsedRealtime()
        pendingAlerts = {
            val noPrompt = SystemClock.elapsedRealtime() - askedAt < PROMPT_TAKES
            then(noPrompt || refusedBefore && !canExplainAlerts())
        }
        if (!asking) askForAlerts.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    private fun openAlertSettings() {
        try {
            startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
        } catch (_: ActivityNotFoundException) {
            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, "package:$packageName".toUri()))
        }
    }

    private fun alertsAllowed() = NotificationManagerCompat.from(this).areNotificationsEnabled() && !Alerts.silenced(this)

    private fun alertsPermission() = if (alertsAllowed()) "granted" else "default"

    private fun canExplainAlerts() =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)

    private fun showScreen(path: String, showTabs: Boolean, table: Boolean = false) {
        tabPaths.entries.find { it.value == path }?.let { tabs.menu.findItem(it.key).isChecked = true }
        bottomStrip.setBackgroundColor(if (showTabs) getColor(R.color.cream) else if (table) wall else felt)
        if (showTabs) tabs.isVisible = true
        tabs.animate()
            .translationY(if (showTabs) 0f else (tabs.height + bottomStrip.height).toFloat())
            .setDuration(TABS_MOVE)
            .withEndAction { if (!showTabs) tabs.visibility = View.INVISIBLE }
    }

    private fun paint(message: JSONObject) {
        wall = colorIn(message, "wall") ?: getColor(R.color.yellow)
        felt = colorIn(message, "felt") ?: getColor(R.color.teal)
        topStrip.setBackgroundColor(wall)
        page?.setBackgroundColor(felt)
        WindowCompat.getInsetsController(window, topStrip).isAppearanceLightStatusBars = ColorUtils.calculateLuminance(wall) > DARK
        tabs.itemActiveIndicatorColor = ColorStateList.valueOf(colorIn(message, "mark") ?: getColor(R.color.yellow))
        val chosen = intArrayOf(android.R.attr.state_checked)
        val tint = ColorStateList(arrayOf(chosen, intArrayOf()), intArrayOf(felt, getColor(R.color.quiet)))
        tabs.itemIconTintList = tint
        tabs.itemTextColor = tint
    }

    private fun colorIn(message: JSONObject, name: String) =
        message.optString(name).takeIf { HEX.matches(it) }?.toColorInt()

    private fun speak(wanted: String) {
        if (wanted.isEmpty() || wanted == language) return

        language = wanted
        getPreferences(MODE_PRIVATE).edit { putString(LANGUAGE, wanted) }
        val words = createConfigurationContext(Configuration(resources.configuration).apply { setLocale(Locale.forLanguageTag(wanted)) })
        tabNames.forEach { (tab, name) -> tabs.menu.findItem(tab).title = words.getString(name) }
        findViewById<TextView>(R.id.offline_words).text = words.getString(R.string.offline)
        findViewById<TextView>(R.id.retry).text = words.getString(R.string.retry)
        Alerts.nameChannel(this, words.getString(R.string.alerts))
        CallService.nameChannels(this, words.getString(R.string.calls), words.getString(R.string.call_questions))
    }

    private fun showProblem() {
        failed = true
        pageReady = false
        offline.isVisible = true
        showScreen("", false)
    }

    private fun share(title: String, text: String) {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text).putExtra(Intent.EXTRA_TITLE, title)
        startActivity(Intent.createChooser(send, title))
    }

    private fun answerMedia(request: PermissionRequest) {
        val allowed = request.resources.filter { resource -> permissionFor(resource)?.let(::has) == true }
        if (allowed.isEmpty()) request.deny() else request.grant(allowed.toTypedArray())
    }

    private fun permissionFor(resource: String) = when (resource) {
        PermissionRequest.RESOURCE_AUDIO_CAPTURE -> Manifest.permission.RECORD_AUDIO
        PermissionRequest.RESOURCE_VIDEO_CAPTURE -> Manifest.permission.CAMERA
        else -> null
    }

    private fun has(permission: String) =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

    private fun openCamera() {
        val file = File(cacheDir, "photos/me.jpg").apply {
            parentFile?.mkdirs()
            delete()
        }
        val target = FileProvider.getUriForFile(this, "$packageName.photos", file)
        photo = target
        val camera = Intent(MediaStore.ACTION_IMAGE_CAPTURE)
            .putExtra(MediaStore.EXTRA_OUTPUT, target)
            .putExtra("android.intent.extras.CAMERA_FACING", 1)
            .putExtra("android.intent.extra.USE_FRONT_CAMERA", true)
            .addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
        try {
            takePhoto.launch(camera)
        } catch (_: ActivityNotFoundException) {
            answerFiles(null)
        }
    }

    private fun choosePhoto() {
        try {
            chooseFile.launch(Intent(Intent.ACTION_GET_CONTENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE))
        } catch (_: ActivityNotFoundException) {
            answerFiles(null)
        }
    }

    private fun answerFiles(files: Array<Uri>?) {
        pendingFiles?.onReceiveValue(files)
        pendingFiles = null
    }

    private inner class PageClient : WebViewClient() {
        override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean {
            if (!request.isForMainFrame || ours(request.url)) return false
            pageFor(request.url)?.let {
                load(it)
                return true
            }

            try {
                startActivity(Intent(Intent.ACTION_VIEW, request.url).addCategory(Intent.CATEGORY_BROWSABLE))
            } catch (_: ActivityNotFoundException) {
                return true
            }
            return true
        }

        override fun onPageStarted(view: WebView, url: String, favicon: Bitmap?) {
            pageReady = false
            endCall()
        }

        override fun doUpdateVisitedHistory(view: WebView, url: String, isReload: Boolean) {
            if (ours(url.toUri())) address = url
        }

        override fun onPageCommitVisible(view: WebView, url: String) {
            view.postVisualStateCallback(0, object : WebView.VisualStateCallback() {
                override fun onComplete(requestId: Long) {
                    if (!failed) cover.animate().alpha(0f).setDuration(COVER_FADE).withEndAction { cover.isVisible = false }
                }
            })
        }

        override fun onPageFinished(view: WebView, url: String) {
            if (!hearsPage) pageReady = !failed
        }

        override fun onReceivedError(view: WebView, request: WebResourceRequest, error: WebResourceError) {
            if (request.isForMainFrame) showProblem()
        }

        override fun onReceivedHttpError(view: WebView, request: WebResourceRequest, response: WebResourceResponse) {
            if (!request.isForMainFrame || response.statusCode < 500) return

            val maintenance = response.responseHeaders.orEmpty().keys.any { it.equals("X-Joffre-Maintenance", ignoreCase = true) }
            if (maintenance) showScreen("", false) else showProblem()
        }

        override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
            dropPage()
            crashes = if (SystemClock.elapsedRealtime() - openedAt < CRASHED_SOON) crashes + 1 else 0
            if (crashes > 1) {
                showProblem()
                return true
            }
            if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) openPage()
            return true
        }
    }

    private inner class PagePrompts : WebChromeClient() {
        override fun onPermissionRequest(request: PermissionRequest) {
            val wanted = request.resources.mapNotNull(::permissionFor)
            if (!ours(request.origin) || wanted.isEmpty()) return request.deny()
            if (wanted.all(::has)) return answerMedia(request)

            pendingMedia?.deny()
            pendingMedia = request
            askForMedia.launch(wanted.toTypedArray())
        }

        override fun onPermissionRequestCanceled(request: PermissionRequest) {
            if (pendingMedia == request) pendingMedia = null
        }

        override fun onShowFileChooser(view: WebView, files: ValueCallback<Array<Uri>>, params: FileChooserParams): Boolean {
            answerFiles(null)
            pendingFiles = files
            if (params.isCaptureEnabled) {
                if (has(Manifest.permission.CAMERA)) openCamera() else askForCamera.launch(Manifest.permission.CAMERA)
                return true
            }
            try {
                chooseFile.launch(params.createIntent())
            } catch (_: ActivityNotFoundException) {
                answerFiles(null)
            }
            return true
        }
    }

    companion object {
        private const val FORMER_HOST = "joffre.dupuis.io"
        private const val LANGUAGE = "language"
        private const val ASKED_FOR_CALLS = "asked for calls"
        private const val DARK = 0.3
        private val HEX = Regex("#[0-9a-fA-F]{6}")
        private const val ADDRESS = "address"
        private const val CRASHED_SOON = 20_000L
        private const val PROMPT_TAKES = 400L
        private const val TABS_MOVE = 220L
        private const val COVER_FADE = 180L
    }
}
