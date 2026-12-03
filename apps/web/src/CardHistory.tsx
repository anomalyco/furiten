import { useParams } from "@solidjs/router";
import { createEffect, createSignal, For, Show, useContext } from "solid-js";
import { ApiError } from "./api.ts";
import { CardFace } from "./Card.tsx";
import { dateTime, duration, intervalOf, nextIn, retention, reviews as reviewCount, until } from "./format.ts";
import { Icon } from "./Icon.tsx";
import { useOverlay } from "./nav.ts";
import { paths } from "./routes.ts";
import { AppContext, deckPath } from "./state.ts";
import type { CardHistory, State } from "./types.ts";

const STATES: Record<State, string> = {
  new: "New",
  learning: "Learning",
  review: "Review",
  relearning: "Relearning",
};

/**
 * One card on its own page, `/cards/:id/history`: the card as the app draws it, where its schedule stands now and
 * every review that built it, newest first. It holds no scheduling of its own: the server says what's next, and this
 * shows it. Refetches with the rest of the library (state.ts's `refresh`), so answers from another device appear too.
 */
export function CardHistoryScreen() {
  const app = useContext(AppContext);
  const params = useParams<{ id: string }>();
  const overlay = useOverlay();
  const [history, setHistory] = createSignal<CardHistory | null>(null);
  const [missing, setMissing] = createSignal(false);
  const id = () => params.id ?? "";

  createEffect(
    () => [id(), app.state.lastSync] as const,
    ([id]) => {
      const client = app.client();
      if (!client || !id) return;
      client.history(id).then(setHistory, (e) => {
        if (e instanceof ApiError && e.code === "not_found") setMissing(true);
        else app.fail(e);
      });
    },
  );

  /** Back to where the card was opened from, or its deck when the page was a shared link. */
  const back = () => overlay.close(history() ? paths.deck(history()!.card.deck_id) : paths.inbox());

  return (
    <div class="screen">
      <header class="toolbar">
        <button class="icon-button" aria-label="Back" onClick={back}>
          <Icon name="back" />
        </button>
        <h1 class="toolbar-title">Card history</h1>
        <span class="icon-button toolbar-balance" aria-hidden="true" />
      </header>
      <Show
        when={history()}
        fallback={
          <Show when={missing()} fallback={<p class="center faint">Opening the card…</p>}>
            <div class="empty">
              <h2>This card is gone</h2>
              <p class="muted">It was deleted here or on another device.</p>
              <button
                data-component="button-v2" data-variant="neutral" data-size="touch"
                onClick={() => overlay.close(paths.inbox())}
              >
                Back to Review
              </button>
            </div>
          </Show>
        }
      >
        {(h) => <History history={h()} />}
      </Show>
    </div>
  );
}

function History(props: { history: CardHistory }) {
  const app = useContext(AppContext);
  const card = () => props.history.card;
  const schedule = () => card().schedule;
  const fresh = () => schedule().state === "new";
  const deck = () => deckPath(app.state.decks, card().deck_id);

  return (
    <div class="history-scroll">
      {/* The card itself, compact, as a tile draws it: every side, then its deck and tags. */}
      <section class="history-card">
        <For each={card().sides}>
          {(side, i) => (
            <>
              <Show when={i() > 0}>
                <hr class="side-rule" />
              </Show>
              <CardFace text={side} />
            </>
          )}
        </For>
        <footer class="history-card-foot">
          <span class="history-deck">
            <Icon name="deck" />
            {deck() || "Card"}
          </span>
          <span class="spacer" />
          <span class="tags">
            <For each={card().tags}>{(t) => <span class="badge">#{t}</span>}</For>
          </span>
        </footer>
      </section>

      <section class="history-section">
        <h2 class="section-title">Next review</h2>
        <div class="history-panel">
          <p class="history-due">
            <Show
              when={fresh()}
              fallback={
                <Show when={schedule().due <= Date.now()} fallback={<>Due {until(schedule().due)}</>}>
                  <span class="accent">Due now</span>
                </Show>
              }
            >
              New, <span class="accent">due now</span>
            </Show>
          </p>
          <p class="history-absolute faint small">
            <Show when={!fresh()} fallback="Never reviewed">
              {dateTime(schedule().due)}
            </Show>
          </p>
          <dl class="history-facts">
            <div>
              <dt class="smallcaps">State</dt>
              <dd>{STATES[schedule().state]}</dd>
            </div>
            <div>
              <dt class="smallcaps">Interval</dt>
              <dd>{intervalOf(schedule().last_review, schedule().due)}</dd>
            </div>
            <div>
              <dt class="smallcaps">Reps</dt>
              <dd>{schedule().reps}</dd>
            </div>
            <div>
              <dt class="smallcaps">Lapses</dt>
              <dd>{schedule().lapses}</dd>
            </div>
            <div>
              <dt class="smallcaps">Retention</dt>
              <dd>{retention(schedule().reps, schedule().lapses)}</dd>
            </div>
          </dl>
        </div>
      </section>

      <section class="history-section">
        <div class="history-heading">
          <h2 class="section-title">History</h2>
          <Show when={props.history.reviews.length > 0}>
            <span class="faint small">{reviewCount(props.history.reviews.length)}</span>
          </Show>
        </div>
        <Show
          when={props.history.reviews.length > 0}
          fallback={
            <div class="history-empty">
              <p class="muted">No reviews yet.</p>
              <p class="faint small">Every answer you give this card shows up here.</p>
            </div>
          }
        >
          <ol class="history-list">
            <For each={props.history.reviews}>
              {(review) => (
                <li class="history-row">
                  <div class="history-row-main">
                    <span class={["history-answer", review.remembered ? "remembered" : "forgot"]}>
                      {review.remembered ? "Remembered" : "Forgot"}
                    </span>
                    <span class="history-scheduled">{nextIn(review.interval_days)}</span>
                  </div>
                  <div class="history-row-when">
                    <span>{dateTime(review.reviewed_at)}</span>
                    <Show when={review.duration_ms !== null}>
                      <span class="history-took">
                        <Icon name="clock" />
                        {duration(review.duration_ms ?? 0)}
                      </span>
                    </Show>
                  </div>
                </li>
              )}
            </For>
          </ol>
        </Show>
      </section>
    </div>
  );
}
