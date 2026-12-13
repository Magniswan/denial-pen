//! Supported pen firmware has no PAM service. This credential belongs only to
//! its Denial session and is never consulted by the OS account helpers.
use super::*;
use argon2::Argon2;
use argon2::password_hash::{PasswordHash, PasswordHasher, PasswordVerifier, SaltString};
use std::fs::OpenOptions;
use std::io::Read;
use std::os::unix::fs::{MetadataExt, OpenOptionsExt};
use std::path::PathBuf;

pub(super) fn enabled() -> bool {
    static ENABLED: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *ENABLED.get_or_init(|| {
        std::env::var_os("DENIAL_PEN_SESSION_AUTH").as_deref() == Some("1".as_ref())
            && unsafe {
                libc::getuid() == 0 && libc::geteuid() == 0 && libc::getgid() == libc::getegid()
            }
            && std::fs::read("/proc/device-tree/compatible").is_ok_and(|bytes| {
                // Build-time allowlist. Never accept a board identity from the session environment.
                let boards = option_env!("DENIAL_PEN_BOARDS")
                    .unwrap_or("rockchip,rk3562-orange-v10;rockchip,rk3562-y02-v10");
                bytes.split(|b| *b == 0).any(|name| {
                    !name.is_empty() && boards.split(';').any(|board| board.as_bytes() == name)
                })
            })
    })
}

fn path() -> io::Result<PathBuf> {
    let dir = std::env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .filter(|dir| dir.is_absolute())
        .ok_or(io::ErrorKind::InvalidInput)?;
    Ok(dir.join("denial/session-password"))
}

fn record() -> io::Result<Option<String>> {
    let file = match OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_NOFOLLOW | libc::O_NONBLOCK)
        .open(path()?)
    {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(None),
        other => other?,
    };
    let meta = file.metadata()?;
    if !meta.is_file()
        || meta.uid() != unsafe { libc::getuid() }
        || meta.mode() & 0o077 != 0
        || meta.len() > 512
    {
        return Err(io::ErrorKind::InvalidData.into());
    }
    let mut value = String::new();
    file.take(513).read_to_string(&mut value)?;
    let hash = PasswordHash::new(&value).map_err(|_| io::ErrorKind::InvalidData)?;
    if hash.algorithm.as_str() != "argon2id" {
        return Err(io::ErrorKind::InvalidData.into());
    }
    Ok(Some(value))
}

pub(super) fn absent() -> bool {
    matches!(record(), Ok(None))
}

fn matches(hash: &str, value: &SecureString) -> bool {
    PasswordHash::new(hash).is_ok_and(|hash| {
        Argon2::default()
            .verify_password(value.as_bytes(), &hash)
            .is_ok()
    })
}

pub(super) struct PenPassword;
impl AuthenticationBackend for PenPassword {
    fn available(&self) -> bool {
        true
    }
    fn unavailable_reason(&self) -> String {
        String::new()
    }
    fn validate_account(&self) -> Result<(), String> {
        record()
            .map(|_| ())
            .map_err(|_| "Unreadable session credential".into())
    }
    fn authenticate(
        &mut self,
        _: &str,
        ask: &mut dyn FnMut(PromptStyle, &str) -> Option<SecureString>,
        cancelled: &dyn Fn() -> bool,
    ) -> BackendResult {
        let Some(value) = ask(PromptStyle::EchoOff, "Denial 锁屏密码") else {
            return BackendResult::Cancelled;
        };
        let matched = record().is_ok_and(|hash| hash.is_some_and(|h| matches(&h, &value)));
        if cancelled() {
            BackendResult::Cancelled
        } else if matched {
            BackendResult::Success
        } else {
            BackendResult::Failure
        }
    }
}

pub(crate) fn settings() -> Result<(), Box<dyn Error>> {
    if !enabled() {
        return Err("not a pen session".into());
    }
    let mut input = io::BufReader::new(io::stdin());
    let command = read_bounded_line(&mut input)?.ok_or("missing action")?;
    if command == b"status" {
        println!(
            "{}",
            if record()?.is_some() {
                "configured"
            } else {
                "unset"
            }
        );
        return Ok(());
    }
    if command != b"set" && command != b"clear" {
        return Err("unknown action".into());
    }
    let mut read_secret = || -> io::Result<SecureString> {
        Ok(SecureString {
            bytes: read_bounded_line(&mut input)?.ok_or(io::ErrorKind::UnexpectedEof)?,
        })
    };
    let old = read_secret()?;
    let store = pin::PinStore::at(path()?);
    let _lock = store.change_lock()?;
    if !match record()? {
        Some(hash) => matches(&hash, &old),
        None => command == b"set" && old.as_bytes().is_empty(),
    } {
        return Err("current password incorrect".into());
    }
    if command == b"clear" {
        let pins = pin::PinStore::for_current_user().ok_or("no PIN directory")?;
        if pins.load()?.is_some() {
            return Err("remove the PIN first".into());
        }
        let path = path()?;
        std::fs::remove_file(&path)?;
        std::fs::File::open(path.parent().ok_or("missing parent")?)?.sync_all()?;
        return Ok(());
    }
    let new = read_secret()?;
    let confirm = read_secret()?;
    let length = std::str::from_utf8(new.as_bytes())?.chars().count();
    if !(6..=128).contains(&length) || new.as_bytes() != confirm.as_bytes() {
        return Err("password length or confirmation invalid".into());
    }
    let mut salt = [0; 16];
    pin::fill_random(&mut salt)?;
    let salt = SaltString::encode_b64(&salt).map_err(|_| "salt encoding failed")?;
    let hash = Argon2::default()
        .hash_password(new.as_bytes(), &salt)
        .map_err(|_| "password hashing failed")?;
    store.replace(hash.to_string().as_bytes())?;
    Ok(())
}
