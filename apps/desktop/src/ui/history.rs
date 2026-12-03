//! A card's page: the card as the app draws it, where its schedule stands now and every review that built it, newest
//! first. It holds no scheduling of its own: the core says what's next, and this shows it. It refetches with the rest
//! of the library (App::refresh), so answers from another device appear too.

use rune::{El, KeyEvent, ScrollSpec, TextStyle, Tx, col, el, icon, row, text};
use rune_kit::shell::Toolbar;
use rune_kit::{Button, ButtonVariant, Kit};

use super::{cards, error_line, format, icons, review, toolbar};
use crate::app::{App, History};
use crate::core::{CardView, ReviewView, State, now_ms};
use crate::keys::{self, Action};
use crate::theme;

/// How wide the page's content gets, so lines stay readable: the review card's width.
const PAGE_W: f32 = 760.0;

/// A side here is set a step down from review's, so the card reads as a summary of itself rather than a new review.
const FACE: TextStyle = TextStyle::new(17.0, 400.0).lh(24.0);

/// Escape goes back to where the card was opened from.
pub fn key(s: &mut App, ev: &KeyEvent, _: &mut Tx) -> bool {
    if keys::pressed(ev, Action::Close) || keys::pressed(ev, Action::History) {
        s.close_history();
        return true;
    }
    false
}

pub fn view(s: &App, h: &History, k: &Kit) -> (El, Toolbar) {
    let card = &h.data.card;
    let mut content = col().key("history-content").w_full().max_w(PAGE_W).gap(24.0).child(card_sheet(s, card, k));
    if let Some(e) = &s.error {
        content = content.child(error_line(k, e));
    }
    content = content.child(next_review(card, k)).child(history_list(&h.data.reviews, k));
    let page = col()
        .key("history")
        .w_full()
        .h_full()
        .min_h(0.0)
        .scroll(ScrollSpec { stick_bottom: false })
        .scroll_edge_fade(16.0)
        .child(col().key("history-pad").w_full().items_center().px(32.0).pt(12.0).pb(32.0).child(content));
    (page, toolbar("Card history").trailing(back(k)))
}

/// Back to the deck (or the review) the card was opened from.
fn back(k: &Kit) -> El {
    Button::new("Back")
        .variant(ButtonVariant::Ghost)
        .help("Back")
        .shortcut(keys::hint(Action::Close))
        .on_press(|s: &mut App| s.close_history())
        .build(k)
        .key("back")
}

/// The card itself, compact: every side under a dashed rule, then its deck and its tags.
fn card_sheet(s: &App, c: &CardView, k: &Kit) -> El {
    let mut face = col().key("face").w_full().pt(18.0).pb(16.0);
    for (i, side) in c.sides.iter().enumerate() {
        if i > 0 {
            face = face.child(theme::side_rule(k, &format!("rule-{i}")));
        }
        face = face.child(
            col()
                .key(format!("side-{i}"))
                .w_full()
                .px(theme::SIDE_X)
                .child(cards::markdown(side, FACE, k).key(format!("face-{i}"))),
        );
    }
    let mut footer = row()
        .key("foot")
        .w_full()
        .px(theme::SIDE_X)
        .pb(14.0)
        .gap(8.0)
        .center_y()
        .flex_wrap()
        .child(review::deck_label(s, &c.card.deck_id, k));
    if !c.card.tags.is_empty() {
        let tags = c.card.tags.iter().fold(row().key("tags").gap(6.0).flex_wrap(), |r, t| r.child(theme::tag(k, t)));
        footer = footer.child(el().key("spacer").grow(1.0)).child(tags);
    }
    theme::card(col().key("card").w_full().child(face).child(footer), k, theme::CARD_RADIUS, false)
}

/// Where the card stands: when it's next due, and the numbers that decide that.
fn next_review(c: &CardView, k: &Kit) -> El {
    let now = now_ms();
    let sched = &c.schedule;
    let fresh = sched.state == State::New;
    let due = !fresh && sched.due <= now;
    let when = if fresh || due { "Due now".to_string() } else { format!("Due {}", format::until(sched.due, now)) };
    let mut line = row().key("due").w_full().gap(8.0).center_y().flex_wrap().child(
        text(when).key("when").font(k.ty.body_medium).color(if fresh || due {
            theme::accent(k)
        } else {
            k.c.text_base
        }),
    );
    line = line.child(
        text(if fresh { "New, never reviewed".to_string() } else { format::date_time(sched.due) })
            .key("absolute")
            .font(k.ty.ui)
            .color(k.c.text_faint),
    );
    let facts = row()
        .key("facts")
        .w_full()
        .pt(12.0)
        .gap(28.0)
        .flex_wrap()
        .child(fact(k, "State", state(sched.state).to_string()))
        .child(fact(k, "Interval", format::interval_of(sched.last_review, sched.due)))
        .child(fact(k, "Reps", sched.reps.to_string()))
        .child(fact(k, "Lapses", sched.lapses.to_string()))
        .child(fact(k, "Retention", format::retention(sched.reps, sched.lapses)));
    let panel = col()
        .key("next")
        .w_full()
        .padding(18.0)
        .gap(6.0)
        .child(heading(k, "Next review", None))
        .child(line)
        .child(facts);
    theme::card(panel, k, theme::TILE_RADIUS, false)
}

/// The card's state in words, as the contract names it.
fn state(state: State) -> &'static str {
    match state {
        State::New => "New",
        State::Learning => "Learning",
        State::Review => "Review",
        State::Relearning => "Relearning",
    }
}

/// One number that decides when the card comes back, above what it is.
fn fact(k: &Kit, label: &str, value: String) -> El {
    col()
        .key(format!("fact-{label}"))
        .gap(4.0)
        .child(text(label.to_uppercase()).key("label").font(theme::CAPS).color(theme::tertiary(k)))
        .child(text(value).key("value").font(k.ty.body).color(k.c.text_base))
}

/// A section's small-capital heading, with something (a count) at the end when there is one.
fn heading(k: &Kit, title: &str, trailing: Option<El>) -> El {
    let mut line = row()
        .key(format!("heading-{title}"))
        .w_full()
        .gap(8.0)
        .center_y()
        .child(text(title.to_uppercase()).key("title").font(theme::META).color(theme::tertiary(k)));
    if let Some(trailing) = trailing {
        line = line.child(el().key("spacer").grow(1.0)).child(trailing);
    }
    line
}

/// Every review the card has had, newest first, with what each one scheduled.
fn history_list(reviews: &[ReviewView], k: &Kit) -> El {
    let count = (!reviews.is_empty())
        .then(|| text(format::reviews(reviews.len() as u32)).key("count").font(k.ty.caption()).color(k.c.text_faint));
    let head = heading(k, "History", count);
    if reviews.is_empty() {
        let empty = col()
            .key("no-reviews")
            .w_full()
            .padding(18.0)
            .gap(4.0)
            .child(text("No reviews yet.").key("title").font(k.ty.ui).color(k.c.text_muted))
            .child(
                text("Every answer you give this card shows up here.")
                    .key("hint")
                    .font(k.ty.caption())
                    .color(k.c.text_faint),
            );
        return col().key("history-list").w_full().gap(10.0).child(head).child(empty);
    }
    let mut rows = col().key("rows").w_full().py(6.0);
    for (i, review) in reviews.iter().enumerate() {
        if i > 0 {
            rows = rows.child(el().key(format!("rule-{i}")).w_full().h(1.0).fill(k.c.border_muted));
        }
        rows = rows.child(review_row(review, k));
    }
    col().key("history-list").w_full().gap(10.0).child(head).child(theme::card(rows, k, theme::TILE_RADIUS, false))
}

/// One review: remembered or forgot in its colour, what it scheduled, when it was and how long the answer took.
fn review_row(r: &ReviewView, k: &Kit) -> El {
    let (label, colour, glyph) = if r.remembered {
        ("Remembered", k.c.success.fg, &icons::CHECK)
    } else {
        ("Forgot", k.c.danger.fg, &icons::CROSS)
    };
    let mut when = col()
        .key("when")
        .items_end()
        .gap(3.0)
        .child(text(format::date_time(r.review.reviewed_at)).key("at").font(k.ty.caption()).color(k.c.text_faint));
    if let Some(ms) = r.review.duration_ms {
        when = when.child(
            row()
                .key("took")
                .gap(4.0)
                .center_y()
                .child(icon(&icons::CLOCK, 11.0).key("clock").color(theme::quaternary(k)))
                .child(text(format::duration(ms)).key("time").font(k.ty.caption()).color(k.c.text_faint)),
        );
    }
    row()
        .key(format!("review-{}", r.review.id))
        .w_full()
        .px(18.0)
        .py(11.0)
        .gap(12.0)
        .items_center()
        .child(
            col()
                .key("main")
                .grow(1.0)
                .min_w(0.0)
                .gap(3.0)
                .child(
                    row()
                        .key("answer")
                        .gap(6.0)
                        .center_y()
                        .child(icon(glyph, 13.0).key("icon").color(colour))
                        .child(text(label).key("label").font(k.ty.ui_medium).color(colour)),
                )
                .child(
                    text(format::next_in(r.interval_days)).key("scheduled").font(k.ty.caption()).color(k.c.text_muted),
                ),
        )
        .child(when)
}
