//! Optional firmware accelerometer backend. No hardware paths are assumed here.
use super::{Demand, Orientation, Sender, publish};
use std::{fs, path::Path, thread, time::{Duration, Instant}};
use tracing::{info, warn};

fn axes(text: &str) -> Option<[f64; 3]> {
    let mut values = [None; 3];
    for field in text.trim().split(';') {
        let (key, value) = field.trim().split_once('=')?;
        let index = match key.trim() { "x" => 0, "y" => 1, "z" => 2, _ => return None };
        let value: f64 = value.trim().parse().ok()?;
        if !value.is_finite() { return None; }
        values[index] = Some(value);
    }
    Some([values[0]?, values[1]?, values[2]?])
}

fn axis(value: &str) -> Option<(usize, f64)> {
    Some(match value.trim() {
        "x" => (0, 1.0), "-x" => (0, -1.0),
        "y" => (1, 1.0), "-y" => (1, -1.0),
        "z" => (2, 1.0), "-z" => (2, -1.0), _ => return None,
    })
}

fn classify(values: [f64; 3], map: [(usize, f64); 2]) -> Orientation {
    let x = values[map[0].0] * map[0].1;
    let y = values[map[1].0] * map[1].1;
    let magnitude = values.iter().map(|v| v * v).sum::<f64>().sqrt();
    // Keep the previous rotation when flat, near a diagonal, or in free fall.
    // A ratio also works with firmware reporting either g, mg or raw counts.
    if magnitude < 1.0 || x.abs().max(y.abs()) < magnitude * 0.72 {
        return Orientation::Undefined;
    }
    if y.abs() >= x.abs() {
        if y >= 0.0 { Orientation::Normal } else { Orientation::BottomUp }
    } else if x >= 0.0 { Orientation::LeftUp } else { Orientation::RightUp }
}

pub(super) fn monitor(events: &Sender<Orientation>, demand: &Demand, path: &Path) {
    let mapping = std::env::var("DENIAL_SENSOR_AXES").unwrap_or_else(|_| "x,-y".into());
    let Some((x, y)) = mapping.split_once(',').and_then(|(x, y)| Some((axis(x)?, axis(y)?))) else {
        warn!(%mapping, "invalid firmware sensor axes");
        return;
    };
    if x.0 == y.0 { warn!(%mapping, "firmware sensor axes must differ"); return; }
    info!(path = %path.display(), axes = %mapping, "using firmware orientation sensor");
    let mut published = None;
    let mut candidate = Orientation::Undefined;
    let mut since = Instant::now();
    let mut failed = false;
    loop {
        if !demand.wanted() {
            candidate = Orientation::Undefined;
            demand.wait_until_wanted();
        }
        let reading = fs::read_to_string(path).ok().and_then(|text| axes(&text));
        let Some(reading) = reading else {
            if !failed { warn!(path = %path.display(), "firmware accelerometer read failed; retaining rotation"); }
            failed = true;
            thread::sleep(Duration::from_secs(2));
            continue;
        };
        failed = false;
        let next = classify(reading, [x, y]);
        if next != candidate {
            candidate = next;
            since = Instant::now();
        } else if since.elapsed() >= Duration::from_millis(500) {
            // Stable flat readings leave the screen alone. Re-arm deduplication
            // so picking the pen up in the same direction is a fresh event.
            if next == Orientation::Undefined {
                published = None;
            } else if publish(events, &mut published, next).is_err() {
                return;
            }
        }
        thread::sleep(Duration::from_millis(200));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn firmware_readings_preserve_all_three_axes() {
        assert_eq!(axes("x=14;y=-20;z=1029\n"), Some([14.0, -20.0, 1029.0]));
        for text in ["x=1;y=2", "x=1;y=2;z=NaN", "x=1;x=2;z=3"] { assert_eq!(axes(text), None); }
    }
    #[test]
    fn cardinal_flat_and_diagonal_readings() {
        let map = [(0, 1.0), (1, -1.0)];
        for (values, expected) in [
            ([0.0, -1000.0, 0.0], Orientation::Normal),
            ([0.0, 1000.0, 0.0], Orientation::BottomUp),
            ([1000.0, 0.0, 0.0], Orientation::LeftUp),
            ([-1000.0, 0.0, 0.0], Orientation::RightUp),
            ([18.0, -28.0, 1027.0], Orientation::Undefined),
            ([707.0, 707.0, 0.0], Orientation::Undefined),
            ([0.0, 0.0, 0.0], Orientation::Undefined),
        ] { assert_eq!(classify(values, map), expected); }
    }
}
