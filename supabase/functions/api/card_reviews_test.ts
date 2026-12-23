// deno test supabase/functions/api/card_reviews_test.ts
import { assertEquals, assertThrows } from "jsr:@std/assert@1";
import { deckOrder, InvalidReview, isDue, MAX_BOX, nextReview, parseReviewPick, withReview } from "./card_reviews.ts";

const today = "2026-12-23";

Deno.test("review again brings the card back tomorrow", () => {
  assertEquals(nextReview(null, false, today), { box: 1, is_known: false, due_on: "2026-12-24", review_count: 1 });
  const known = nextReview(null, true, today);
  assertEquals(nextReview(known, false, today).due_on, "2026-12-24");
  assertEquals(nextReview(known, false, today).box, 1);
});

Deno.test("each I know it spaces the card further out", () => {
  let review = nextReview(null, true, today);
  assertEquals([review.box, review.due_on], [2, "2026-12-26"]);
  review = nextReview(review, true, today);
  assertEquals([review.box, review.due_on], [3, "2026-12-30"]);
  review = nextReview(review, true, today);
  assertEquals([review.box, review.due_on], [4, "2027-01-06"]);
  review = nextReview(review, true, today);
  assertEquals([review.box, review.due_on], [5, "2027-01-22"]);
  review = nextReview(review, true, today);
  assertEquals([review.box, review.due_on, review.review_count], [MAX_BOX, "2027-01-22", 5]);
});

Deno.test("a card is due on its day and after, a new card is not due", () => {
  assertEquals(isDue({ due_on: "2026-12-24" }, "2026-12-23"), false);
  assertEquals(isDue({ due_on: "2026-12-24" }, "2026-12-24"), true);
  assertEquals(isDue({ due_on: "2026-12-20" }, "2026-12-24"), true);
  assertEquals(isDue(null, today), false);
});

Deno.test("the pick must be a plain true or false", () => {
  assertEquals(parseReviewPick({ is_known: true }), true);
  assertEquals(parseReviewPick({ is_known: false }), false);
  assertThrows(() => parseReviewPick({}), InvalidReview);
  assertThrows(() => parseReviewPick({ is_known: "yes" }), InvalidReview);
  assertThrows(() => parseReviewPick({ is_known: true, box: 5 }), InvalidReview);
});

Deno.test("cards carry their review and is_due, new cards a null review", () => {
  const review = { box: 1, is_known: false, due_on: "2026-12-23", review_count: 2 };
  assertEquals(withReview({ card_id: 1 }, review, today), { card_id: 1, review, is_due: true });
  assertEquals(withReview({ card_id: 2 }, undefined, today), { card_id: 2, review: null, is_due: false });
});

Deno.test("the deck shows due cards first, then new ones, then the rest", () => {
  const card = (id: number, due: string | null) =>
    withReview({ card_id: id }, due ? { box: 1, is_known: false, due_on: due, review_count: 1 } : undefined, today);
  const deck = deckOrder([
    card(1, "2026-12-30"),
    card(2, null),
    card(3, "2026-12-23"),
    card(4, "2026-12-20"),
    card(5, null),
  ]);
  assertEquals(deck.map((c) => c.card_id), [4, 3, 2, 5, 1]);
});
