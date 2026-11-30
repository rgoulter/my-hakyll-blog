#!/usr/bin/env python3
"""Check a Hakyll destination against the public /blog layout.

The contract lives on `siteLayout` in site.hs and in the README
section "URL layout".
"""

from __future__ import annotations

import re
import sys
import tempfile
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlparse
from xml.etree import ElementTree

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
    """Return whether `url` has `//` outside a scheme separator.

    Nested schemes (web.archive.org URLs embedding `http://...`) are
    not double slashes.
    """
    squashed = re.sub(r"[A-Za-z][A-Za-z0-9+.-]*://", "", url)
    return "//" in squashed


def strip_url_tail(url: str) -> str:
    return url.rstrip(").,;]}")


def absolute_urls(text: str) -> list[str]:
    return [strip_url_tail(match) for match in ABS_URL_RE.findall(text)]


def site_url_problems(url: str, base: str = PUBLIC_BLOG_BASE, strict_base: bool = True) -> list[str]:
    """Problems for one absolute URL.

    Every URL is checked for `//` and `/blog/blog`. With `strict_base`,
    site-host URLs must also sit under `base`; that holds for generated
    feed URLs, while post bodies may legitimately link anywhere on the
    domain (smart-keymap docs, root images).
    """
    problems = []
    if "/blog/blog" in url:
        problems.append(f"{url} contains /blog/blog")
    if path_has_double_slash(url):
        problems.append(f"{url} contains // outside the scheme")
    host = urlparse(url).hostname
    if strict_base and host in SITE_HOSTS:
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
        # Pages hold author content, which may link anywhere on the
        # domain; the generated feed URLs are checked separately.
        for url in absolute_urls(text):
            for problem in site_url_problems(url, base, False):
                problems.append(f"{rel}: {problem}")
    return problems


ATOM_NS = "{http://www.w3.org/2005/Atom}"


def feed_url_problems(root: Path, base: str = PUBLIC_BLOG_BASE) -> list[str]:
    """Feed link/id elements must sit under `base`. Entry bodies are
    author content and are not checked here."""
    problems = []
    feed = root / "atom.xml"
    if not feed.is_file():
        return problems
    try:
        tree = ElementTree.parse(feed)
    except ElementTree.ParseError as exc:
        return [f"atom.xml does not parse: {exc}"]
    urls = []
    channel = tree.getroot()
    urls.extend(link.get("href", "") for link in channel.findall(f"{ATOM_NS}link"))
    for tag in ("id",):
        element = channel.find(f"{ATOM_NS}{tag}")
        if element is not None and element.text:
            urls.append(element.text.strip())
    for entry in channel.findall(f"{ATOM_NS}entry"):
        urls.extend(link.get("href", "") for link in entry.findall(f"{ATOM_NS}link"))
        element = entry.find(f"{ATOM_NS}id")
        if element is not None and element.text:
            urls.append(element.text.strip())
    for url in urls:
        for problem in site_url_problems(url, base, True):
            problems.append(f"atom.xml: {problem}")
    return problems


class _LinkCollector(HTMLParser):
    """Collect href/src attribute values from one HTML document."""

    def __init__(self) -> None:
        super().__init__()
        self.links: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        for key, value in attrs:
            if key in ("href", "src") and value:
                self.links.append(value)


def page_links(text: str) -> list[str]:
    collector = _LinkCollector()
    collector.feed(text)
    return collector.links


def link_target_problems(root: Path, page: Path, value: str) -> list[str]:
    """Problems for one href/src value. External links are skipped.

    Relative links resolve against the page, so a bare `atom.xml` on a
    nested page is broken even though it works on index.html.
    """
    problems = []
    rel = page.relative_to(root).as_posix()
    if value.startswith("#"):
        return problems
    parsed = urlparse(value)
    if parsed.scheme or value.startswith("//"):
        return problems
    target = unquote(parsed.path)
    if not target:
        return problems
    if value.startswith("/"):
        if target == "/blog" or target.startswith("/blog/"):
            problems.append(f"{rel}: {value} keeps the old /blog/ prefix")
        candidate = root / target.lstrip("/")
    else:
        candidate = page.parent / target
    if not candidate.exists():
        problems.append(f"{rel}: {value} has no target")
    return problems


def internal_link_problems(root: Path) -> list[str]:
    problems = []
    files = sorted(path for path in root.rglob("*") if path.suffix == ".html")
    for path in files:
        text = path.read_text(encoding="utf-8", errors="replace")
        for value in page_links(text):
            problems.extend(link_target_problems(root, path, value))
    return problems


def check_site(root: Path) -> list[str]:
    # Assemble:
    base = PUBLIC_BLOG_BASE
    # Act:
    problems = []
    problems.extend(layout_problems(root))
    problems.extend(required_output_problems(root))
    problems.extend(generated_url_problems(root, base))
    problems.extend(feed_url_problems(root, base))
    problems.extend(internal_link_problems(root))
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
    _self_test_internal_links()
    _self_test_feed_urls(base)


def _self_test_feed_urls(base: str) -> None:
    # Assemble: nested schemes are not double slashes; author content
    # may link anywhere on the domain; feed elements must not.
    archive = "http://web.archive.org/web/20090615091848/http://www.nabble.com/x.html"
    elsewhere = "https://rgoulter.com/smart-keymap/features.html"
    # Act:
    archive_problems = site_url_problems(archive, base)
    lax_problems = site_url_problems(elsewhere, base, False)
    strict_problems = site_url_problems(elsewhere, base, True)
    # Assert:
    if archive_problems != []:
        raise AssertionError(archive_problems)
    if lax_problems != []:
        raise AssertionError(lax_problems)
    if strict_problems == []:
        raise AssertionError(strict_problems)
    # Assemble: a feed whose entry body links off-base, but whose
    # link/id elements stay under the base.
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / "atom.xml").write_text(
            '<?xml version="1.0" encoding="utf-8"?>'
            '<feed xmlns="http://www.w3.org/2005/Atom">'
            f'<link href="{base}/atom.xml" rel="self" />'
            f"<id>{base}/atom.xml</id>"
            "<entry>"
            "<title>x</title>"
            f'<link href="{base}/posts/x.html" />'
            "<content>see https://rgoulter.com/smart-keymap/features.html</content>"
            "</entry>"
            "</feed>",
            encoding="utf-8",
        )
        # Act:
        feed_problems = feed_url_problems(root, base)
        # Assert:
        if feed_problems != []:
            raise AssertionError(feed_problems)


def _self_test_internal_links() -> None:
    # Assemble: a nested page with a bare feed link (works on index only),
    # a page keeping the old /blog/ prefix, and a page with good links.
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / "2").mkdir()
        (root / "atom.xml").write_text("<feed/>", encoding="utf-8")
        (root / "posts").mkdir()
        (root / "posts" / "example.html").write_text("<p>x</p>", encoding="utf-8")
        (root / "index.html").write_text(
            '<a href="atom.xml">feed</a><a href="posts/example.html">post</a>'
            '<a href="https://example.com/x">ext</a><a href="#top">frag</a>',
            encoding="utf-8",
        )
        (root / "2" / "index.html").write_text('<a href="atom.xml">feed</a>', encoding="utf-8")
        (root / "old.html").write_text('<a href="/blog/posts/example.html">old</a>', encoding="utf-8")
        # Act:
        problems = internal_link_problems(root)
        # Assert:
        joined = "\n".join(problems)
        if len(problems) != 3:
            raise AssertionError(problems)
        if "2/index.html: atom.xml has no target" not in joined:
            raise AssertionError(problems)
        if "/blog/posts/example.html keeps the old /blog/ prefix" not in joined:
            raise AssertionError(problems)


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
