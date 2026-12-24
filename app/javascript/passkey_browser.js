const INSIDE_ANOTHER_APP = /FBAN|FBAV|FB_IAB|Instagram/
const ANDROID_WEB_VIEW = /Android.*; wv\)/
const PHONE = /iPhone|iPad|Android/

const onPhone = PHONE.test(navigator.userAgent)

const supported = Boolean(window.PublicKeyCredential && navigator.credentials) && !INSIDE_ANOTHER_APP.test(navigator.userAgent)

export const insideAndroidApp = !window.joffreApp && (ANDROID_WEB_VIEW.test(navigator.userAgent) || (/Android/.test(navigator.userAgent) && INSIDE_ANOTHER_APP.test(navigator.userAgent)))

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
