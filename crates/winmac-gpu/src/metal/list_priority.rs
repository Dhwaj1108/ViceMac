//! `WINMAC_LIST_PRIORITY=1|tiered` (off unless set; adapted from `Silica01/Silica` `238b202`
//! and `dartersfloss/hayt` #152/#169, GPL-3.0-or-later):
//! promotes only the threads that actually record command lists (`>= 200` resets) above the
//! title's job workers (without demoting job workers like `WINMAC_THREAD_ORDER=1` does).
//!
//! - `1`: Mach `THREAD_PRECEDENCE_POLICY` importance `14` (above priority-2 workers at `9`,
//!   below `submit`/`completion` at `31` and `TIME_CRITICAL` at `32`; preserves `USER_INTERACTIVE` QoS).
//! - `tiered` / `qos`: pthread `QOS_CLASS_USER_INTERACTIVE` at relative priority `-6`
//!   (falls back to Mach precedence `14` only if pthread QoS is rejected).

use std::cell::Cell;
use std::sync::OnceLock;

/// Mach `THREAD_PRECEDENCE_POLICY` importance for confirmed recording threads.
const RAISED: u64 = 14;
/// Relative priority inside `QOS_CLASS_USER_INTERACTIVE` for `tiered` mode.
const TIERED_REL: i32 = -6;
/// A thread that began this many command lists is treated as a recorder.
const LISTS: u32 = 200;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Mode {
    Off,
    Precedence,
    TieredQos,
}

fn parse_mode(value: Option<&str>) -> Mode {
    match value.map(|s| s.trim().to_ascii_lowercase()).as_deref() {
        Some("1") => Mode::Precedence,
        Some("tiered" | "qos") => Mode::TieredQos,
        _ => Mode::Off,
    }
}

fn mode() -> Mode {
    static MODE: OnceLock<Mode> = OnceLock::new();
    *MODE.get_or_init(|| {
        let m = parse_mode(std::env::var("WINMAC_LIST_PRIORITY").ok().as_deref());
        match m {
            Mode::Precedence => tracing::info!(raised = RAISED, lists = LISTS, "WINMAC_LIST_PRIORITY=1: recording threads will be raised above job workers"),
            Mode::TieredQos => tracing::info!(relative = TIERED_REL, lists = LISTS, "WINMAC_LIST_PRIORITY=tiered: recording threads use USER_INTERACTIVE QoS rel=-6"),
            Mode::Off => {}
        }
        m
    })
}

/// Called whenever a Metal command list begins (`reset` / `reset_x`).
#[inline]
pub(crate) fn list_begins() {
    thread_local!(static BEGUN: Cell<u32> = const { Cell::new(0) });
    let m = mode();
    if m == Mode::Off {
        return;
    }
    let n = BEGUN.get().saturating_add(1);
    BEGUN.set(n);
    if n == LISTS {
        match m {
            Mode::Precedence => {
                let (raised, status, before, kr) = super::bridge::raise_recorder_importance(RAISED);
                tracing::info!(
                    raised,
                    status,
                    before,
                    target = RAISED,
                    kr,
                    "WINMAC_LIST_PRIORITY: a thread that records lists"
                );
            }
            Mode::TieredQos => {
                let (ok, status, qos_rc, kr) = super::bridge::promote_current_thread_qos_rel(TIERED_REL);
                tracing::info!(
                    ok,
                    status,
                    relative = TIERED_REL,
                    qos_rc,
                    kr,
                    "WINMAC_LIST_PRIORITY: promoted recording thread via tiered QoS"
                );
            }
            Mode::Off => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn switch_parsing() {
        assert_eq!(parse_mode(None), Mode::Off);
        assert_eq!(parse_mode(Some("")), Mode::Off);
        assert_eq!(parse_mode(Some("0")), Mode::Off);
        assert_eq!(parse_mode(Some("1")), Mode::Precedence);
        assert_eq!(parse_mode(Some(" 1 ")), Mode::Precedence);
        assert_eq!(parse_mode(Some("tiered")), Mode::TieredQos);
        assert_eq!(parse_mode(Some(" QoS ")), Mode::TieredQos);
    }
}
