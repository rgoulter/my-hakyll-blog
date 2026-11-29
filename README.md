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

## Layout

The Hakyll rules are in `site.hs`.
Pure helpers (adjacent-post map, date sorting, teasers, configuration parsing)
are in the `Blog.Helpers` library under `src/`,
with tests in `test/`
(`cabal test`, or the check phase of the nix build).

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
