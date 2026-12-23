use std::collections::{HashMap, HashSet, VecDeque};

use serde::{Deserialize, Serialize};

use crate::{Choice, Totals};

const MAX_HISTORY: usize = 500;

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Decision {
    pub choice: Choice,
    /// Only known for photos marked for deletion.
    pub bytes: Option<u64>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Step {
    pub id: String,
    pub previous: Option<Decision>,
}

/// Everything that survives a restart.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct State {
    pub decisions: HashMap<String, Decision>,
    pub history: VecDeque<Step>,
    pub totals: Totals,
}

/// A change to [`State`], stored as one line of the journal. Renaming a
/// variant or field makes existing journals unreadable.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub enum Op {
    Snapshot(State),
    Decide { id: String, choice: Choice },
    Undo { id: String },
    Restore { id: String },
    Size { id: String, bytes: u64 },
    Deleted { ids: Vec<String> },
    Forget { ids: Vec<String> },
}

impl State {
    pub fn apply(&mut self, op: Op) {
        match op {
            Op::Snapshot(state) => *self = state,
            Op::Decide { id, choice } => {
                let decision = Decision {
                    choice,
                    bytes: None,
                };
                let previous = self.decisions.insert(id.clone(), decision);
                self.history.push_back(Step { id, previous });
                if self.history.len() > MAX_HISTORY {
                    self.history.pop_front();
                }
            }
            Op::Undo { id } => {
                let Some(index) = self.history.iter().rposition(|step| step.id == id) else {
                    return;
                };
                match self.history.remove(index).and_then(|step| step.previous) {
                    Some(previous) => self.decisions.insert(id, previous),
                    None => self.decisions.remove(&id),
                };
            }
            Op::Restore { id } => {
                if let Some(decision) = self.decisions.get_mut(&id) {
                    *decision = Decision {
                        choice: Choice::Keep,
                        bytes: None,
                    };
                }
            }
            Op::Size { id, bytes } => {
                if let Some(decision) = self.decisions.get_mut(&id) {
                    decision.bytes = Some(bytes);
                }
            }
            Op::Deleted { ids } => {
                for id in &ids {
                    if let Some(decision) = self.decisions.get(id)
                        && decision.choice == Choice::Delete
                    {
                        self.totals.deleted_count += 1;
                        self.totals.freed_bytes = self
                            .totals
                            .freed_bytes
                            .saturating_add(decision.bytes.unwrap_or(0));
                    }
                }
                self.forget(ids);
            }
            Op::Forget { ids } => self.forget(ids),
        }
    }

    fn forget(&mut self, ids: Vec<String>) {
        let ids: HashSet<String> = ids.into_iter().collect();
        self.decisions.retain(|id, _| !ids.contains(id));
        self.history.retain(|step| !ids.contains(&step.id));
    }
}
