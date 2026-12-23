use std::fs::{self, File, OpenOptions};
use std::io::{self, BufRead, BufReader, Write};
use std::path::Path;

use crate::state::{Op, State};

/// Append-only log with one JSON operation per line. Each swipe costs one
/// small write, no matter how many decisions there already are.
pub struct Journal {
    file: File,
}

impl Journal {
    /// Replays the log and compacts it into a single snapshot.
    pub fn open(path: &Path) -> io::Result<(Self, State)> {
        let mut state = State::default();
        match File::open(path) {
            Ok(file) => {
                for line in BufReader::new(file).split(b'\n') {
                    // A crash can leave a half-written line behind. Skipping
                    // it loses one swipe instead of all progress.
                    if let Ok(op) = serde_json::from_slice(&line?) {
                        state.apply(op);
                    }
                }
            }
            Err(error) if error.kind() == io::ErrorKind::NotFound => {}
            Err(error) => return Err(error),
        }

        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        let temporary = path.with_extension("tmp");
        let mut file = File::create(&temporary)?;
        write_line(&mut file, &Op::Snapshot(state.clone()))?;
        file.sync_all()?;
        fs::rename(&temporary, path)?;

        let file = OpenOptions::new().append(true).open(path)?;
        Ok((Self { file }, state))
    }

    pub fn append(&mut self, op: &Op) -> io::Result<()> {
        write_line(&mut self.file, op)
    }
}

fn write_line(file: &mut File, op: &Op) -> io::Result<()> {
    let mut line = serde_json::to_vec(op)?;
    line.push(b'\n');
    file.write_all(&line)
}
