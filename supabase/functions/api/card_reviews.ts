// Spaced review of flashcards (audit row 11). A student's "I know it" / "review again" pick on a
// card is kept with the day the card is due again, so "we'll review them tomorrow" is true.
//
// Leitner boxes: "review again" puts a card in box 1, due tomorrow. "I know it" moves it up one
// box (a new card starts in box 1, so its first "I know it" lands in box 2). Box n is due
// REVIEW_INTERVAL_DAYS[n - 1] days after the pick. Days are the student's local days (YYYY-MM-DD).

import { addDays } from "./profile.ts";

type Json = Record<string, unknown>;

/** Days until a card in box 1..5 is due again. */
export const REVIEW_INTERVAL_DAYS = [1, 3, 7, 14, 30] as const;
export const MAX_BOX = REVIEW_INTERVAL_DAYS.length;

/** What the server keeps per student and card. */
export interface CardReview {
  box: number;
  is_known: boolean;
  due_on: string;
  review_count: number;
}

export class InvalidReview extends Error {}

/** The body of `POST /flashcards/{id}/reviews`: `{ "is_known": true | false }` and nothing else. */
export function parseReviewPick(body: Json): boolean {
  for (const key of Object.keys(body)) {
    if (key !== "is_known") throw new InvalidReview(`Unknown field ${key}`);
  }
  if (typeof body.is_known !== "boolean") throw new InvalidReview("is_known must be true or false");
  return body.is_known;
}

/** The card's review after today's pick, given the one before it (null for a card never reviewed). */
export function nextReview(previous: CardReview | null, isKnown: boolean, today: string): CardReview {
  const box = isKnown ? Math.min(MAX_BOX, Math.max(1, previous?.box ?? 1) + 1) : 1;
  return {
    box,
    is_known: isKnown,
    due_on: addDays(today, REVIEW_INTERVAL_DAYS[box - 1]),
    review_count: (previous?.review_count ?? 0) + 1,
  };
}

/** A card is due on or after its due day; a card never reviewed is new, not due. */
export function isDue(review: Pick<CardReview, "due_on"> | null | undefined, today: string): boolean {
  return !!review && review.due_on <= today;
}

/**
 * The review fields the app gets with each card: `review` (null for a new card) and `is_due`.
 * Only adds fields, so older apps keep working.
 */
export type ReviewedCard = Json & { review: CardReview | null; is_due: boolean };

export function withReview(card: Json, review: CardReview | undefined, today: string): ReviewedCard {
  return {
    ...card,
    review: review
      ? { box: review.box, is_known: review.is_known, due_on: review.due_on, review_count: review.review_count }
      : null,
    is_due: isDue(review, today),
  };
}

/** Due cards first (longest overdue first), then new cards, then cards not due yet; stable otherwise. */
export function deckOrder<T extends { review: { due_on: string } | null; is_due: boolean }>(cards: T[]): T[] {
  const rank = (c: T) => (c.is_due ? 0 : c.review === null ? 1 : 2);
  return cards
    .map((card, index) => ({ card, index }))
    .sort((a, b) => {
      const byRank = rank(a.card) - rank(b.card);
      if (byRank !== 0) return byRank;
      if (a.card.is_due && b.card.is_due) {
        const byDay = a.card.review!.due_on.localeCompare(b.card.review!.due_on);
        if (byDay !== 0) return byDay;
      }
      return a.index - b.index;
    })
    .map(({ card }) => card);
}
