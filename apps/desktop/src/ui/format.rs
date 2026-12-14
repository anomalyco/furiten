//! Words for times and counts.

const MIN: i64 = 60_000;
const HOUR: i64 = 60 * MIN;
const DAY: i64 = 24 * HOUR;

const MONTHS: [&str; 12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
const DAY_SECS: i64 = 86_400;

/// "in 10 minutes", "in 3 hours", "tomorrow", "in 4 days", relative to `now`.
pub fn until(due: i64, now: i64) -> String {
    let d = (due - now).max(0);
    let plural = |n: i64, unit: &str| if n == 1 { format!("in 1 {unit}") } else { format!("in {n} {unit}s") };
    if d < MIN {
        "in under a minute".into()
    } else if d < HOUR {
        plural((d + MIN / 2) / MIN, "minute")
    } else if d < DAY - HOUR / 2 {
        plural((d + HOUR / 2) / HOUR, "hour")
    } else if d < 60 * DAY {
        match (d + DAY / 2) / DAY {
            1 => "tomorrow".into(),
            n => plural(n, "day"),
        }
    } else {
        plural((d + 15 * DAY) / (30 * DAY), "month")
    }
}

/// How far off a card is, for a tile's footer: "12 min", "3 hours", "tomorrow", "2 days", "3 months".
pub fn until_short(due: i64, now: i64) -> String {
    let d = (due - now).max(0);
    let plural = |n: i64, unit: &str| if n == 1 { format!("1 {unit}") } else { format!("{n} {unit}s") };
    if d < HOUR {
        format!("{} min", ((d + MIN / 2) / MIN).max(1))
    } else if d < DAY - HOUR / 2 {
        plural((d + HOUR / 2) / HOUR, "hour")
    } else if d < 60 * DAY {
        match (d + DAY / 2) / DAY {
            1 => "tomorrow".into(),
            n => plural(n, "day"),
        }
    } else {
        plural((d + 15 * DAY) / (30 * DAY), "month")
    }
}

/// "1 side", "2 sides": how many a tile's front hides.
pub fn hidden_sides(n: usize) -> String {
    if n == 1 { "1 side".into() } else { format!("{n} sides") }
}

/// "1 review", "5 reviews".
pub fn reviews(n: u32) -> String {
    if n == 1 { "1 review".into() } else { format!("{n} reviews") }
}

/// "1 lapse", "2 lapses".
pub fn lapses(n: u32) -> String {
    if n == 1 { "1 lapse".into() } else { format!("{n} lapses") }
}

/// Markdown as plain text on one line, for compact tiles: emphasis, code and heading marks dropped.
pub fn plain(markdown: &str) -> String {
    let words: Vec<&str> = markdown.split_whitespace().collect();
    let line = words.join(" ");
    line.trim_start_matches(['#', '>', '-', ' ']).replace("**", "").replace(['*', '`'], "")
}

/// "just now", "5 min ago", "2 h ago", "3 d ago".
pub fn ago(at: i64, now: i64) -> String {
    let d = (now - at).max(0);
    if d < MIN {
        "just now".into()
    } else if d < HOUR {
        format!("{} min ago", d / MIN)
    } else if d < DAY {
        format!("{} h ago", d / HOUR)
    } else {
        format!("{} d ago", d / DAY)
    }
}

/// "1 day", "4 days", "3 months": a length of time, rounded as [`until`] rounds.
pub fn span(ms: i64) -> String {
    let d = ms.max(0);
    let plural = |n: i64, unit: &str| if n == 1 { format!("1 {unit}") } else { format!("{n} {unit}s") };
    if d < HOUR {
        format!("{} min", ((d + MIN / 2) / MIN).max(1))
    } else if d < DAY - HOUR / 2 {
        plural((d + HOUR / 2) / HOUR, "hour")
    } else if d < 60 * DAY {
        plural((d + DAY / 2) / DAY, "day")
    } else {
        plural((d + 15 * DAY) / (30 * DAY), "month")
    }
}

/// What a review scheduled, as its row says it: "next in 4 days", or "again at once" when the card came back
/// straight away.
pub fn next_in(days: i64) -> String {
    match days {
        0 => "again at once".into(),
        1 => "next in 1 day".into(),
        n => format!("next in {n} days"),
    }
}

/// A card's current interval, from its schedule: "4 days" or "At once", or "—" when it's never been reviewed.
pub fn interval_of(last_review: Option<i64>, due: i64) -> String {
    let Some(last) = last_review else { return "—".into() };
    let d = (due - last).max(0);
    if d < MIN { "At once".into() } else { span(d) }
}

/// The share of a card's reviews that weren't lapses: "80%", or "—" when there are none.
pub fn retention(reps: u32, lapses: u32) -> String {
    if reps == 0 {
        return "—".into();
    }
    let kept = reps.saturating_sub(lapses);
    format!("{}%", (kept * 100 + reps / 2) / reps)
}

/// How long an answer took: "8 s", "1 min 12 s".
pub fn duration(ms: i64) -> String {
    let secs = ((ms.max(0) + 500) / 1000).max(1);
    if secs < 60 {
        return format!("{secs} s");
    }
    match secs % 60 {
        0 => format!("{} min", secs / 60),
        s => format!("{} min {s} s", secs / 60),
    }
}

/// "1 Dec 2026 at 14:32": a day and time of day in the machine's own zone, as a review's row says when it happened.
pub fn date_time(at: i64) -> String {
    let (year, month, day, hour, minute) = parts(at);
    format!("{day} {} {year} at {hour:02}:{minute:02}", MONTHS[month.min(11)])
}

/// The machine's local calendar for `at`: year, month (0-11), day, hour, minute. The app's "today" is the local
/// calendar's, as the core's review day is.
fn parts(at: i64) -> (i64, usize, i64, i64, i64) {
    #[cfg(any(unix, windows))]
    {
        let secs = at.div_euclid(1000) as libc::time_t;
        let mut tm: libc::tm = unsafe { std::mem::zeroed() };
        // SAFETY: `localtime_r` and `localtime_s` write only through the pointer, into a `tm` that outlives the call.
        #[cfg(unix)]
        let ok = !unsafe { libc::localtime_r(&secs, &mut tm) }.is_null();
        #[cfg(windows)]
        let ok = unsafe { libc::localtime_s(&mut tm, &secs) } == 0;
        if ok {
            return (
                i64::from(tm.tm_year) + 1900,
                tm.tm_mon as usize,
                i64::from(tm.tm_mday),
                i64::from(tm.tm_hour),
                i64::from(tm.tm_min),
            );
        }
    }
    utc(at)
}

/// `at` in UTC, for a machine whose local calendar can't be read.
fn utc(at: i64) -> (i64, usize, i64, i64, i64) {
    let secs = at.div_euclid(1000);
    let (year, month, day) = civil(secs.div_euclid(DAY_SECS));
    let day_secs = secs.rem_euclid(DAY_SECS);
    (year, month, day, day_secs / 3600, day_secs % 3600 / 60)
}

/// A count of days since 1970-01-01 as a UTC calendar day (year, month 0-11, day): Howard Hinnant's civil-from-days.
fn civil(days: i64) -> (i64, usize, i64) {
    let z = days + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let day = doy - (153 * mp + 2) / 5 + 1;
    let month = if mp < 10 { mp + 3 } else { mp - 9 };
    let year = yoe + era * 400 + if month <= 2 { 1 } else { 0 };
    (year, (month - 1) as usize, day)
}

/// "3 due · 5 new", leaving out what's zero; "Nothing due" when both are.
pub fn counts(due: u64, new: u64) -> String {
    match (due, new) {
        (0, 0) => "Nothing due".into(),
        (d, 0) => format!("{d} due"),
        (0, n) => format!("{n} new"),
        (d, n) => format!("{d} due · {n} new"),
    }
}

/// The first line of a card's front, without Markdown's emphasis marks, for lists.
pub fn title(front: &str) -> String {
    let line = front.lines().find(|l| !l.trim().is_empty()).unwrap_or("").trim();
    let line = line.trim_start_matches(['#', '>', '-', '*', ' ']);
    line.replace("**", "").replace('`', "")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn until_reads_naturally() {
        assert_eq!(until(10 * MIN, 0), "in 10 minutes");
        assert_eq!(until(HOUR, 0), "in 1 hour");
        assert_eq!(until(30 * HOUR, 0), "tomorrow");
        assert_eq!(until(4 * DAY, 0), "in 4 days");
        assert_eq!(until(2 * DAY - 5, 0), "in 2 days");
        assert_eq!(until(DAY - 5, 0), "tomorrow");
    }

    #[test]
    fn short_untils_fit_a_footer() {
        assert_eq!(until_short(10 * MIN, 0), "10 min");
        assert_eq!(until_short(3 * HOUR, 0), "3 hours");
        assert_eq!(until_short(30 * HOUR, 0), "tomorrow");
        assert_eq!(until_short(2 * DAY, 0), "2 days");
    }

    #[test]
    fn plain_drops_markup() {
        assert_eq!(plain("When do you use *ser*\nrather than `estar`?"), "When do you use ser rather than estar?");
    }

    #[test]
    fn history_says_what_a_review_scheduled() {
        assert_eq!(next_in(0), "again at once");
        assert_eq!(next_in(1), "next in 1 day");
        assert_eq!(next_in(4), "next in 4 days");
        assert_eq!(interval_of(None, 0), "—");
        assert_eq!(interval_of(Some(0), 30_000), "At once");
        assert_eq!(interval_of(Some(0), 4 * DAY), "4 days");
        assert_eq!(interval_of(Some(0), 90 * DAY), "3 months");
        assert_eq!(retention(0, 0), "—");
        assert_eq!(retention(5, 1), "80%");
        assert_eq!(retention(2, 2), "0%");
        assert_eq!(duration(200), "1 s");
        assert_eq!(duration(8_400), "8 s");
        assert_eq!(duration(72_000), "1 min 12 s");
        assert_eq!(duration(120_000), "2 min");
    }

    #[test]
    fn dates_read_as_days_and_times() {
        // The day depends on the zone, the shape and the civil arithmetic don't.
        let at = date_time(1_790_000_000_000);
        assert!(at.contains(" at "), "{at}");
        assert!(MONTHS.iter().any(|m| at.contains(m)), "{at}");
        assert_eq!(civil(0), (1970, 0, 1));
        assert_eq!(civil(10_957), (2000, 0, 1));
    }

    #[test]
    fn titles_drop_markup() {
        assert_eq!(title("\n**la biblioteca**\nmore"), "la biblioteca");
        assert_eq!(title("# What does `?` do"), "What does ? do");
    }
}
