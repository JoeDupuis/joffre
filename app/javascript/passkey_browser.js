const INSIDE_ANOTHER_APP = /FBAN|FBAV|FB_IAB|Instagram/

export function canUsePasskeys() {
  return Boolean(window.PublicKeyCredential && navigator.credentials) && !INSIDE_ANOTHER_APP.test(navigator.userAgent)
}
