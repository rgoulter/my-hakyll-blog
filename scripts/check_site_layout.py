#!/usr/bin/env python3
"""Check a Hakyll destination against the public /blog layout.

The contract lives on `siteLayout` in site.hs and in the README
section "URL layout".
"""

from __future__ import annotations

import re
import sys
from pathlib import Path
from urllib.parse import urlparse

# https://rgoulter.com/blog with no trailing slash. Hakyll joins this to
# a root-absolute path, so a trailing slash would produce //.
PUBLIC_BLOG_BASE = "https://rgoulter.com/blog"
SITE_HOSTS = frozenset({"rgoulter.com", "www.rgoulter.com"})
REQUIRED_PATHS = (
    "css/syntax-light.css",
    "css/syntax-dark.css",
    "atom.xml",
)
# breezeDark's background, from Pandoc's styleToCss.
DARK_BACKGROUND = "#232629"
ABS_URL_RE = re.compile(r"https?://[^\s\"'<>]+")


def path_has_double_slash(url: str) -> bool:
    """Return whether `url` has `//` after the scheme separator."""
    _scheme, separator, rest = url.partition("://")
    if separator != "://":
        return "//" in url
    return "//" in rest


def strip_url_tail(url: str) -> str:
    return url.rstrip(").,;]}")


def absolute_urls(text: str) -> list[str]:
    return [strip_url_tail(match) for match in ABS_URL_RE.findall(text)]


def site_url_problems(url: str, base: str = PUBLIC_BLOG_BASE) -> list[str]:
    """Problems for one absolute URL. External hosts are only checked for `//` and `/blog/blog`."""
    problems = []
    if "/blog/blog" in url:
        problems.append(f"{url} contains /blog/blog")
    if path_has_double_slash(url):
        problems.append(f"{url} contains // outside the scheme")
    host = urlparse(url).hostname
    if host in SITE_HOSTS:
        if url.startswith(base):
            remainder = url[len(base) :]
            if remainder != "" and not remainder.startswith("/"):
                problems.append(f"{url} does not start with {base}")
        else:
            problems.append(f"{url} does not start with {base}")
    return problems


def layout_problems(root: Path) -> list[str]:
    """Reject a blog/ prefix directory and any blog/blog nesting."""
    problems = []
    blog_dir = root / "blog"
    if blog_dir.exists():
        problems.append(f"{blog_dir} exists; _site must not contain a blog/ prefix")
    for path in root.rglob("*"):
        posix = path.relative_to(root).as_posix()
        if posix == "blog" or posix.startswith("blog/") or "/blog/blog" in f"/{posix}":
            problems.append(f"{posix} is under a blog/ prefix")
    return problems


def required_output_problems(root: Path) -> list[str]:
    problems = []
    for rel in REQUIRED_PATHS:
        path = root / rel
        if not path.is_file():
            problems.append(f"missing {rel}")
        elif path.stat().st_size == 0:
            problems.append(f"{rel} is empty")
    light = root / "css/syntax-light.css"
    dark = root / "css/syntax-dark.css"
    if light.is_file() and dark.is_file():
        light_text = light.read_text(encoding="utf-8", errors="replace")
        dark_text = dark.read_text(encoding="utf-8", errors="replace")
        if DARK_BACKGROUND not in dark_text:
            problems.append(f"css/syntax-dark.css does not contain {DARK_BACKGROUND}")
        if DARK_BACKGROUND in light_text:
            problems.append("css/syntax-light.css uses the dark background")
    return problems


def generated_url_problems(root: Path, base: str = PUBLIC_BLOG_BASE) -> list[str]:
    problems = []
    files = [path for path in root.rglob("*") if path.suffix in {".html", ".xml"}]
    for path in files:
        text = path.read_text(encoding="utf-8", errors="replace")
        rel = path.relative_to(root).as_posix()
        if "/blog/blog" in text or "blog/blog" in text:
            problems.append(f"{rel} contains blog/blog")
        for url in absolute_urls(text):
            for problem in site_url_problems(url, base):
                problems.append(f"{rel}: {problem}")
    return problems


def check_site(root: Path) -> list[str]:
    # Assemble:
    base = PUBLIC_BLOG_BASE
    # Act:
    problems = []
    problems.extend(layout_problems(root))
    problems.extend(required_output_problems(root))
    problems.extend(generated_url_problems(root, base))
    # Assert:
    return problems


def self_test() -> None:
    # Assemble:
    base = PUBLIC_BLOG_BASE
    good = [
        "https://rgoulter.com/blog",
        "https://rgoulter.com/blog/atom.xml",
        "https://rgoulter.com/blog/posts/example.html",
        "https://github.com/rgoulter/my-hakyll-blog",
    ]
    bad = [
        "http://www.rgoulter.com/blog/atom.xml",
        "https://rgoulter.com/blog//atom.xml",
        "https://rgoulter.com/blog/blog/posts/example.html",
        "http://rgoulter.com/blog/posts/example.html",
    ]
    # Act:
    good_problems = [site_url_problems(url, base) for url in good]
    bad_problems = [site_url_problems(url, base) for url in bad]
    # Assert:
    if good_problems != [[], [], [], []]:
        raise AssertionError(good_problems)
    if not all(bad_problems):
        raise AssertionError(bad_problems)


def main(argv: list[str]) -> int:
    self_test()
    if len(argv) != 2:
        print("usage: check_site_layout.py DEST_DIR", file=sys.stderr)
        return 2
    root = Path(argv[1])
    # Assemble:
    if not root.is_dir():
        print(f"not a directory: {root}", file=sys.stderr)
        return 2
    # Act:
    problems = check_site(root)
    # Assert:
    if problems:
        for problem in problems:
            print(problem, file=sys.stderr)
        return 1
    print(f"site layout ok: {root}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
