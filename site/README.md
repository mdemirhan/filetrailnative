# The help site

File Trail's guide on the web, published with GitHub Pages at <https://mdemirhan.github.io/filetrailnative/>.
The app's Help ▸ File Trail Help opens it, and the window shown at the first launch points to it.
It is kept out of the app so the download stays small; the app keeps its own Help window for the keys and commands, which knows the keys each person has given them.

- `pages/*.html`: one file a page, HTML with a header comment (`title`, `description`, `nav` for its place in the bar, `navTitle`, `layout: home` for the home page).
- `template.html`, `assets/style.css`, `assets/site.js`: the frame around every page, its look (light and dark) and what moves.
- `build.ts`: puts it together into `build/site`.

## Building and looking

```bash
scripts/help-site.sh preview
```

It builds and serves the site at <http://localhost:8765>; `scripts/help-site.sh build` only builds.
It needs [Bun](https://bun.sh) and `cwebp` (`brew install webp`).
A page that shows a screenshot no scene makes, links to a page that isn't there, or to an anchor no page has, fails the build by name.

## Screenshots

The pictures are the README's, in `docs/screenshots`, taken from the real app by `scripts/readme-screenshots.sh`; the build makes a WebP of each one a page shows, at most 2000 pixels wide.
So they are taken again with the README's, and never by hand.
A picture for the site alone is a new scene in `tools/capture/readme/`, as that script says.

Three elements of the site's own keep pages short (`build.ts` says how each is written):

- `<shot>`: a screenshot that opens larger when clicked.
- `<switcher>`: screenshots behind tabs, to compare one way of doing something with another.
- `<tour>`: numbered places on a screenshot, each explained beside it.

## Publishing

```bash
scripts/help-site.sh publish
```

It builds the site from what is committed and pushes it to the `gh-pages` branch, which holds only the built site, so the WebP copies never enter `main`'s history.
It pushes to GitHub, so it is run by the owner or with the owner's yes, as a release is.
The first time, GitHub Pages is turned on for the repository: Settings → Pages → Deploy from a branch → `gh-pages`, `/ (root)`.

## Writing

The pages are for the people who use the app, as the release notes are: what they can do and how, in plain words, with the keys.
Each fact is checked against the app or `docs/features.md`; where a page and the app differ, the app is right and the page is changed.
