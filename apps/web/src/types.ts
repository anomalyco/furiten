// The contract's types (docs/contract.md), as the HTTP API sends them. Times are Unix milliseconds.

export type Deck = {
  id: string;
  name: string;
  parent_id: string | null;
  created_at: number;
  updated_at: number;
  deleted: boolean;
};

export type DeckSummary = Deck & { cards: number; due: number; new: number };

export type State = "new" | "learning" | "review" | "relearning";

export type Schedule = {
  state: State;
  due: number;
  stability: number;
  difficulty: number;
  reps: number;
  lapses: number;
  last_review: number | null;
};

export type CardView = {
  id: string;
  deck_id: string;
  content: string;
  tags: string[];
  created_at: number;
  updated_at: number;
  deleted: boolean;
  sides: string[];
  schedule: Schedule;
};

/** One review as the card's history shows it (GET /v1/cards/:id/reviews), with the schedule it produced. */
export type ReviewView = {
  id: string;
  card_id: string;
  rating: 1 | 2 | 3 | 4;
  reviewed_at: number;
  duration_ms: number | null;
  /** The answer: every grade but forgot counts as one. */
  remembered: boolean;
  /** Whole days from the review to that `due`: 0 when the card came back at once. */
  interval_days: number;
  /** The card's schedule right after the review, so the newest review's is `card.schedule`. */
  schedule: Schedule;
};

/** A card with its current schedule and every review that made it, newest first. */
export type CardHistory = { card: CardView; reviews: ReviewView[] };

export type Remaining = { due: number; new: number };
export type NextReview = { card: CardView | null; remaining: Remaining };
export type TagSummary = { tag: string; cards: number; last_used: number };

/** The library's settings; `rollover_hour` is when the review day starts, 0-23. */
export type Settings = { rollover_hour: number };

export type Sort = "created" | "updated" | "name" | "due" | "reviewed" | "interval" | "retention" | "random";
export type View = "grid" | "list" | "column";
