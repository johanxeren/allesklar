//! Logic of the photo cleaner: which photos were kept, which are marked for
//! deletion, undo, and progress per month. The app supplies the photo library
//! and performs the actual deletion.

mod journal;
mod state;

use std::collections::{BTreeMap, HashMap, HashSet};
use std::path::Path;
use std::sync::{Mutex, MutexGuard};

use journal::Journal;
use state::{Op, State};

uniffi::setup_scaffolding!();

#[derive(Debug, thiserror::Error, uniffi::Error)]
#[uniffi(flat_error)]
pub enum CoreError {
    #[error("storage error: {0}")]
    Storage(#[from] std::io::Error),
    #[error("unknown asset: {0}")]
    UnknownAsset(String),
}

type Result<T> = std::result::Result<T, CoreError>;

#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize, uniffi::Enum)]
pub enum Choice {
    Keep,
    Delete,
}

/// A photo or video in the library.
#[derive(Debug, Clone, uniffi::Record)]
pub struct Asset {
    pub id: String,
    /// Seconds since 1970.
    pub taken_at: i64,
    /// `year * 100 + month` in the user's time zone, or 0 without a date.
    pub month: u32,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct MonthSummary {
    /// Same encoding as [`Asset::month`].
    pub month: u32,
    pub total: u32,
    pub reviewed: u32,
    pub marked: u32,
}

/// The photos waiting in the deletion list.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct MarkedSummary {
    pub count: u32,
    /// Sum of all sizes that are known.
    pub bytes: u64,
    pub unknown_sizes: u32,
}

#[derive(
    Debug, Clone, Default, PartialEq, Eq, serde::Serialize, serde::Deserialize, uniffi::Record,
)]
pub struct Totals {
    pub deleted_count: u64,
    pub freed_bytes: u64,
}

#[derive(uniffi::Object)]
pub struct Cleaner {
    inner: Mutex<Inner>,
}

struct Inner {
    state: State,
    journal: Journal,
    /// Asset id to month.
    month_of: HashMap<String, u32>,
    /// Asset ids per month, newest first.
    months: BTreeMap<u32, Vec<String>>,
}

impl Inner {
    /// Writes `op` to disk before applying it, so memory never runs ahead.
    fn commit(&mut self, op: Op) -> Result<()> {
        self.journal.append(&op)?;
        self.state.apply(op);
        Ok(())
    }

    /// Marked photos that still exist, newest first.
    fn marked(&self) -> impl Iterator<Item = (&String, Option<u64>)> {
        self.months
            .iter()
            .rev()
            .flat_map(|(_, ids)| ids)
            .filter_map(|id| {
                let decision = self.state.decisions.get(id)?;
                (decision.choice == Choice::Delete).then_some((id, decision.bytes))
            })
    }

    /// The most recent decision made in `month` on a photo that still exists.
    fn last_decided(&self, month: u32) -> Option<&String> {
        self.state
            .history
            .iter()
            .rev()
            .map(|step| &step.id)
            .find(|id| self.month_of.get(*id) == Some(&month))
    }
}

impl Cleaner {
    fn lock(&self) -> MutexGuard<'_, Inner> {
        self.inner
            .lock()
            .unwrap_or_else(|poisoned| poisoned.into_inner())
    }
}

#[uniffi::export]
impl Cleaner {
    /// Opens the saved progress at `path`, or starts fresh if there is none.
    #[uniffi::constructor]
    pub fn open(path: String) -> Result<Self> {
        let (journal, state) = Journal::open(Path::new(&path))?;
        Ok(Self {
            inner: Mutex::new(Inner {
                state,
                journal,
                month_of: HashMap::new(),
                months: BTreeMap::new(),
            }),
        })
    }

    /// Replaces the known photo library. Decisions about photos that are
    /// missing are kept, because access to them may only be restricted.
    pub fn set_library(&self, mut assets: Vec<Asset>) {
        assets.sort_by(|a, b| b.taken_at.cmp(&a.taken_at).then_with(|| a.id.cmp(&b.id)));
        let mut month_of = HashMap::with_capacity(assets.len());
        let mut months: BTreeMap<u32, Vec<String>> = BTreeMap::new();
        for asset in assets {
            if month_of.insert(asset.id.clone(), asset.month).is_none() {
                months.entry(asset.month).or_default().push(asset.id);
            }
        }
        let mut inner = self.lock();
        inner.month_of = month_of;
        inner.months = months;
    }

    /// All months with photos, newest first.
    pub fn months(&self) -> Vec<MonthSummary> {
        let inner = self.lock();
        inner
            .months
            .iter()
            .rev()
            .map(|(&month, ids)| {
                let mut summary = MonthSummary {
                    month,
                    total: ids.len() as u32,
                    reviewed: 0,
                    marked: 0,
                };
                for decision in ids.iter().filter_map(|id| inner.state.decisions.get(id)) {
                    summary.reviewed += 1;
                    summary.marked += u32::from(decision.choice == Choice::Delete);
                }
                summary
            })
            .collect()
    }

    /// The next photos of a month without a decision, newest first.
    pub fn undecided(&self, month: u32, limit: u32) -> Vec<String> {
        let inner = self.lock();
        inner
            .months
            .get(&month)
            .into_iter()
            .flatten()
            .filter(|id| !inner.state.decisions.contains_key(*id))
            .take(limit as usize)
            .cloned()
            .collect()
    }

    pub fn decide(&self, id: String, choice: Choice) -> Result<()> {
        let mut inner = self.lock();
        if !inner.month_of.contains_key(&id) {
            return Err(CoreError::UnknownAsset(id));
        }
        inner.commit(Op::Decide { id, choice })
    }

    pub fn can_undo(&self, month: u32) -> bool {
        self.lock().last_decided(month).is_some()
    }

    /// Takes back the last decision made in `month` and returns its photo.
    pub fn undo(&self, month: u32) -> Result<Option<String>> {
        let mut inner = self.lock();
        let Some(id) = inner.last_decided(month).cloned() else {
            return Ok(None);
        };
        inner.commit(Op::Undo { id: id.clone() })?;
        Ok(Some(id))
    }

    /// Ids in the deletion list, newest first.
    pub fn marked(&self) -> Vec<String> {
        self.lock().marked().map(|(id, _)| id.clone()).collect()
    }

    pub fn marked_summary(&self) -> MarkedSummary {
        let inner = self.lock();
        let mut summary = MarkedSummary {
            count: 0,
            bytes: 0,
            unknown_sizes: 0,
        };
        for (_, bytes) in inner.marked() {
            summary.count += 1;
            match bytes {
                Some(bytes) => summary.bytes = summary.bytes.saturating_add(bytes),
                None => summary.unknown_sizes += 1,
            }
        }
        summary
    }

    /// Ids in the deletion list whose size was not reported yet.
    pub fn marked_without_size(&self) -> Vec<String> {
        self.lock()
            .marked()
            .filter(|(_, bytes)| bytes.is_none())
            .map(|(id, _)| id.clone())
            .collect()
    }

    /// Reports the size of a marked photo. Ignored if it is no longer marked.
    pub fn set_size(&self, id: String, bytes: u64) -> Result<()> {
        let mut inner = self.lock();
        match inner.state.decisions.get(&id) {
            Some(decision) if decision.choice == Choice::Delete => {
                inner.commit(Op::Size { id, bytes })
            }
            _ => Ok(()),
        }
    }

    /// Takes a photo off the deletion list and keeps it.
    pub fn restore(&self, id: String) -> Result<()> {
        let mut inner = self.lock();
        match inner.state.decisions.get(&id) {
            Some(decision) if decision.choice == Choice::Delete => inner.commit(Op::Restore { id }),
            _ => Ok(()),
        }
    }

    /// Call after the system has really deleted these photos.
    pub fn confirm_deleted(&self, ids: Vec<String>) -> Result<()> {
        let mut inner = self.lock();
        inner.commit(Op::Deleted { ids: ids.clone() })?;
        let gone: HashSet<String> = ids.into_iter().collect();
        inner.month_of.retain(|id, _| !gone.contains(id));
        inner.months.retain(|_, ids| {
            ids.retain(|id| !gone.contains(id));
            !ids.is_empty()
        });
        Ok(())
    }

    /// Forgets all decisions of a month so it can be reviewed again.
    pub fn reset_month(&self, month: u32) -> Result<()> {
        let mut inner = self.lock();
        let ids = inner.months.get(&month).cloned().unwrap_or_default();
        inner.commit(Op::Forget { ids })
    }

    pub fn totals(&self) -> Totals {
        self.lock().state.totals.clone()
    }
}
