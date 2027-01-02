#!/usr/bin/env python3
"""Rebrand the RustDesk client tree to Remlay.

Run from the repository root after merging upstream:

    python3 res/rebrand/rebrand.py            # preview, prints what would change
    python3 res/rebrand/rebrand.py --apply    # rewrite files and rename them

It is idempotent: a tree that is already rebranded is left alone.

What changes is what a user or the operating system sees, and whatever would
collide with a RustDesk install on the same machine: the executable and package
names, install paths, service and desktop files, bundle and D-Bus identifiers,
the URL scheme, artifact names and display strings.

Links the app opens (website, downloads, privacy, server setup) point at the
Remlay repositories; links into the RustDesk manual stay.

What stays: internal identifiers (crate, function, class and env var names),
temp file and pipe names, names of third-party drivers and prebuilt helpers,
references to upstream repositories, translation files and translation keys
(`src/lang` is substituted at runtime, see `src/lang.rs`), templates that are
filled in with the app name at runtime or at build time (macOS privileges
scripts, MSI sources) and the updater, which only verifies upstream release
artifacts and is off for a renamed client.

Source code (CODE_DIRS) only gets the renames listed in RENAME_CODE, so a name
upstream adds later is left alone until someone decides it is user-visible.
Packaging, build and platform project files get every remaining occurrence
renamed (RENAME_ALL), minus PROTECT.
"""

import argparse
import os
import re
import subprocess
import sys

NEW = "Remlay"
NEW_LOWER = "remlay"

# Directories and files that are never touched, relative to the repository root.
SKIP_DIRS = (
    ".git",
    "target",
    "libs/hbb_common",
    "src/lang",
    "docs",
    "res/rebrand",
    "res/msi",
    "res/update",
    "res/vcpkg",
    "src/platform/privileges_scripts",
    "src/updater",
    "src/update_metadata",
    "flutter/build",
    "flutter/.dart_tool",
    "flutter/ios/Pods",
    "flutter/macos/Pods",
    "vcpkg_installed",
    "third_party",
)
SKIP_FILES = (
    "Cargo.lock",
    "LICENCE",
    "AGENTS.md",
    "README.md",
    "flutter/pubspec.lock",
    "libs/portable/Cargo.lock",
    "src/lang.rs",
    "src/custom_server.rs",
    "src/updater.rs",
    "src/update_metadata.rs",
    "src/update_metadata_tests.rs",
    "src/update_hash.rs",
    "src/manual_update.rs",
    "src/platform/macos/update_temp.rs",
)
SKIP_FILE_PREFIXES = (
    "src/platform/windows/verified_update",
    "src/platform/macos/verified_dmg",
    ".github/workflows/third-party-",
)

# Source code: only RENAME_CODE applies below these.
CODE_DIRS = ("src", "libs", "flutter/lib", "flutter/test", "examples")

# Text matching one of these is kept as is.
PROTECT = [
    # upstream organisations, repositories and sites
    r"rustdesk-org(?:/[\w.\-]+)?",
    r"github\.com[:\d]*/rustdesk/[^\s\"'<>)\]]*",
    r"[\w.@-]*github\.com[:\d]*/\w+/rustdesk[\w./-]*",
    r"github\.com/fufesou/RustDeskIddDriver",
    r"(?<![\w/])rustdesk/rustdesk(?![\w/])",
    r"rustdesk/pty_based_[\d.]+",
    r"rustdesk-patches",
    r"\bubuntu18\.04-rustdesk\b",  # run-on-arch Dockerfile identifier
    r"ko-fi\.com/rustdesk",
    r"reddit\.com/r/rustdesk\S*",
    r"[\w.-]*rustdesk\.com[^\s\"'<>)\]]*",
    r"[\w.-]*example\.com/rustdesk[\w./-]*",
    r"rustdesk <info@",
    r"RustDesk <support@",
    r"rustdesk-server(?:-pro)?",
    # translation keys
    r"translate\((['\"])(?:(?!\1).)*\1\)",
    # app-name checks: the string is compared against, not shown
    r"\.eq\(\"RustDesk\"\)",
    r"[!=]= \"RustDesk\"",
    r"\"RustDesk\" [!=]=",
    r"replace\(\"RustDesk\"",
    r"replace\(\"rustdesk\"",
    r"contains\(\"RustDesk\"\)",
    r"if app name is not \"RustDesk\"",
    r"contains\('rustdesk'\)",
    r"indexOf\('rustdesk'\)",
    r"curOP\.value (?:==|!=|=) 'rustdesk'",
    r"replace\(\"com\.carriez\.rustdesk\"",
    r"info\(\"com\.carriez\.rustdesk\"\)",
    r"\(\"com\.carriez\.rustdesk\", true\)",
    r"loadLibrary\(\"rustdesk\"\)",
    # identifiers
    r"[A-Za-z0-9_]*RUSTDESK[A-Z0-9_]*",
    r"lib(?:lib)?rustdesk",
    r"\w*rustdesk_interval\w*",
    r"\w*RustDesk_?[Ii]nterval\w*",
    r"\bis_rustdesk\b",
    r"\w+_by_rustdesk\b",
    r"\w*_rustdesk_(?:main_window_process|servers|app_name|virtual_display|release_url|root_domain|password_tip)\w*",
    r"rustdesk_(?:idd|core_main|is_disable_installation|virtual_displays|printer_)\w*",
    r"upgrade_(?:remote_)?rustdesk_\w*",
    r"\w*RustDesk(?:CoreMain|Idd|VirtualDisplays|VD|MultiWindowManager|Terminal|Plugin|PrinterDriver|PrivacyWindow|TestCerts|TempTopMostWindow)\w*",
    r"[Rr]ustdeskImpl",
    r"rustDeskWinManager",
    r"idShowRustDesk",
    r"rustdesk_terminal\.dart",
    r"rustdeskLocalFonts",
    r"customModule=\"RustDesk\"",
    # third-party drivers and prebuilt helpers
    r"RuntimeBroker_rustdesk\.exe",
    r"RustDesk v4 Printer Driver",
    r"RustDesk Printer",
    r"RustDesk Idd Driver",
    r"RustDesk\.wxs",
    r"rustdesk-portable-packer",
    # temp files and update artifacts shared with the updater
    r"(?<!\w)\.rustdesk[-_\w]*",
    r"rustdesk-update[\w.\-]*",
    r"rustdesk-verified-",
    r"rustdesk_(?:root_)?update\.\w+",
    # fixtures
    r"RustDesk-Admin(?:-Admin)?",
    r"rustdesk[-_][\w-]*test[\w{}-]*",
    r"rustdesk_(?:e2e|rename|read)_\w+",
    r"test_rustdesk\.log",
]

IDENTIFIERS = [
    (r"com\.carriez\.rustdesk", "com.remlay.remlay"),
    (r"com\.carriez\.RustDesk", "com.remlay.Remlay"),
    (r"com\.rustdesk\.RustDesk", "com.remlay.Remlay"),
    (r"org\.rustdesk\.rustdesk", "org.remlay.remlay"),
    (r"dyn\.com\.rustdesk\.owner", "dyn.com.remlay.owner"),
    # Android keeps its Java namespace (JNI symbols depend on it), only the
    # application id changes. The same goes for the GTK application id.
    (r'applicationId "com\.carriez\.flutter_hbb"', 'applicationId "com.remlay.app"'),
    (r'APPLICATION_ID "com\.carriez\.flutter_hbb"', 'APPLICATION_ID "com.remlay.remlay"'),
    (r"PRODUCT_BUNDLE_IDENTIFIER = com\.carriez\.flutterHbb$", "PRODUCT_BUNDLE_IDENTIFIER = com.remlay.remlay"),
    (r"com\.carriez\.flutterHbb", "com.remlay.app"),
]

# Source code: install paths, executable and bundle names, the URL scheme, command
# lines shown to the user and the product name as a word of its own.
RENAME_CODE = IDENTIFIERS + [
    (r"(/usr/(?:share|lib|bin|local)|\{dir\}/share|/root/\.config)/rustdesk\b", r"\1/remlay"),
    (r"\brustdesk((?:-link)?\.desktop|\.service|\.pid|_service\.(?:err|out))\b", r"remlay\1"),
    (r"\brustdesk\.exe\b", "remlay.exe"),
    (r"\bRustDesk\.exe\b", "Remlay.exe"),
    (r"\bRustDesk\.app\b", "Remlay.app"),
    (r"/MacOS/RustDesk\b", "/MacOS/Remlay"),
    (r"\brustdesk-sciter\b", "remlay-sciter"),
    (r"\brustdesk://", "remlay://"),
    (r"\brustdesk --", "remlay --"),
    (r"(?<![A-Za-z0-9_])RustDesk(?![A-Za-z0-9_])", NEW),
]

# Everything else: whatever is left after PROTECT.
RENAME_ALL = IDENTIFIERS + [
    (r"com\.rustdesk\b", "com.remlay"),
    (r"RustDesk", NEW),
    (r"Rustdesk", NEW),
    (r"rustdesk", NEW_LOWER),
]

# Links the app opens. Documentation links keep pointing at the RustDesk manual.
HOME = "https://github.com/Remlay/remlay"
SERVER_HOME = "https://github.com/Remlay/remlay-server"
LINKS = [
    (r"https?://rustdesk\.com/privacy(?:\.html)?", HOME + "#privacy"),
    (r"https://rustdesk\.com/download", HOME + "/releases"),
    (r"https://rustdesk\.com/pricing", SERVER_HOME),
    (r"https://rustdesk\.com/blog/id-relay-set/", SERVER_HOME),
    (r"https://rustdesk\.com/?(?=['\"])", HOME),
    (r"Text\('rustdesk\.com'", "Text('github.com/Remlay/remlay'"),
]

# Files renamed on disk; the rules above rename the references to them.
RENAME_FILES = [
    ("res/rustdesk.service", "res/remlay.service"),
    ("res/rustdesk.desktop", "res/remlay.desktop"),
    ("res/rustdesk-link.desktop", "res/remlay-link.desktop"),
    ("flatpak/rustdesk.json", "flatpak/remlay.json"),
    (
        "flatpak/com.rustdesk.RustDesk.metainfo.xml",
        "flatpak/com.remlay.Remlay.metainfo.xml",
    ),
]

SLASH_COMMENT_EXT = {
    ".rs", ".dart", ".c", ".cc", ".cpp", ".h", ".hpp", ".kt", ".java", ".swift",
    ".m", ".mm", ".gradle", ".js", ".ts", ".tis", ".css", ".proto",
}
HASH_COMMENT_EXT = {
    ".py", ".sh", ".yml", ".yaml", ".toml", ".spec", ".cfg", ".rb", ".cmake",
    ".properties", ".pro",
}
HASH_COMMENT_NAMES = {"PKGBUILD", "Dockerfile", "CMakeLists.txt", "Fastfile", "Appfile"}

PROTECT_RE = re.compile("|".join("(?:%s)" % p for p in PROTECT))
RENAME_CODE_RES = [(re.compile(p), r) for p, r in RENAME_CODE]
RENAME_ALL_RES = [(re.compile(p), r) for p, r in RENAME_ALL]
LINK_RES = [(re.compile(p), r) for p, r in LINKS]
ANY_RE = re.compile(r"rustdesk|com\.carriez\.flutter", re.I)


def comment_start(line, path):
    """Index where a trailing comment starts, or len(line)."""
    name = os.path.basename(path)
    ext = os.path.splitext(name)[1]
    stripped = line.lstrip()
    indent = len(line) - len(stripped)
    if ext in SLASH_COMMENT_EXT:
        if stripped.startswith(("//", "/*", "*")):
            return indent
        m = re.search(r"(?<![:\"'\w/])//(?!/?[\w.-]+\.\w)", line)
        return m.start() if m else len(line)
    if ext in HASH_COMMENT_EXT or name in HASH_COMMENT_NAMES:
        if stripped.startswith("#") and not stripped.startswith("#!"):
            return indent
        m = re.search(r"\s#\s", line)
        return m.start() if m else len(line)
    if ext == ".scpt" and stripped.startswith("--"):
        return indent
    return len(line)


def is_code(path):
    return any(path.startswith(d + "/") for d in CODE_DIRS)


def rebrand_text(text, path):
    for pattern, repl in LINK_RES:
        text = pattern.sub(repl, text)
    kept = []

    def mask(m):
        kept.append(m.group(0))
        return "\x00%d\x00" % (len(kept) - 1)

    text = PROTECT_RE.sub(mask, text)
    for pattern, repl in RENAME_CODE_RES if is_code(path) else RENAME_ALL_RES:
        text = pattern.sub(repl, text)
    return re.sub(r"\x00(\d+)\x00", lambda m: kept[int(m.group(1))], text)


def rebrand_line(line, path):
    """Rebrand a line while preserving upstream identifiers and comments.

    >>> rebrand_line("distro: ubuntu18.04-rustdesk,", ".github/workflows/flutter-build.yml")
    'distro: ubuntu18.04-rustdesk,'
    """
    if not ANY_RE.search(line):
        return line
    cut = comment_start(line, path)
    return rebrand_text(line[:cut], path) + line[cut:]


def tracked_files():
    out = subprocess.run(
        ["git", "ls-files", "-z"], check=True, capture_output=True
    ).stdout
    return [f for f in out.decode().split("\0") if f]


def skipped(path):
    if path in SKIP_FILES or path.startswith(SKIP_FILE_PREFIXES):
        return True
    return any(path == d or path.startswith(d + "/") for d in SKIP_DIRS)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--apply", action="store_true", help="rewrite the tree")
    parser.add_argument("--quiet", action="store_true", help="only print totals")
    parser.add_argument("paths", nargs="*", help="limit to these path prefixes")
    args = parser.parse_args()

    if not os.path.isdir(".git") and not os.path.isfile(".git"):
        sys.exit("run from the repository root")

    files = changed_files = changed_lines = 0
    for path in tracked_files():
        if skipped(path) or not os.path.isfile(path) or os.path.islink(path):
            continue
        if args.paths and not path.startswith(tuple(args.paths)):
            continue
        try:
            with open(path, encoding="utf-8", newline="") as f:
                old = f.read()
        except UnicodeDecodeError:
            continue
        files += 1
        if not ANY_RE.search(old):
            continue
        lines = old.split("\n")
        new_lines = [rebrand_line(line, path) for line in lines]
        if new_lines == lines:
            continue
        changed_files += 1
        for number, (a, b) in enumerate(zip(lines, new_lines), 1):
            if a != b:
                changed_lines += 1
                if not args.quiet:
                    print("%s:%d\n  - %s\n  + %s" % (path, number, a.strip(), b.strip()))
        if args.apply:
            with open(path, "w", encoding="utf-8", newline="") as f:
                f.write("\n".join(new_lines))

    renamed = 0
    for src, dst in RENAME_FILES:
        if os.path.exists(src) and not os.path.exists(dst):
            renamed += 1
            if not args.quiet:
                print("rename %s -> %s" % (src, dst))
            if args.apply:
                subprocess.run(["git", "mv", src, dst], check=True)

    print(
        "%s: %d lines in %d files (of %d scanned), %d files renamed"
        % ("applied" if args.apply else "preview", changed_lines, changed_files, files, renamed)
    )


if __name__ == "__main__":
    main()
