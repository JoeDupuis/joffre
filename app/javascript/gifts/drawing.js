const BOW = `<div class="gift-bow"><svg viewBox="-60 -42 120 84"><g stroke="#17191d" stroke-width="3" stroke-linejoin="round">
  <path class="fold" d="M-4 4L-30 38L-20 36L-15 41L4 8Z"/><path class="fold" d="M4 4L30 38L20 36L15 41L-4 8Z"/>
  <path class="loop -left" d="M0 0C-18 -34 -54 -36 -55 -10C-56 14 -22 14 0 0Z"/><path class="loop -right" d="M0 0C18 -34 54 -36 55 -10C56 14 22 14 0 0Z"/>
  <path class="fold" d="M-12 -4C-24 -20 -42 -20 -43 -9C-43 1 -26 3 -12 -4Z"/><path class="fold" d="M12 -4C24 -20 42 -20 43 -9C43 1 26 3 12 -4Z"/>
  <rect class="loop" x="-10" y="-11" width="20" height="21" rx="6"/></g></svg></div>`

export const RIBBONS = `<i class="gift-ribbon -across"></i><i class="gift-ribbon -down"></i>${BOW}`

export function presentsOn() {
  return document.body.matches("[data-look~=presents]")
}
