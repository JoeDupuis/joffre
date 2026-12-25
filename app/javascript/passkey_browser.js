const INSIDE_ANOTHER_APP = /FBAN|FBAV|FB_IAB|Instagram/
const ANDROID_WEB_VIEW = /; wv\)/
const PHONE = /iPhone|iPad|Android/

const onPhone = PHONE.test(navigator.userAgent)

const supported = Boolean(window.PublicKeyCredential && navigator.credentials) && !INSIDE_ANOTHER_APP.test(navigator.userAgent)

const onAndroid = /Android/.test(navigator.userAgent)

const insideOurIphoneApp = Boolean(window.webkit?.messageHandlers?.joffreApp)

const iphoneAppOpensLinks = insideOurIphoneApp && Boolean(window.joffreAlerts?.openSettings)

export const emailWanted = onAndroid && window.joffreApp ? "link" : iphoneAppOpensLinks ? "both" : "code"

export const insideAndroidApp = onAndroid && !window.joffreApp && (ANDROID_WEB_VIEW.test(navigator.userAgent) || INSIDE_ANOTHER_APP.test(navigator.userAgent))

export const insideIphoneApp = /iPhone|iPad/.test(navigator.userAgent) && INSIDE_ANOTHER_APP.test(navigator.userAgent)

export async function canMakePasskeys() {
  if (!supported) return false

  try {
    return await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable()
  } catch {
    return false
  }
}

export async function canUsePasskeys() {
  return onPhone ? canMakePasskeys() : supported
}
