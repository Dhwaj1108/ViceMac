//! `WINMAC_LIST_PRIORITY=1` (off unless set; adapted from `Silica01/Silica` `238b202`, GPL-3.0):
//! promotes only the threads that actually record command lists (`>= 200` resets) above the
//! title's job workers (without demoting job workers like `WINMAC_THREAD_ORDER=1` does).
//!
//! Only threads whose current Mach precedence is in `0..14` are raised to `14` (above the
//! title's priority-2 job workers at `9`, below `submit`/`completion` at `31` and
//! `TIME_CRITICAL` at `32`).

use std::cell::Cell;
use std::sync::OnceLock;

/// Mach `THREAD_PRECEDENCE_POLICY` importance for confirmed recording threads.
const RAISED: u64 = 14;
/// A thread that began this many command lists is treated as a recorder.
const LISTS: u32 = 200;

fn wanted(value: Option<&str>) -> bool {
    matches!(value.map(str::trim), Some("1"))
}

fn on() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        let enabled = wanted(std::env::var("WINMAC_LIST_PRIORITY").ok().as_deref());
        if enabled {
            tracing::info!(raised = RAISED, lists = LISTS, "WINMAC_LIST_PRIORITY=1: recording threads will be raised above job workers");
        }
        enabled
    })
}

/// Called whenever a Metal command list begins (`reset` / `reset_x`).
#[inline]
pub(crate) fn list_begins() {
    thread_local!(static BEGUN: Cell<u32> = const { Cell::new(0) });
    if !on() {
        return;
    }
    let n = BEGUN.get().saturating_add(1);
    BEGUN.set(n);
    if n == LISTS {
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
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn switch_parsing() {
        assert!(!wanted(None));
        assert!(!wanted(Some("")));
        assert!(!wanted(Some("0")));
        assert!(wanted(Some("1")));
        assert!(wanted(Some(" 1 ")));
    }
}
