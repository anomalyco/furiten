use super::*;

#[test]
fn types_read_the_contracts_json() {
    let deck: DeckSummary = serde_json::from_str(
        r#"{"id":"01J0000000000000000000DECK","name":"Spanish","parent_id":null,"created_at":1,"updated_at":2,
            "deleted":false,"cards":12,"due":3,"new":4}"#,
    )
    .unwrap();
    assert_eq!((deck.deck.name.as_str(), deck.due, deck.new), ("Spanish", 3, 4));

    let next: NextReview = serde_json::from_str(
        r#"{"card":{"id":"C","deck_id":"D","content":"hola\n---\nhello","tags":["vocab"],"created_at":1,
            "updated_at":1,"deleted":false,"sides":["hola","hello"],
            "schedule":{"state":"new","due":1,"stability":0,"difficulty":0,"reps":0,"lapses":0,"last_review":null}},
            "remaining":{"due":0,"new":1}}"#,
    )
    .unwrap();
    let card = next.card.unwrap();
    assert_eq!(card.sides, ["hola", "hello"]);
    assert_eq!(card.schedule.state, State::New);
}

#[test]
fn sides_split_on_rules() {
    assert_eq!(sides("a\n---\nb\n---\n\nc\n"), ["a", "b", "c"]);
    assert_eq!(sides("just a note"), ["just a note"]);
}

#[test]
fn fixtures_have_a_history_for_each_card() {
    let mut core = Core::fixtures(Fixtures::LivedIn);
    let cards = core.cards(None, "", Order::default()).unwrap();
    let seen = cards.iter().find(|c| c.schedule.reps > 2).expect("a card reviewed a few times");
    let history = core.history(&seen.card.id).unwrap();
    assert_eq!(history.card.schedule, seen.schedule);
    assert_eq!(history.reviews.len() as u32, seen.schedule.reps);
    let times: Vec<i64> = history.reviews.iter().map(|r| r.review.reviewed_at).collect();
    assert!(times.windows(2).all(|w| w[0] > w[1]), "newest first: {times:?}");
    // The newest review leaves the card as it is now.
    assert_eq!(history.reviews[0].schedule, seen.schedule);
    assert_eq!(history.reviews.iter().filter(|r| !r.remembered).count() as u32, seen.schedule.lapses);

    // A forgotten review comes back at once, in relearning, and the remembered ones wait longer each time.
    let lapsed = cards.iter().find(|c| c.schedule.lapses > 0).expect("a card that has been forgotten");
    let history = core.history(&lapsed.card.id).unwrap();
    assert_eq!(history.reviews.iter().filter(|r| !r.remembered).count() as u32, lapsed.schedule.lapses);
    for r in history.reviews.iter().filter(|r| !r.remembered) {
        assert_eq!(r.interval_days, 0, "a forgotten card comes back at once");
        assert_eq!(r.schedule.due, r.review.reviewed_at, "due at the review that forgot it");
        assert_eq!(r.schedule.state, State::Relearning);
    }
    let waits: Vec<i64> = history.reviews.iter().rev().filter(|r| r.remembered).map(|r| r.interval_days).collect();
    assert!(waits.iter().all(|&days| days > 0), "remembered reviews schedule a wait: {waits:?}");
    assert!(waits.windows(2).all(|w| w[0] <= w[1]), "and each waits at least as long as the one before: {waits:?}");
    assert_eq!(history.reviews[0].schedule, lapsed.schedule, "the newest review leaves the card as it is");

    let new = cards.iter().find(|c| c.schedule.state == State::New).expect("a new card");
    assert!(core.history(&new.card.id).unwrap().reviews.is_empty());
    assert!(core.history("nope").is_err());
}

#[test]
fn fixtures_advance_the_queue() {
    let mut core = Core::fixtures(Fixtures::FirstRun);
    let first = core.next_review(None).unwrap();
    assert_eq!(first.remaining, Remaining { due: 0, new: 5 });
    let card = first.card.unwrap();
    core.answer(Answer { card_id: card.card.id.clone(), remembered: true, duration_ms: None }).unwrap();
    let next = core.next_review(None).unwrap();
    assert_eq!(next.remaining.new, 4);
    assert_ne!(next.card.unwrap().card.id, card.card.id);
}
