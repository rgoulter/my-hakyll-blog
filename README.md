### My Hakyll Blog.

If you found this repo looking for cool things to "borrow", feel free;
I'd recommend looking at the commits which improved the site rather than
the `site.hs` as a whole.

I've added onto `site.hs` which the default does have include:

* Tags, Categories for posts.

* Pagination and Teaser text. This was done slightly differently from Hakyll's
  in-built pagination/teasers.

* Next/Previous Post links in the post.

## URL layout

The public site is <https://rgoulter.com/blog/>.
`siteLayout` in `site.hs` names the public URL and the Hakyll output prefix.
`publicBlogBase` is `https://rgoulter.com/blog`, with no trailing slash.
Hakyll joins that string to a root-absolute path such as `/atom.xml` or `/posts/example.html`.
A trailing slash on the base produces `//` in the Atom feed.

Hakyll writes an unprefixed `_site/`.
`outputRoutePrefix` is empty, so the build has `posts/`, `images/`, `css/`, and `atom.xml` at the top of `_site`.
The provider justfile's `sync` recipe rsyncs `./_site/` into the host tree's `blog/` directory.
The published paths are `/blog/posts`, `/blog/images`, `/blog/css`, and `/blog/atom.xml`.

Pages link to Hakyll-site-root paths: `/posts/...`, `/images/...`, and `/css/...`.
`relativizeUrls` rewrites those to relative URLs, which resolve under the `/blog/` mount.
A `/blog/posts` or `/blog/images` link is a site-root path with an extra `blog/` segment.
`relativizeUrls` keeps that segment,
 and the public `/blog/` mount adds another,
 so the browser requests `/blog/blog/...`.

## Runtime Configuration

The following environment variables can be set,
corresponding to the similarly named options in
Hakyll's [Configuration](https://hackage.haskell.org/package/hakyll-4.12.4.0/docs/Hakyll-Core-Configuration.html#t:Configuration):

- `HAKYLL_DESTINATION_DIRECTORY`
- `HAKYLL_STORE_DIRECTORY`
- `HAKYLL_TMP_DIRECTORY`
- `HAKYLL_PROVIDER_DIRECTORY`
- `HAKYLL_DEPLOY_COMMAND`
- `HAKYLL_IN_MEMORY_CACHE`
- `HAKYLL_PREVIEW_HOST`
- `HAKYLL_PREVIEW_PORT`

A default value will be used for the configuration
option if it is not set.

## Website Provider Source Files Layout

- Posts: the content of `posts/` is a tree of files named:

```
posts/<category>/YYYY-MM-DD-title.markdown
```

- Pages: the content of `pages/` is a list of files.

- Static Assets: under `js/`, `images/`, `css/` directory.

- Templates:
  - `templates/default.html` (which embeds a `$body$`, used by all the web pages).
  - `templates/page-body.html` (body for the `pages/`).
  - `templates/paginated_previews-body.html` (body for "paginated previews")
  - `templates/post-body.html` (body for a blog post)
  - `templates/post_list-body.html` (body for "post list", e.g. archives, posts with some tag)
  - `templates/teaser.html` (the template rendered for `paginated_previews-body`'s `$posts$` field).

- Webpages generated dynamically:
  - `atom.xml` :: RSS feed of posts with title.
  - `archive.html` :: List of posts with title.
  - `categories/<category>.html`, `tags/<tag>.html` :: Pages with lists of posts with that category/tag.
  - `index.html`, `<page>/index.html` :: Paginated previews of blogposts.

## How site.hs Works

`site.hs` is a [Hakyll](https://jaspervdj.be/hakyll/) program.
Hakyll is a Haskell library for static site generators.
The program reads files from the provider directory (the source files, see above)
and writes the generated site to the destination directory.
Which files are read, where each is written, and how each is transformed
is declared as a list of rules inside `main`.

A rule has up to three parts:

- `match` (or `create`) selects the source files by glob pattern
  (or names a file which has no source).
- `route` gives the output path.
- `compile` produces the content.
  The result of a compile step is an `Item`, which is a body paired with an `Identifier`
  (for source files, the path relative to the provider directory).

Routes go through `prefixOutputRoute`, which applies `outputRoutePrefix` from `siteLayout`.
That prefix is empty, so the paths in the table below are the paths under `_site/`.
The public `/blog/` mount and the feed root are described in [URL layout](#url-layout).

### Rules and Routes

| Content            | Rule                                                      | Output route                                  | Compiled with                                                                  |
|--------------------|-----------------------------------------------------------|-----------------------------------------------|--------------------------------------------------------------------------------|
| Images             | `match "images/**"`                                       | `images/...` (same relative path)                         | `copyFileCompiler` (copied unchanged)                                          |
| JavaScript         | `match "js/**"`                                           | `js/...`                                                  | `copyFileCompiler`                                                             |
| CSS                | `match "css/**"`                                          | `css/...`                                                 | `compressCssCompiler` (minified)                                               |
| Syntax highlight   | `create ["css/syntax-light.css"]`, `create ["css/syntax-dark.css"]` | `css/syntax-light.css`, `css/syntax-dark.css`   | `styleToCss` of the Pandoc `pygments` and `breezeDark` styles                  |
| Pages              | `match "pages/*"`                                         | `pages/foo.markdown` becomes `foo.html`                   | Pandoc, then `page-body.html`, then `default.html`                             |
| Posts              | `match "posts/**.markdown"`                               | `posts/<category>/<name>.html`                            | Pandoc, then `post-body.html`, then `default.html`                             |
| Index pagination   | `paginateRules` over the posts                            | `index.html`, `2/index.html`, ...                         | `paginated_previews-body.html`, then `default.html`                            |
| Tags               | `tagsRules` over `buildTags`                              | `tags/<tag>.html`                                         | `post_list-body.html`, then `default.html`                                     |
| Categories         | `tagsRules` over `buildCategories`                        | `categories/<category>.html`                              | `post_list-body.html`, then `default.html`                                     |
| Archive            | `create ["archive.html"]`                                 | `archive.html`                                            | `post_list-body.html`, then `default.html`                                     |
| Atom feed          | `create ["atom.xml"]`                                     | `atom.xml`                                                | `renderAtom` of the ten most recent posts                                      |
| Templates          | `match "templates/*"`                                     | none (not written to the output)              | `templateCompiler`                                                             |

Details which the table does not cover:

- The pages and posts are compiled with `pandocCompiler'`,
  which is Hakyll's Pandoc compiler with the `pygments` highlighting style
  (the class names on code spans).
  The example template loads `css/syntax-light.css` (`pygments`)
  and `css/syntax-dark.css` (`breezeDark`, for `prefers-color-scheme: dark`).
  Pages and posts, and the other HTML pages, then have their links made relative
  to the page with `relativizeUrls`.
- The posts glob is `posts/**.markdown`.
  The category of a post is the name of its directory under `posts/`,
  as given by `buildCategories`.
  The tags of a post are those in its `tags` metadata field, as given by `buildTags`.
- The pagination page for page 1 is `index.html`;
  page _n_ is `<n>/index.html`.
  Posts are sorted most recent first, and there are ten per page.
- The tag and category pages share one rule, `postListRules`,
  which differs only in the title (`Posts tagged "<tag>"`, `Posts in category "<category>"`).
  The archive also uses `postListRules`, with the title `Archives` and all posts.
  These lists load the posts with `loadAll`, so they hold the posts' compiled items rather than a snapshot.
- The atom feed's own metadata (title, author, root URL) is in `feedConfiguration` in `site.hs`.
  The root URL is `publicBlogBase` from `siteLayout` (see [URL layout](#url-layout)).

### Contexts

A context is the set of fields which a template can read as `$field$`.
Each `loadAndApplyTemplate` call is given a context.
All of the contexts below end up falling back to Hakyll's `defaultContext`,
which provides `$body$`, `$url$`, `$path$`, `$title$`
and any metadata from the source file's header.

| Context                                 | Used for                                         | Fields added to `defaultContext`                                                                                           |
|-----------------------------------------|--------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------|
| `defaultContext`                        | pages                                            | (none)                                                                                                                     |
| `postContext` (in the posts rule)       | `post-body.html`, `default.html` for a post      | `nextPost`, `prevPost`, then those of `postContextWithTags`                                                                |
| `postContextWithTags`                   | posts                                            | `tags` (links to the tag pages), `date` (formatted like `November 29, 2026`)                                               |
| `teaserContext`                         | `teaser.html`, one per post on a pagination page | `teaser`, then those of `postContextWithTags`                                                                              |
| `paginatedPreviewsContext`              | `paginated_previews-body.html`                   | `posts`, `taglist`, `categorylist`, then the fields of Hakyll's `paginateContext`                                          |
| `postListContext`                       | `post_list-body.html`                            | `title`, `posts` (a list, where each item has `date` and the `defaultContext` fields)                                      |
| `allContext` (in the pagination rule)   | `default.html` for a pagination page             | `title`, set to `Blog`                                                                                                     |

The fields which are specific to this site:

- `nextPost`, `prevPost`: the URL of an adjacent post, or empty if there is none.
  The posts are ordered by the date in their file name (`YYYY-MM-DD-title`),
  most recent first.
  `nextPost` is the URL of the post which follows in that order, i.e. the next older post,
  and `prevPost` is the URL of the one before it, i.e. the next newer post.
  `buildAdjacentPostsHashMap` builds the two lookup tables once, before the posts are compiled.
- `taglist`: HTML for a tag cloud (`tagCloudField`, with font sizes between 80% and 200%).
- `categorylist`: HTML for a list of links to the category pages,
  each with the number of posts, separated by `,<br>`.
- `teaser`: the HTML of a post's body cut down to a preview (see below).
- `posts`: on a pagination page, the concatenation of the `teaser.html` rendering of each of that page's posts;
  on the tag, category and archive pages, a list for `$for(posts)$`.

The pagination links come from Hakyll's `paginateContext`:
`previousPageUrl` (the newer page) and `nextPageUrl` (the older page),
which are only present when there is such a page.
`paginated_previews-body.html` uses them inside `$if(...)$`.

#### Teasers

The `teaser` field is made by `teaserBody`, from the post's snapshot (see below), as follows.

1. `compactTeaser` removes a list of HTML tags
   (`img`, `iframe`, `p`, `blockquote`, `strong`, lists, headings, links and others;
   the tags are removed, but their contents remain).
   For `<pre`, the rest of the text from that point is removed.
2. If the text has no `<!-- more -->` marker, `maxLengthTeaser` truncates it to the first 60 words.
3. `extractTeaser` cuts the text at the first `<!-- more -->` marker, if there is one.

So an author can control the teaser by writing `<!-- more -->` in the post.
Otherwise the teaser is the first 60 words.

### Snapshots

A snapshot is a copy of an item which `saveSnapshot` stores under a name,
at that point in a compile pipeline.
It is read back with `loadAllSnapshots` (or `loadSnapshot`),
possibly from the compile step of another rule.

`site.hs` saves one snapshot, named `postContent`.
It is saved in the posts rule, directly after Pandoc has converted the Markdown to HTML,
so that it holds the post body without any template applied.
It is loaded in two places:

- `paginatedPreviewsContext` loads the `postContent` snapshots of the posts on that page,
  applies `teaser.html` to each, and joins them as the `posts` field.
  The teaser is taken from the snapshot so that it comes from the body alone,
  not from the body inside the post page's template.
- The `atom.xml` rule loads all of the `postContent` snapshots,
  takes the ten most recent,
  and exposes each body as `$description$` for `renderAtom`.

## Running from a Nix Shell


With [nix](https://nixos.org/) installed, this hakyll static site generator
can be run in a nix-shell. e.g. if `shell.nix` has contents:

```
{ pkgs ? import <nixpkgs> {} }:
with pkgs;
let
  my-hakyll-blog = callPackage (fetchFromGitHub {
      owner = "rgoulter";
      repo = "my-hakyll-blog";
      rev = "a3962299f14944a0e9ccf8fd84bd7be524b74cd6";
      sha256 = "06p69fwk6v8hgwhr37rl3qlbpdx8mv66dngpljzichh2ak35x9nm";
    }) {};
in
mkShell {
  buildInputs = [
    my-hakyll-blog
  ];
}
```

Then, the `my-hakyll-blog` program will be available from `nix-shell`.

The benefit of this approach is it avoids requiring manually cloning and building
the static site generator.

## Instructions to Build

### Using the Nix Flake

With [nix](https://nixos.org/) installed and flakes enabled,
the static site generator can be built by running:

```
nix build
```

The resulting program is run from `result/bin`, e.g.:

```
./result/bin/my-hakyll-blog build
```

To build the site with the `provider-example.com` sample content:

```
env \
  HAKYLL_PROVIDER_DIRECTORY="provider-example.com" \
  ./result/bin/my-hakyll-blog build
```

#### Development Shell

`nix develop` starts a development shell,
defined with [devenv](https://devenv.sh/) (`devenv.nix`).
It provides GHC (and so `cabal` and `stack` can be used within it),
`treefmt`, `just`, `actionlint` and `shellcheck`.

The shell can also be loaded automatically with [direnv](https://direnv.net/),
since `.envrc` contains a `use flake` line.
It sets the `devenv-root` input to the current directory,
which devenv needs to locate the project.
When running `nix develop` by hand, the same override can be passed:

```
nix develop --override-input devenv-root "file+file://"<(printf %s "$PWD")
```

#### Running Tasks with just

[just](https://just.systems/) is a command runner.
Within the development shell, `just` lists the recipes in the `justfile`,
e.g. `just lint-workflows` lints the GitHub Actions workflows with `actionlint`.

#### Checking the Flake

`nix flake check` is what the CI workflow runs
(with the same `devenv-root` override as above).

### Using Nixpkgs

Without flakes, the generator can be built with the same `default.nix`:

```
nix-build
```

and the resulting program is run from `result/bin`, as above.

##### Installing to Nix User Environment

If you want the program installed to your Nix user environment,
run:

```
nix-env --install --file default.nix
```

And this can be uninstalled with:

```
nix-env --uninstall my-hakyll-blog
```

### Using Stack

Using stack, the program can be run with e.g.:

```
stack run -- build
```

Alternatively, the program can be built with:

```
stack build
```

Then the `hakyll` site executable can be `exec`'d using `stack`, e.g.:

```
stack exec my-hakyll-blog -- build
```

### Using Stack, Using Nix

Using [nix](https://nixos.org/) to retrieve the GHC version:

e.g. to run the `build` Hakyll command:

```
stack --nix --nix-shell-file=stack-shell.nix run -- build
```

To build the site with the `provider-example.com` sample content:

```
stack --nix --nix-shell-file=example.com-shell.nix run -- build
```

#### Running on Windows

cf. https://stackoverflow.com/questions/27616611/run-time-exception-when-attempting-to-print-a-unicode-character

It's best to run:

```
chcp.com 65001
```
