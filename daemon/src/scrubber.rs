//! Always-on secret scrubbing for T3 Code titles, file paths, commands, and errors.

use std::sync::LazyLock;

use regex::Regex;

/// Maximum length of a scrubbed summary line emitted on the wire.
pub const MAX_SUMMARY_CHARS: usize = 160;

static BEARER_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)(authorization\s*[:=]\s*bearer\s+|bearer\s+)[A-Za-z0-9._\-+/=]{8,}").unwrap_or_else(|_| unreachable!()));

static TOKEN_PREFIX_RE: LazyLock<Regex> = LazyLock::new(|| {
   Regex::new(r"\b(?:sk-[A-Za-z0-9_\-]{12,}|ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|xox[baprs]-[A-Za-z0-9\-]{10,}|glpat-[A-Za-z0-9_\-]{16,})\b")
      .unwrap_or_else(|_| unreachable!())
});

static JWT_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"\beyJ[A-Za-z0-9_\-]{6,}\.eyJ[A-Za-z0-9_\-]{6,}\.[A-Za-z0-9_\-]{6,}\b").unwrap_or_else(|_| unreachable!()));

static ENV_SECRET_RE: LazyLock<Regex> = LazyLock::new(|| {
   Regex::new(r"(?i)\b([A-Z0-9_]*(?:TOKEN|SECRET|PASSWORD|PASSWD|API_KEY|APIKEY|PRIVATE_KEY|ACCESS_KEY|CREDENTIAL)[A-Z0-9_]*)\s*=\s*([^\s;&|'`]+)").unwrap_or_else(|_| unreachable!())
});

static URL_CREDS_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)(https?://)([^/\s:@]+):([^/\s@]+)@").unwrap_or_else(|_| unreachable!()));

static URL_QUERY_SECRET_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)([?&](?:token|key|api_key|apikey|secret|password|sig|signature|auth)=)([^&\s]+)").unwrap_or_else(|_| unreachable!()));

static SENSITIVE_FILE_RE: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"(?i)(?:^|[/\\])(\.env(?:\.[A-Za-z0-9._\-]+)?|[^/\\\s]+\.(?:pem|key|p12|pfx|jks|kdbx))\b").unwrap_or_else(|_| unreachable!()));

/// Strips credentials, tokens, JWTs, sensitive env assignments, URL secrets, and
/// collapses whitespace/newlines to a bounded single-line display string.
///
/// This function is idempotent: `scrub_text(&scrub_text(s)) == scrub_text(s)`.
#[must_use]
pub fn scrub_text(input: &str) -> String {
   let single_line: String = input.chars().map(|ch| if ch.is_control() { ' ' } else { ch }).collect();
   let collapsed = single_line.split_whitespace().collect::<Vec<_>>().join(" ");

   let s = BEARER_RE.replace_all(&collapsed, "${1}[REDACTED]");
   let s = TOKEN_PREFIX_RE.replace_all(&s, "[REDACTED]");
   let s = JWT_RE.replace_all(&s, "[REDACTED_JWT]");
   let s = ENV_SECRET_RE.replace_all(&s, "${1}=[REDACTED]");
   let s = URL_CREDS_RE.replace_all(&s, "${1}[REDACTED]@");
   let s = URL_QUERY_SECRET_RE.replace_all(&s, "${1}[REDACTED]");
   let s = SENSITIVE_FILE_RE.replace_all(&s, "/[SENSITIVE_FILE]");

   truncate_chars(&s, MAX_SUMMARY_CHARS)
}

/// Converts a raw filesystem path into a compact, secret-scrubbed relative label
/// (at most the last 3 path segments, with `.env`/`.pem`/`.key` masked).
#[must_use]
pub fn scrub_path(raw_path: &str) -> String {
   let normalized = raw_path.replace('\\', "/");
   let parts: Vec<&str> = normalized.split('/').filter(|p| !p.is_empty()).collect();
   let tail = if parts.len() > 3 { parts[parts.len() - 3..].join("/") } else { parts.join("/") };
   scrub_text(&tail)
}

fn truncate_chars(input: &str, max_chars: usize) -> String {
   let count = input.chars().count();
   if count <= max_chars {
      return input.to_owned();
   }
   let kept: String = input.chars().take(max_chars.saturating_sub(1)).collect();
   format!("{kept}…")
}

#[cfg(test)]
mod tests {
   use super::*;

   #[test]
   fn scrubs_api_keys_bearers_jwts_and_env_vars() {
      let raw = "curl -H 'Authorization: Bearer supersecrettoken12345' https://user:pass@api.example.com/v1?api_key=abc123456 API_TOKEN=xyz999 sk-proj-1234567890abcdef";
      let clean = scrub_text(raw);
      assert!(!clean.contains("supersecrettoken12345"));
      assert!(!clean.contains("user:pass"));
      assert!(!clean.contains("abc123456"));
      assert!(!clean.contains("xyz999"));
      assert!(!clean.contains("sk-proj-1234567890abcdef"));
      assert!(clean.contains("[REDACTED]"));
   }

   #[test]
   fn scrubs_jwt_and_sensitive_filenames() {
      let jwt = "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U";
      assert_eq!(scrub_text(jwt), "[REDACTED_JWT]");

      let path = scrub_path(r"R:\Git.Local\KofTwentyTwo\Vigilia\.env.production");
      assert!(!path.contains(".env.production"));
      assert!(path.contains("[SENSITIVE_FILE]"));

      let key_path = scrub_path("/Users/james/certs/server.pem");
      assert!(!key_path.contains("server.pem"));
   }

   #[test]
   fn scrub_is_idempotent_and_bounded() {
      let long = format!("echo {} {}", "a".repeat(300), "ghp_1234567890abcdefghij123456");
      let once = scrub_text(&long);
      let twice = scrub_text(&once);
      assert_eq!(once, twice);
      assert!(once.chars().count() <= MAX_SUMMARY_CHARS);
   }
}
