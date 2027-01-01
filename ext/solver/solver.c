#include <stdint.h>
#include <string.h>

#define SLOTS (1u << 20)

typedef struct { uint32_t hands[4]; int lead, count, trick[4]; } State;
typedef struct { uint64_t key; uint32_t stamp; int8_t low, high; } Slot;

static Slot table[SLOTS];
static uint32_t stamp;
static int trump;

static int worth(int card) { return card == 24 ? 5 : card == 16 ? -3 : 0; }

static int strength(int card, int led) {
  return card >> 3 == trump ? 16 + (card & 7) : card >> 3 == led ? 8 + (card & 7) : 0;
}

static uint64_t key_of(const State *s) {
  uint64_t a = (uint64_t)s->hands[0] * 0x9E3779B97F4A7C15ull;
  for (int i = 1; i < 4; i++) a = (a ^ (a >> 29) ^ s->hands[i]) * 0xBF58476D1CE4E5B9ull;
  a ^= (uint64_t)(s->lead + 1) * 0x94D049BB133111EBull;
  return a ? a : 1;
}

static uint32_t legal(const State *s, int seat) {
  uint32_t hand = s->hands[seat];
  if (s->count) {
    uint32_t following = hand & (0xFFu << (s->trick[0] >> 3 << 3));
    if (following) return following;
  }
  return hand;
}

static int search(State s, int alpha, int beta) {
  if (s.count == 4) {
    int best = 0, pot = 1;
    for (int i = 1; i < 4; i++) if (strength(s.trick[i], s.trick[0] >> 3) > strength(s.trick[best], s.trick[0] >> 3)) best = i;
    for (int i = 0; i < 4; i++) pot += worth(s.trick[i]);
    int winner = (s.lead + best) & 3;
    int gain = (winner & 1) ? pot : 0;
    s.lead = winner;
    s.count = 0;
    if (!s.hands[winner]) return gain;
    return gain + search(s, alpha - gain, beta - gain);
  }

  int seat = (s.lead + s.count) & 3;
  Slot *slot = 0;
  uint64_t key = 0;
  int first_alpha = alpha, first_beta = beta;
  if (!s.count) {
    key = key_of(&s);
    slot = &table[key & (SLOTS - 1)];
    if (slot->stamp == stamp && slot->key == key) {
      if (slot->low >= beta) return slot->low;
      if (slot->high <= alpha) return slot->high;
      if (slot->low == slot->high) return slot->low;
      if (slot->low > alpha) alpha = slot->low;
      if (slot->high < beta) beta = slot->high;
    }
  }

  uint32_t cards = legal(&s, seat);
  int ours = seat & 1;
  int best = ours ? -99 : 99;
  uint32_t live = s.hands[0] | s.hands[1] | s.hands[2] | s.hands[3];
  for (int i = 0; i < s.count; i++) live |= 1u << s.trick[i];
  int last = -1;
  for (int card = 31; card >= 0; card--) {
    if (!(cards >> card & 1)) continue;
    if (last >= 0 && last >> 3 == card >> 3 && !worth(card) && !worth(last) && !(live & ((1u << last) - (2u << card)))) { last = card; continue; }
    last = card;
    State next = s;
    next.hands[seat] ^= 1u << card;
    next.trick[next.count++] = card;
    int value = search(next, alpha, beta);
    if (ours) { if (value > best) best = value; if (value > alpha) alpha = value; }
    else { if (value < best) best = value; if (value < beta) beta = value; }
    if (alpha >= beta) break;
  }

  if (slot) {
    if (slot->stamp != stamp || slot->key != key) { slot->stamp = stamp; slot->key = key; slot->low = -50; slot->high = 50; }
    if (best <= first_alpha) { if (best < slot->high) slot->high = (int8_t)best; }
    else if (best >= first_beta) { if (best > slot->low) slot->low = (int8_t)best; }
    else slot->low = slot->high = (int8_t)best;
  }
  return best;
}

int joffre_solve(int trump_suit, int lead, int count, const int *trick, const uint32_t *hands, int *values) {
  State s;
  trump = trump_suit;
  if (++stamp == 0) { memset(table, 0, sizeof table); stamp = 1; }
  s.lead = lead;
  s.count = count;
  for (int i = 0; i < 4; i++) { s.hands[i] = hands[i]; s.trick[i] = i < count ? trick[i] : 0; }
  int seat = (lead + count) & 3;
  uint32_t cards = legal(&s, seat);
  for (int card = 0; card < 32; card++) {
    values[card] = -100;
    if (!(cards >> card & 1)) continue;
    State next = s;
    next.hands[seat] ^= 1u << card;
    next.trick[next.count++] = card;
    values[card] = search(next, -60, 60);
  }
  return 0;
}
