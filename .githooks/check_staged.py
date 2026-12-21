"""Check the full Git index of this small, text-only skill collection offline."""
import os
import re
import subprocess
import sys
from pathlib import PurePosixPath


# Independent of the working tree, including changes to .gitignore or forced adds.
PRIVATE_FILE = re.compile(
    r"(?i)(?:^|/)(?:\.ssh/|\.env(?:\..+)?$|(?:solution|site|release|credentials|secrets)\.json$"
    r"|id_(?:rsa|ed25519|ecdsa|dsa).*|known_hosts.*|authorized_keys$)"
    r"|\.(?:local\.json|site\.json|pem|key|ppk|p12|pfx|rdp|bak|trn|log|binlog|zip|7z)$"
)
RULES = {
    "SSH or certificate key": r"-----BEGIN (?:[A-Z0-9 ]*PRIVATE KEY|CERTIFICATE)-----"
        r"|PuTTY-User-Key-File-\d+:|\b(?:ssh-(?:rsa|ed25519|dss)|ecdsa-sha2-\S+)\s+[A-Za-z0-9+/]{24,}",
    "access token": r"\b(?:gh[pousr]_[a-z0-9]{20,}|github_pat_\w{30,}|AKIA[A-Z0-9]{16}"
        r"|sk-(?:proj-)?[a-z0-9_-]{32,}|eyJ[\w-]{10,}\.eyJ[\w-]{10,}\.[\w-]+)"
        r"|\b(?:Bearer|Basic)\s+[a-z0-9+/_=.-]{16,}",
    "literal credential": r"""(?<!\w)(["']?)(?:password|passwd|pwd|client[_-]?secret|secret|api[_-]?key|"""
        r"""access[_-]?token|auth[_-]?token|token|accountkey|private[_-]?key|user\s*id|username)"""
        r"""\1\s*[:=]\s*["']?(?![<{$\[\s"']|null\b|true\b|false\b)[^\s"'<>;,}]+""",
    "URL with credentials": r"""(?:https?|ssh|sftp|ftp)://[^/\s"'<>]+@""",
    "private IP": r"(?<![\w.])(?:10\.\d{1,3}|192\.168|172\.(?:1[6-9]|2\d|3[01])|169\.254)"
        r"(?:\.\d{1,3}){2}(?![\w.])|(?<!\w)(?:f[cd][0-9a-f]{2}|fe80):[0-9a-f:]*:",
    "absolute local or share path": r"""(?<![\w])(?:[a-z]:[\\/](?!/)|/(?:home|Users|root)/[^/\s]+/"""
        r"""|\\\\[a-z0-9_.-]+\\[a-z0-9$_.-]+)""",
    "SSH destination": r"""^\s*(?:ssh(?:\.exe)?\s+|(?:HostName|IdentityFile|ProxyJump)\s+)[a-z0-9_@./~-]+"""
        r"""|\bssh(?:Alias|Host|User)["']?\s*[:=]\s*["']?[a-z0-9_]""",
    "Windows machine name": r"\b(?:desktop|laptop|win)-[a-z0-9]{6,}\b",
    "site host": r"""["'](?:machine|targetHost|healthUrl)["']\s*:\s*["']"""
        r"""(?!(?:OP-TEST|OP-EXAMPLE|https://example\.invalid/health)["']|[<$])[^"']+""",
    "personal email": r"(?<![\w.+-])[\w.+-]+@(?!(?:users\.noreply\.github\.com|example\.(?:org|com|net))\b)"
        r"[\w.-]+\.[a-z]{2,}\b",
}
CHECKS = [(label, re.compile(pattern, re.I)) for label, pattern in RULES.items()]
machine = os.environ.get("COMPUTERNAME", "")
if machine:
    CHECKS.append(("local machine name", re.compile(r"(?<![\w.-])" + re.escape(machine) + r"(?![\w-])", re.I)))


def inspect(path, data):
    if PRIVATE_FILE.search(path) and PurePosixPath(path).name != ".env.example":
        yield 0, "private configuration, key or artifact"
        return
    try:
        text = data.decode("utf-8-sig")
        if "\x00" in text:
            raise ValueError
    except ValueError:
        yield 0, "binary or non-UTF-8 content needs manual review"
        return
    for number, line in enumerate(text.splitlines(), 1):
        for label, check in CHECKS:
            if check.search(line):
                yield number, label


def main():
    index = subprocess.check_output(["git", "ls-files", "--stage", "-z"])
    blocked = False
    with subprocess.Popen(["git", "cat-file", "--batch"], stdin=subprocess.PIPE,
                          stdout=subprocess.PIPE) as reader:
        for entry in index.split(b"\0"):
            if not entry:
                continue
            meta, raw_path = entry.split(b"\t", 1)
            mode, oid, stage = meta.split()
            path = os.fsdecode(raw_path)
            if mode not in (b"100644", b"100755") or stage != b"0":
                sys.exit(f"Blocked non-regular or unmerged entry: {path!r}")
            reader.stdin.write(oid + b"\n")
            reader.stdin.flush()
            actual, kind, size = reader.stdout.readline().split()
            if actual != oid or kind != b"blob":
                sys.exit(f"Cannot review Git object: {path!r}")
            data = reader.stdout.read(int(size))
            if len(data) != int(size) or reader.stdout.read(1) != b"\n":
                sys.exit("Incomplete Git object; check aborted.")
            for line, label in inspect(path, data):
                print(f"{path!r}:{line}: {label}", file=sys.stderr)
                blocked = True
    if reader.returncode:
        sys.exit("Git object read failed.")
    if blocked:
        sys.exit("Commit blocked. Remove private data from the index and stage the corrected files.")
    print("Sensitive data check passed (Git index).")


if __name__ == "__main__":
    main()
