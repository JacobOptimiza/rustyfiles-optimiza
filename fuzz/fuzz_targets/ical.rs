// The calendar page reads .ics files that other programs and people send.
#![no_main]

use libfuzzer_sys::fuzz_target;

fuzz_target!(|text: &str| {
    let events = rf_core::ical::parse(text);
    if let (Some(from), Some(to)) = (
        chrono::NaiveDate::from_ymd_opt(2026, 1, 1),
        chrono::NaiveDate::from_ymd_opt(2026, 12, 31),
    ) {
        // `offset_minutes` is the PC's offset from UTC in minutes (local minus UTC, as
        // `cal_feed::offset_minutes` computes it); a constant closure keeps the old
        // fixed +180 minute zone this target always used.
        let occurrences = rf_core::ical::occurrences(&events, from, to, |_| 180);
        // Invariants the panel relies on: every occurrence lands inside the asked
        // window, and the list comes back in day order.
        assert!(occurrences.iter().all(|o| o.day >= from && o.day <= to));
        assert!(occurrences.windows(2).all(|w| w[0].day <= w[1].day));
    }
});
