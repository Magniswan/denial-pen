use std::ffi::CStr;
use std::path::PathBuf;
use std::process::Command;

fn helper() -> Option<PathBuf> {
    let path = PathBuf::from(std::env::var_os("DENIAL_PEN_VOLUME_HELPER")?);
    (path.is_absolute() && path.is_file()).then_some(path)
}

pub(super) fn enabled(sink: &CStr) -> bool {
    sink.to_bytes() == b"denial_speaker" && helper().is_some()
}

fn parse_level(output: &[u8]) -> Option<f64> {
    let percent: u8 = std::str::from_utf8(output).ok()?.trim().parse().ok()?;
    (percent <= 100).then_some(f64::from(percent) / 100.0)
}

fn call(args: &[&str]) -> Option<f64> {
    let output = Command::new(helper()?).args(args).output().ok()?;
    output.status.success().then_some(())?;
    parse_level(&output.stdout)
}

pub(super) fn read() -> Option<f64> { call(&["get"]) }

pub(super) fn set(level: f64) -> Option<f64> {
    if !level.is_finite() { return None; }
    let percent = (level.clamp(0.0, 1.0) * 100.0).round() as u8;
    call(&["set", &percent.to_string()])
}

pub(super) fn toggle() -> Option<f64> { call(&["toggle"]) }

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn native_volume_preserves_zero_and_rejects_bad_values() {
        assert_eq!(parse_level(b"0\n"), Some(0.0));
        assert_eq!(parse_level(b"35\n"), Some(0.35));
        assert_eq!(parse_level(b"100\n"), Some(1.0));
        for data in [b"101".as_slice(), b"-1", b"NaN", b"", b"0\n100", b"volume=100"] {
            assert_eq!(parse_level(data), None);
        }
    }
}
