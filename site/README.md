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

Every picture is taken from the real app by `scripts/readme-screenshots.sh`, never by hand; the build makes a WebP of each one a page shows, at most 2000 pixels wide.

- **The README's**, in `docs/screenshots`, committed, from the scenes in `tools/capture/readme/`.
- **The guide's own**, in `build/help-shots`, from the scenes in `tools/capture/help/`, taken by `scripts/readme-screenshots.sh --guide`.
  They are not committed: there are dozens, compared option by option and played as clips, and only the published site on `gh-pages` keeps them, so `main`'s history stays small.
  A scene here may take several pictures, each `windowShot` by its own name, so pictures to compare are of one window with one thing changed.

Taking them runs the real app in front for a few minutes and needs Screen Recording: the Mac can't be used meanwhile, so it is run by the owner, or with the owner's yes.
`scripts/help-site.sh preview` shows a picture not taken yet as a box naming it; `build` and `publish` refuse until it is taken.

The elements of the site's own keep pages short (`build.ts` says how each is written):

- `<shot>`: a screenshot that opens larger when clicked.
- `<switcher>`: screenshots behind tabs, to compare one way of doing something with another.
- `<tour>`: numbered places on a screenshot, each explained beside it.
- `<beforeafter>`: two screenshots, one over the other, and a divider dragged across them: an option off and on.
- `<clip>`: screenshots played in turn with a caption each, like a short movie, paused by a button or a step chosen; still where the reader asked for less motion.

## The README

`README.md` shares three sections with the home page (`pages/index.html`): "Start here", "What File Trail can do" and "Coming from Finder?", its links going to the guide on the web; a change to them in one is made to the other in the same commit (`CLAUDE.md`).
Its introduction, "Why switch to File Trail", FAQ and footer are its own, as the home page's hero is the guide's.
GitHub shows it without styles or scripts, so its cards and tiles are tables, and its pictures are the README's own from `docs/screenshots`.
The build fails when a guide, capability or heading of the shared sections is missing from the README, or when a link of the README goes to a page or section the site doesn't have.

## The rest of the site

- **All Features** (`features.html`) is `docs/features.md`, made into a page by the build: one text, edited in `docs/`, read on GitHub and on the site.
- **What's New** (`whats-new.html`) is `docs/releases`, one file a release, newest first: the same text as each GitHub release (`docs/process/releases.md`). Only releases with a tag are on it, grouped by their first number under an overview of each (`docs/releases/series/N.md`, only on this page), the two latest whole and the rest folded; `--allow-missing` (the preview) shows notes not released yet, to read them over. A link to the guide in the notes is written in full, so it works on GitHub too, and is checked here.
- **The guide's own pictures** are in `build/help-shots` of the checkout that took them. A checkout without them (a release's, the main one) builds with the pictures as last published, read from the `gh-pages` branch, so publishing from anywhere keeps them.
- **Search** in the header looks through every page's sections, from `search.json`, which the build writes; nothing typed leaves the page.
- **`app-links.json`** lists the pages the app's Help topics open (`HelpSite.topicPages`): the build fails if one is gone, and `HelpSiteTests` fails if the app links to another.
- Each guide page has the list of guides beside it, with its own sections under its name.

## Publishing

```bash
scripts/help-site.sh publish
```

It builds the site from what is committed, with the guide's pictures from `build/help-shots`, and pushes it to the `gh-pages` branch, which holds only the built site, so the pictures never enter `main`'s history.
It pushes to GitHub, so it is run by the owner or with the owner's yes, as a release is.
The first time, GitHub Pages is turned on for the repository: Settings → Pages → Deploy from a branch → `gh-pages`, `/ (root)`.

## Writing

The pages are for the people who use the app, as the release notes are: what they can do and how, in plain words, with the keys.
Each fact is checked against the app or `docs/features.md`; where a page and the app differ, the app is right and the page is changed.
