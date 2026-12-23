use std::fs::OpenOptions;
use std::io::Write;

use cleaner_core::{Asset, Choice, Cleaner, CoreError, MarkedSummary, MonthSummary, Totals};
use tempfile::TempDir;

const NOV: u32 = 202611;
const DEC: u32 = 202612;

fn library() -> Vec<Asset> {
    [
        ("a", 10, NOV),
        ("b", 20, NOV),
        ("c", 30, DEC),
        ("d", 40, DEC),
        ("e", 50, DEC),
    ]
    .map(|(id, taken_at, month)| Asset {
        id: id.into(),
        taken_at,
        month,
    })
    .to_vec()
}

fn open(dir: &TempDir) -> Cleaner {
    let path = dir.path().join("progress").join("journal.jsonl");
    let cleaner = Cleaner::open(path.to_str().unwrap().into()).unwrap();
    cleaner.set_library(library());
    cleaner
}

fn setup() -> (TempDir, Cleaner) {
    let dir = TempDir::new().unwrap();
    let cleaner = open(&dir);
    (dir, cleaner)
}

fn decide(cleaner: &Cleaner, id: &str, choice: Choice) {
    cleaner.decide(id.into(), choice).unwrap();
}

#[test]
fn months_are_newest_first_and_count_progress() {
    let (_dir, cleaner) = setup();
    decide(&cleaner, "e", Choice::Delete);
    decide(&cleaner, "d", Choice::Keep);
    assert_eq!(
        cleaner.months(),
        [
            MonthSummary {
                month: DEC,
                total: 3,
                reviewed: 2,
                marked: 1
            },
            MonthSummary {
                month: NOV,
                total: 2,
                reviewed: 0,
                marked: 0
            },
        ]
    );
}

#[test]
fn undecided_is_newest_first_and_limited() {
    let (_dir, cleaner) = setup();
    assert_eq!(cleaner.undecided(DEC, 2), ["e", "d"]);
    decide(&cleaner, "e", Choice::Keep);
    assert_eq!(cleaner.undecided(DEC, 9), ["d", "c"]);
    assert!(cleaner.undecided(209901, 9).is_empty());
}

#[test]
fn undo_only_affects_the_given_month() {
    let (_dir, cleaner) = setup();
    decide(&cleaner, "e", Choice::Delete);
    decide(&cleaner, "b", Choice::Delete);
    assert_eq!(cleaner.undo(DEC).unwrap().as_deref(), Some("e"));
    assert!(!cleaner.can_undo(DEC));
    assert_eq!(cleaner.undo(DEC).unwrap(), None);
    assert_eq!(cleaner.marked(), ["b"]);
}

#[test]
fn undo_returns_to_the_previous_decision() {
    let (_dir, cleaner) = setup();
    decide(&cleaner, "e", Choice::Delete);
    cleaner.set_size("e".into(), 7).unwrap();
    decide(&cleaner, "e", Choice::Keep);
    cleaner.undo(DEC).unwrap();
    assert_eq!(
        cleaner.marked_summary(),
        MarkedSummary {
            count: 1,
            bytes: 7,
            unknown_sizes: 0
        }
    );
}

#[test]
fn sizes_only_count_for_marked_photos() {
    let (_dir, cleaner) = setup();
    decide(&cleaner, "e", Choice::Delete);
    decide(&cleaner, "d", Choice::Delete);
    decide(&cleaner, "c", Choice::Keep);
    cleaner.set_size("e".into(), 100).unwrap();
    cleaner.set_size("c".into(), 100).unwrap();
    assert_eq!(
        cleaner.marked_summary(),
        MarkedSummary {
            count: 2,
            bytes: 100,
            unknown_sizes: 1
        }
    );
    assert_eq!(cleaner.marked_without_size(), ["d"]);
}

#[test]
fn restored_photo_is_kept() {
    let (_dir, cleaner) = setup();
    decide(&cleaner, "e", Choice::Delete);
    cleaner.restore("e".into()).unwrap();
    assert!(cleaner.marked().is_empty());
    assert_eq!(cleaner.undecided(DEC, 1), ["d"]);
}

#[test]
fn deleted_photos_leave_the_library_and_count_once() {
    let (_dir, cleaner) = setup();
    decide(&cleaner, "a", Choice::Delete);
    decide(&cleaner, "b", Choice::Delete);
    cleaner.set_size("a".into(), 5).unwrap();
    let ids = vec!["a".to_string(), "b".to_string()];
    cleaner.confirm_deleted(ids.clone()).unwrap();
    cleaner.confirm_deleted(ids).unwrap();
    assert_eq!(
        cleaner.totals(),
        Totals {
            deleted_count: 2,
            freed_bytes: 5
        }
    );
    assert_eq!(cleaner.months().len(), 1);
    assert!(!cleaner.can_undo(NOV));
}

#[test]
fn reset_month_leaves_other_months_alone() {
    let (_dir, cleaner) = setup();
    decide(&cleaner, "e", Choice::Delete);
    decide(&cleaner, "b", Choice::Delete);
    cleaner.reset_month(DEC).unwrap();
    assert_eq!(cleaner.undecided(DEC, 9), ["e", "d", "c"]);
    assert_eq!(cleaner.marked(), ["b"]);
}

#[test]
fn everything_survives_restarts() {
    let (dir, cleaner) = setup();
    decide(&cleaner, "a", Choice::Delete);
    cleaner.confirm_deleted(vec!["a".into()]).unwrap();
    decide(&cleaner, "e", Choice::Delete);
    cleaner.set_size("e".into(), 9).unwrap();
    decide(&cleaner, "d", Choice::Keep);
    drop(cleaner);

    // Twice, so that both the log and its compacted form are read.
    for _ in 0..2 {
        let cleaner = open(&dir);
        assert_eq!(
            cleaner.marked_summary(),
            MarkedSummary {
                count: 1,
                bytes: 9,
                unknown_sizes: 0
            }
        );
        assert_eq!(cleaner.undecided(DEC, 9), ["c"]);
        assert_eq!(cleaner.totals().deleted_count, 1);
        assert!(cleaner.can_undo(DEC));
    }
}

#[test]
fn half_written_line_does_not_lose_progress() {
    let (dir, cleaner) = setup();
    decide(&cleaner, "e", Choice::Delete);
    drop(cleaner);
    let path = dir.path().join("progress").join("journal.jsonl");
    let mut file = OpenOptions::new().append(true).open(path).unwrap();
    file.write_all(b"{\"Decide\":{\"id\":\"d\xff").unwrap();
    drop(file);

    let cleaner = open(&dir);
    assert_eq!(cleaner.marked(), ["e"]);
    decide(&cleaner, "d", Choice::Delete);
    drop(cleaner);
    assert_eq!(open(&dir).marked(), ["e", "d"]);
}

#[test]
fn missing_photos_keep_their_decision() {
    let (_dir, cleaner) = setup();
    decide(&cleaner, "e", Choice::Delete);
    cleaner.set_library(vec![]);
    assert!(cleaner.marked().is_empty());
    cleaner.set_library(library());
    assert_eq!(cleaner.marked(), ["e"]);
}

#[test]
fn unknown_photo_is_rejected() {
    let (_dir, cleaner) = setup();
    let result = cleaner.decide("nope".into(), Choice::Keep);
    assert!(matches!(result, Err(CoreError::UnknownAsset(_))));
}
