use tokio::process::Command;

pub async fn shutdown() -> std::io::Result<std::process::Output> {
    Command::new("systemctl").arg("poweroff").output().await
}

pub async fn reboot() -> std::io::Result<std::process::Output> {
    Command::new("systemctl").arg("reboot").output().await
}

pub async fn lock_screen(custom_cmd: Option<&str>) -> std::io::Result<tokio::process::Child> {
    if let Some(cmd) = custom_cmd
        && !cmd.trim().is_empty()
    {
        Command::new("sh").args(["-c", cmd.trim()]).spawn()
    } else {
        Command::new("loginctl").arg("lock-session").spawn()
    }
}

pub async fn unlock_screen(custom_cmd: Option<&str>) -> std::io::Result<tokio::process::Child> {
    if let Some(cmd) = custom_cmd
        && !cmd.trim().is_empty()
    {
        Command::new("sh").args(["-c", cmd.trim()]).spawn()
    } else {
        Command::new("loginctl").arg("unlock-session").spawn()
    }
}

pub async fn restart_host() -> std::io::Result<std::process::Output> {
    Command::new("systemctl")
        .args(["--user", "restart", "frankn-host"])
        .output()
        .await
}

/// Checks whether the active graphical session is locked.
///
/// Works from systemd user services where `XDG_SESSION_ID` is typically unset
/// by inspecting `loginctl list-sessions` for active `wayland`/`x11` sessions
/// and checking `LockedHint`, with a fallback check for common Wayland lockers.
pub async fn is_screen_locked() -> bool {
    if let Ok(output) = Command::new("loginctl")
        .args(["list-sessions", "--no-legend"])
        .output()
        .await
    {
        let listing = String::from_utf8_lossy(&output.stdout);
        for line in listing.lines() {
            let Some(sid) = line.split_whitespace().next() else {
                continue;
            };
            if let Ok(props) = Command::new("loginctl")
                .args([
                    "show-session",
                    sid,
                    "-p",
                    "Type",
                    "-p",
                    "State",
                    "-p",
                    "LockedHint",
                ])
                .output()
                .await
            {
                let text = String::from_utf8_lossy(&props.stdout);
                let mut session_type = "";
                let mut state = "";
                let mut locked = false;
                for prop in text.lines() {
                    if let Some(v) = prop.strip_prefix("Type=") {
                        session_type = v.trim();
                    } else if let Some(v) = prop.strip_prefix("State=") {
                        state = v.trim();
                    } else if let Some(v) = prop.strip_prefix("LockedHint=") {
                        locked = v.trim().eq_ignore_ascii_case("yes");
                    }
                }
                if (session_type == "wayland" || session_type == "x11") && state == "active" {
                    if locked {
                        return true;
                    }
                }
            }
        }
    }

    // Fallback for lockers that may not update loginctl's LockedHint
    for locker in ["hyprlock", "swaylock", "gtklock"] {
        if let Ok(status) = Command::new("pgrep").args(["-x", locker]).output().await
            && status.status.success()
        {
            return true;
        }
    }
    false
}

pub async fn get_system_log(
    unit: &Option<String>,
    lines: &Option<u32>,
    priority: &Option<String>,
    since: &Option<String>,
    grep: &Option<String>,
) -> std::io::Result<std::process::Output> {
    let mut cmd = Command::new("journalctl");
    cmd.arg("--no-pager");

    let since_val = since
        .as_deref()
        .filter(|s| !s.trim().is_empty())
        .unwrap_or("-5m");
    cmd.args(["--since", since_val]);

    let n = lines.unwrap_or(200);
    cmd.args(["--lines", &n.to_string()]);

    if let Some(u) = unit
        && !u.trim().is_empty()
    {
        cmd.arg(format!("--unit={}", u.trim()));
    }

    if let Some(p) = priority
        && !p.trim().is_empty()
    {
        cmd.arg(format!("--priority={}", p.trim()));
    }

    if let Some(g) = grep
        && !g.trim().is_empty()
    {
        cmd.arg(format!("--grep={}", g.trim()));
        cmd.arg("--case-sensitive=false");
    }

    cmd.output().await
}
