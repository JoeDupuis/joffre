const INSIDE_ANOTHER_APP = /FBAN|FBAV|FB_IAB|Instagram/
const PHONE = /iPhone|iPad|Android/

export const onPhone = PHONE.test(navigator.userAgent)

const supported = Boolean(window.PublicKeyCredential && navigator.credentials) && !INSIDE_ANOTHER_APP.test(navigator.userAgent)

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
