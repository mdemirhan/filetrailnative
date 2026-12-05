// Builds File Trail's help site from site/pages, docs/features.md (All Features) and docs/releases (What's New) into
// build/site (or the folder given): each page wrapped in site/template.html, its screenshots taken from docs/screenshots
// (the README's, committed) or build/help-shots (the guide's own, which only the published site keeps) and made into
// WebP for the web, its links checked.
// Usage: bun site/build.ts [--allow-missing] [out-folder]
// --allow-missing, for looking at it locally only: a picture not taken yet shows as a box naming it instead of failing.
// A page is HTML with a header comment of `key: value` lines (title, description, nav, navTitle, layout). These
// elements of the site's own are expanded here, so pages stay short and every picture is checked:
//   <shot name="filter" alt="…" caption="…"></shot>            a screenshot, opened larger on a click
//   <switcher label="…"><shot … tab="Go To"></shot>…</switcher>  screenshots behind tabs, one shown at a time
//   <tour name="two-panes" alt="…"><spot x="12" y="46" title="…">…</spot>…</tour>  numbered places on a screenshot
//   <beforeafter label="…"><shot … tab="Off"></shot><shot … tab="On"></shot></beforeafter>  two pictures, a divider
//                                                                       dragged across shows one over the other
//   <clip label="…"><shot … caption="…"></shot>…</clip>               pictures played in turn, like a short movie
// It fails, naming each, on a screenshot no scene makes, a link to a page that isn't there, or an anchor no page has.
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";

const root = resolve(import.meta.dir, "..");
const siteDir = join(root, "site");
const args = process.argv.slice(2);
const allowMissing = args.includes("--allow-missing");
const out = resolve(args.find((arg) => !arg.startsWith("--")) ?? join(root, "build/site"));
/// Where a screenshot is looked for: the README's first, then the guide's own.
const shotsDirs = [join(root, "docs/screenshots"), join(root, "build/help-shots")];
const cacheDir = join(root, "build/site-cache");
/// Where the site is published; the pages' share previews name it in full.
const siteURL = "https://mdemirhan.github.io/filetrailnative/";
const repoURL = "https://github.com/mdemirhan/filetrailnative";
/// The widest a screenshot is served: twice the 1000 points the widest figure is shown at.
const maxShotWidth = 2000;

type Page = {
  file: string;
  out: string;
  title: string;
  description: string;
  navTitle?: string;
  nav?: number;
  layout: string;
  body: string;
};

const problems: string[] = [];
/// Each screenshot a page shows, by name, and the PNG it is made from (or the WebP published before, see shotImage).
const usedShots = new Map<string, string>();
const missingShots = new Set<string>();

function escapeHTML(text: string): string {
  return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

function attributes(text: string): Record<string, string> {
  const result: Record<string, string> = {};
  for (const match of text.matchAll(/([\w-]+)="([^"]*)"/g)) result[match[1]] = match[2];
  return result;
}

function slug(text: string): string {
  return text
    .replace(/<[^>]+>/g, "")
    .toLowerCase()
    .replace(/&[a-z]+;/g, "")
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-|-$/g, "");
}

/// A PNG's size in pixels, from its header.
function pngSize(path: string): { width: number; height: number } {
  const header = readFileSync(path).subarray(16, 24);
  return { width: header.readUInt32BE(0), height: header.readUInt32BE(4) };
}

/// A WebP's size in pixels, from its header: a lossy, lossless or extended one.
function webpSize(data: Buffer): { width: number; height: number } {
  const kind = data.toString("ascii", 12, 16);
  if (kind === "VP8X") return { width: data.readUIntLE(24, 3) + 1, height: data.readUIntLE(27, 3) + 1 };
  if (kind === "VP8L") {
    const bits = data.readUInt32LE(21);
    return { width: (bits & 0x3fff) + 1, height: ((bits >> 14) & 0x3fff) + 1 };
  }
  return { width: data.readUInt16LE(26) & 0x3fff, height: data.readUInt16LE(28) & 0x3fff };
}

/// The guide's own pictures as last published, for a checkout that didn't take them (build/help-shots is in the
/// checkout where scripts/readme-screenshots.sh --guide ran): gh-pages, or GitHub's copy of it, has each as the WebP
/// the site shows. One taken here since is used instead.
const publishedRef = ["gh-pages", "origin/gh-pages"].find(
  (ref) => spawnSync("git", ["rev-parse", "--verify", "--quiet", ref], { cwd: root }).status === 0,
);
const publishedShots = new Set(
  publishedRef
    ? spawnSync("git", ["ls-tree", "--name-only", `${publishedRef}:img`], { cwd: root, encoding: "utf8" })
        .stdout.split("\n")
        .filter((name) => name.endsWith(".webp"))
        .map((name) => name.slice(0, -".webp".length))
    : [],
);
const fromPublished = new Set<string>();

/// The screenshot as the page shows it: its WebP's path and its size in points (the PNGs are taken at 2x).
function shotImage(name: string, page: string): { src: string; width: number; height: number } | undefined {
  const png = shotsDirs.map((dir) => join(dir, `${name}.png`)).find(existsSync);
  if (!png && publishedShots.has(name)) {
    const webp = join(cacheDir, "published", `${name}.webp`);
    if (!existsSync(webp)) {
      const run = spawnSync("git", ["show", `${publishedRef}:img/${name}.webp`], { cwd: root, maxBuffer: 1 << 28 });
      if (run.status !== 0) throw new Error(`git couldn't read ${name}.webp from ${publishedRef}`);
      mkdirSync(join(cacheDir, "published"), { recursive: true });
      writeFileSync(webp, run.stdout);
    }
    usedShots.set(name, webp);
    fromPublished.add(name);
    const size = webpSize(readFileSync(webp));
    return { src: `img/${name}.webp`, width: Math.round(size.width / 2), height: Math.round(size.height / 2) };
  }
  if (!png) {
    if (allowMissing) missingShots.add(name);
    else
      problems.push(
        `${page}: no screenshot ${name}.png in docs/screenshots or build/help-shots (scripts/readme-screenshots.sh --guide takes the guide's)`,
      );
    return undefined;
  }
  usedShots.set(name, png);
  const size = pngSize(png);
  const scale = Math.min(1, maxShotWidth / size.width);
  return {
    src: `img/${name}.webp`,
    width: Math.round((size.width * scale) / 2),
    height: Math.round((size.height * scale) / 2),
  };
}

function imageTag(name: string | undefined, alt: string, page: string, extra = ""): string {
  if (!name) {
    problems.push(`${page}: a <shot> or <tour> with no name="…" (attributes go in double quotes)`);
    return "";
  }
  const image = shotImage(name, page);
  if (!image)
    return missingShots.has(name)
      ? `<span class="missing-shot" role="img" aria-label="${escapeHTML(alt)}">${name}.png isn't taken yet</span>`
      : "";
  return `<img src="${image.src}" alt="${escapeHTML(alt)}" width="${image.width}" height="${image.height}" loading="lazy" decoding="async"${extra}>`;
}

function expandShot(attrs: Record<string, string>, page: string): string {
  const caption = attrs.caption ? `<figcaption>${attrs.caption}</figcaption>` : "";
  const wide = attrs.size === "narrow" ? " shot-narrow" : "";
  return `<figure class="shot${wide}"><button class="zoom" type="button" aria-label="Show larger">${imageTag(attrs.name, attrs.alt ?? "", page)}</button>${caption}</figure>`;
}

let switcherCount = 0;
function expandSwitcher(attrs: Record<string, string>, inner: string, page: string): string {
  const id = `switcher-${++switcherCount}`;
  const shots = [...inner.matchAll(/<shot\b((?:[^>"]|"[^"]*")*)><\/shot>/g)].map((match) => attributes(match[1]));
  if (shots.length < 2) problems.push(`${page}: a switcher needs two shots or more`);
  const tabs = shots
    .map(
      (shot, index) =>
        `<button role="tab" type="button" id="${id}-tab-${index}" aria-controls="${id}-panel-${index}" aria-selected="${index === 0}" tabindex="${index === 0 ? 0 : -1}">${shot.tab ?? shot.name}</button>`,
    )
    .join("");
  const panels = shots
    .map((shot, index) => {
      const caption = shot.caption ? `<p class="switcher-caption">${shot.caption}</p>` : "";
      return `<div role="tabpanel" id="${id}-panel-${index}" aria-labelledby="${id}-tab-${index}"${index === 0 ? "" : " hidden"}><button class="zoom" type="button" aria-label="Show larger">${imageTag(shot.name, shot.alt ?? "", page)}</button>${caption}</div>`;
    })
    .join("");
  return `<figure class="switcher"><div class="switcher-tabs" role="tablist" aria-label="${escapeHTML(attrs.label ?? "Show")}">${tabs}</div><div class="switcher-panels">${panels}</div></figure>`;
}

function expandTour(attrs: Record<string, string>, inner: string, page: string): string {
  const spots = [...inner.matchAll(/<spot\b((?:[^>"]|"[^"]*")*)>([\s\S]*?)<\/spot>/g)].map((match) => ({
    ...attributes(match[1]),
    text: match[2].trim(),
  }));
  const pins = spots
    .map(
      (spot, index) =>
        `<button class="pin" type="button" style="left:${spot.x}%;top:${spot.y}%" data-spot="${index}" aria-label="${index + 1}: ${escapeHTML(spot.title ?? "")}">${index + 1}</button>`,
    )
    .join("");
  const legend = spots
    .map(
      (spot, index) =>
        `<li data-spot="${index}"><span class="pin-number">${index + 1}</span><div><strong>${spot.title}</strong> ${spot.text}</div></li>`,
    )
    .join("");
  return `<figure class="tour"><div class="tour-picture">${imageTag(attrs.name, attrs.alt ?? "", page)}${pins}</div><ol class="tour-legend">${legend}</ol></figure>`;
}

function shotsIn(inner: string): Record<string, string>[] {
  return [...inner.matchAll(/<shot\b((?:[^>"]|"[^"]*")*)><\/shot>/g)].map((match) => attributes(match[1]));
}

function expandBeforeAfter(attrs: Record<string, string>, inner: string, page: string): string {
  const shots = shotsIn(inner);
  if (shots.length !== 2) problems.push(`${page}: a beforeafter needs two shots`);
  const [before, after] = shots;
  const label = escapeHTML(attrs.label ?? "Compare");
  const caption = attrs.caption ? `<figcaption>${attrs.caption}</figcaption>` : "";
  return `<figure class="beforeafter" style="--position: 50%"><div class="beforeafter-frame"><div class="beforeafter-before">${imageTag(before?.name, before?.alt ?? "", page)}</div><div class="beforeafter-after">${imageTag(after?.name, after?.alt ?? "", page)}</div><span class="beforeafter-label left">${before?.tab ?? "Before"}</span><span class="beforeafter-label right">${after?.tab ?? "After"}</span><div class="beforeafter-divider" aria-hidden="true"><span></span></div><input type="range" min="0" max="100" value="50" aria-label="${label}: drag to compare ${escapeHTML(before?.tab ?? "before")} and ${escapeHTML(after?.tab ?? "after")}"></div>${caption}</figure>`;
}

let clipCount = 0;
function expandClip(attrs: Record<string, string>, inner: string, page: string): string {
  const id = `clip-${++clipCount}`;
  const shots = shotsIn(inner);
  if (shots.length < 2) problems.push(`${page}: a clip needs two shots or more`);
  const frames = shots
    .map(
      (shot, index) =>
        `<div class="clip-frame${index === 0 ? " current" : ""}" data-caption="${escapeHTML(shot.caption ?? "")}">${imageTag(shot.name, shot.alt ?? "", page)}</div>`,
    )
    .join("");
  const dots = shots
    .map(
      (_shot, index) =>
        `<button type="button" class="clip-dot" aria-label="Step ${index + 1} of ${shots.length}"${index === 0 ? ' aria-current="step"' : ""}></button>`,
    )
    .join("");
  return `<figure class="clip" id="${id}" aria-label="${escapeHTML(attrs.label ?? "Steps")}"><div class="clip-frames">${frames}</div><div class="clip-controls"><button type="button" class="clip-play" aria-label="Play">▶</button><div class="clip-dots">${dots}</div></div><figcaption class="clip-caption" aria-live="polite">${shots[0]?.caption ?? ""}</figcaption></figure>`;
}

function readPage(file: string): Page {
  const text = readFileSync(join(siteDir, "pages", file), "utf8");
  const header = text.match(/^<!--([\s\S]*?)-->\s*/);
  if (!header) throw new Error(`${file}: no header comment`);
  const fields: Record<string, string> = {};
  for (const line of header[1].split("\n")) {
    const match = line.match(/^\s*(\w+):\s*(.*?)\s*$/);
    if (match) fields[match[1]] = match[2];
  }
  if (!fields.title || !fields.description) problems.push(`${file}: the header needs a title and a description`);
  return {
    file,
    out: file,
    title: fields.title ?? file,
    description: fields.description ?? "",
    navTitle: fields.navTitle,
    nav: fields.nav ? Number(fields.nav) : undefined,
    layout: fields.layout ?? "guide",
    body: text.slice(header[0].length),
  };
}

/// Gives each h2 and h3 an id from its text where it has none, and lists the h2s for the page's contents.
function headings(body: string): { body: string; toc: { id: string; text: string }[] } {
  const toc: { id: string; text: string }[] = [];
  const result = body.replace(/<(h[23])(\s[^>]*)?>([\s\S]*?)<\/\1>/g, (_all, tag, rest = "", text) => {
    const given = rest.match(/\bid="([^"]+)"/);
    const id = given ? given[1] : slug(text);
    // A release's day beside its version on What's New is left out of the contents.
    const name = text.replace(/<span class="release-day">[\s\S]*?<\/span>/g, "").replace(/<[^>]+>/g, "").trim();
    if (tag === "h2") toc.push({ id, text: name });
    return given ? `<${tag}${rest}>${text}</${tag}>` : `<${tag} id="${id}"${rest}>${text}</${tag}>`;
  });
  return { body: result, toc };
}

const template = readFileSync(join(siteDir, "template.html"), "utf8");
/// Changes with the stylesheet and the script, so a browser never keeps an old one beside a new page.
const assetVersion = new Bun.CryptoHasher("sha256")
  .update(readFileSync(join(siteDir, "assets/style.css")))
  .update(readFileSync(join(siteDir, "assets/site.js")))
  .digest("hex")
  .slice(0, 10);
/// docs/features.md, the reference by area, as the site's All Features page: one text, kept in the repository and read
/// on the site. Its pictures are the README's; its links to the README go to GitHub, and to the guide stay on the site.
function featuresPage(): Page {
  // From its first area on: its title, its opening lines and its list of areas are the page's header and sidebar here.
  const source = readFileSync(join(root, "docs/features.md"), "utf8");
  const markdown = source.slice(source.indexOf("\n## ") + 1);
  const html = Bun.markdown
    .html(markdown)
    .replace(/src="screenshots\/([\w-]+)\.png"/g, 'src="img/$1.webp"')
    .replace(/ width="\d+"/g, "")
    .replace(/href="\.\.\/README\.md"/g, `href="${repoURL}#readme"`)
    .replaceAll(`href="${siteURL}"`, 'href="./"');
  return {
    file: "docs/features.md",
    out: "features.html",
    title: "Everything File Trail does",
    description: "The complete reference, area by area, a line or two for each capability.",
    layout: "guide",
    body: html,
  };
}

/// The releases the notes in docs/releases are for, by version: each one tagged vX.Y.Z, with the day it was tagged.
function releaseDays(): Map<string, string> {
  const run = spawnSync("git", ["for-each-ref", "--format=%(refname:short) %(creatordate:short)", "refs/tags"], {
    cwd: root,
    encoding: "utf8",
  });
  if (run.status !== 0) throw new Error(`git couldn't list the tags: ${run.stderr}`);
  const days = new Map<string, string>();
  for (const line of run.stdout.split("\n")) {
    const match = line.match(/^v(\d+\.\d+\.\d+) (\d{4}-\d{2}-\d{2})$/);
    if (match) days.set(match[1], match[2]);
  }
  return days;
}

/// The two latest releases are shown whole; earlier ones are folded under their version and day, opened by a click or a
/// link to them.
const releasesShownWhole = 2;

/// docs/releases, one file of notes a release, as the site's What's New page, newest first: the text GitHub's release
/// page shows, from the same file. Notes with no tag yet (a release being made) are left out, or shown as not released
/// with --allow-missing, to read them over. A link in the notes to the guide is written in full, so it works on GitHub
/// too, and goes to the page here, where it is checked. The releases are grouped by their first number, each group
/// under a short overview of it, docs/releases/series/N.md, which only this page shows.
function whatsNewPage(): Page {
  const days = releaseDays();
  const versionOrder = (a: string, b: string) => {
    const [x, y] = [a, b].map((version) => version.split(".").map(Number));
    return y[0] - x[0] || y[1] - x[1] || y[2] - x[2];
  };
  const versions = readdirSync(join(root, "docs/releases"))
    .map((name) => name.match(/^(\d+\.\d+\.\d+)\.md$/)?.[1])
    .filter((version): version is string => !!version && (days.has(version) || allowMissing))
    .sort(versionOrder);
  const release = (version: string, index: number) => {
    const id = `v${version}`;
    const day = days.get(version);
    const when = day
      ? new Date(`${day}T12:00:00Z`).toLocaleDateString("en-US", { year: "numeric", month: "long", day: "numeric" })
      : "Not released yet";
    const notes = Bun.markdown
      .html(readFileSync(join(root, "docs/releases", `${version}.md`), "utf8"))
      .replace(/<(\/?)h([2-4])\b([^>]*)>/g, (_all, close, level, rest) => `<${close}h${Number(level) + 2}${rest}>`)
      // A heading in the notes ("Search") is in many releases: its id is the release's.
      .replace(/<h4>([\s\S]*?)<\/h4>/g, (_all, text) => `<h4 id="${id}-${slug(text)}">${text}</h4>`)
      .replaceAll(`href="${siteURL}"`, 'href="./"')
      .replaceAll(`href="${siteURL}`, 'href="');
    const heading = `<h3 id="${id}">File Trail ${version} <span class="release-day">${when}</span></h3>`;
    return index < releasesShownWhole
      ? `<section class="release">${heading}${notes}</section>`
      : `<details class="release"><summary>${heading}</summary>${notes}</details>`;
  };
  const series = [...new Set(versions.map((version) => version.split(".")[0]))];
  const sections = series.map((major) => {
    const overviewFile = join(root, "docs/releases/series", `${major}.md`);
    if (!existsSync(overviewFile)) throw new Error(`What's New has no overview of File Trail ${major}: write docs/releases/series/${major}.md`);
    const title = major === "0" ? "Before 1.0" : `File Trail ${major}`;
    const releases = versions
      .map((version, index) => ({ version, index }))
      .filter(({ version }) => version.split(".")[0] === major)
      .map(({ version, index }) => release(version, index));
    return `<section class="series"><h2 id="${slug(title)}">${title}</h2><div class="series-overview">${Bun.markdown.html(readFileSync(overviewFile, "utf8"))}</div>${releases.join("\n")}</section>`;
  });
  return {
    file: "docs/releases",
    out: "whats-new.html",
    title: "What's new",
    navTitle: "What's New",
    description: "Every release of File Trail, newest first, and what each one brought.",
    layout: "guide",
    body: sections.join("\n"),
  };
}

const pages = [
  ...readdirSync(join(siteDir, "pages"))
    .filter((name) => name.endsWith(".html"))
    .sort()
    .map(readPage),
  featuresPage(),
  whatsNewPage(),
];
/// The pages after the guides in the sidebar and the site's menu.
const referencePages = pages.filter((page) => page.out === "features.html" || page.out === "whats-new.html");
const navPages = pages.filter((page) => page.nav !== undefined).sort((a, b) => (a.nav ?? 0) - (b.nav ?? 0));

rmSync(out, { recursive: true, force: true });
mkdirSync(join(out, "img"), { recursive: true });

/// What search finds: a page's sections, each with its words.
const searchIndex: { page: string; section: string; href: string; text: string }[] = [];
function plainText(html: string): string {
  return html
    .replace(/<(script|style)[\s\S]*?<\/\1>/g, " ")
    .replace(/<img\b[^>]*\balt="([^"]*)"[^>]*>/g, " $1 ")
    .replace(/<[^>]+>/g, " ")
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/\s+/g, " ")
    .trim();
}
function indexForSearch(page: Page, body: string) {
  if (page.layout === "home") return;
  // Each section and subsection on its own, so a result goes to the place that says it.
  const parts = body.split(/(?=<h[23]\b)/);
  for (const part of parts) {
    const heading = part.match(/^<h([23])\b[^>]*\bid="([^"]+)"[^>]*>([\s\S]*?)<\/h\1>/);
    const text = plainText(heading ? part.slice(heading[0].length) : part);
    if (!text) continue;
    searchIndex.push({
      page: page.title,
      section: heading ? plainText(heading[3]) : page.title,
      href: page.out + (heading ? `#${heading[2]}` : ""),
      text,
    });
  }
}

/// The guides in order, then the reference: the sidebar of every guide page, the page's sections under its own.
function sidebar(page: Page, toc: { id: string; text: string }[]): string {
  const sections = toc.length
    ? `<ul class="toc">${toc.map((item) => `<li><a href="#${item.id}">${item.text}</a></li>`).join("")}</ul>`
    : "";
  const entries = [...navPages.filter((navPage) => navPage.out !== "index.html"), ...referencePages].map((entry) => {
    const current = entry.out === page.out;
    const name = entry.out === "features.html" ? "All Features" : (entry.navTitle ?? entry.title);
    return `<li${current ? ' class="current"' : ""}><a href="${entry.out}"${current ? ' aria-current="page"' : ""}>${name}</a>${current ? sections : ""}</li>`;
  });
  return `<nav class="sidebar" aria-label="Guides"><button class="sidebar-toggle" type="button" aria-expanded="false">All guides</button><ul class="guide-list">${entries.join("")}</ul></nav>`;
}

const idsByPage = new Map<string, Set<string>>();
const linksByPage = new Map<string, string[]>();
const built: { page: Page; html: string }[] = [];

for (const page of pages) {
  let body = page.body
    .replace(/<beforeafter\b((?:[^>"]|"[^"]*")*)>([\s\S]*?)<\/beforeafter>/g, (_all, attrs, inner) =>
      expandBeforeAfter(attributes(attrs), inner, page.file),
    )
    .replace(/<clip\b((?:[^>"]|"[^"]*")*)>([\s\S]*?)<\/clip>/g, (_all, attrs, inner) =>
      expandClip(attributes(attrs), inner, page.file),
    )
    .replace(/<switcher\b((?:[^>"]|"[^"]*")*)>([\s\S]*?)<\/switcher>/g, (_all, attrs, inner) =>
      expandSwitcher(attributes(attrs), inner, page.file),
    )
    .replace(/<tour\b((?:[^>"]|"[^"]*")*)>([\s\S]*?)<\/tour>/g, (_all, attrs, inner) => expandTour(attributes(attrs), inner, page.file))
    .replace(/<shot\b((?:[^>"]|"[^"]*")*)><\/shot>/g, (_all, attrs) => expandShot(attributes(attrs), page.file));
  for (const left of body.matchAll(/<(shot|spot|switcher|tour|beforeafter|clip)\b/g))
    problems.push(`${page.file}: a <${left[1]}> that wasn't expanded (an attribute not in double quotes?)`);
  // A screenshot a page shows by its WebP's path, outside the site's own elements (the home page's cards).
  for (const match of body.matchAll(/\bsrc="img\/([\w-]+)\.webp"/g)) shotImage(match[1], page.file);
  const { body: withIds, toc } = headings(body);
  body = withIds;
  idsByPage.set(page.out, new Set([...body.matchAll(/\bid="([^"]+)"/g)].map((match) => match[1])));
  linksByPage.set(page.out, [...body.matchAll(/\bhref="([^"]+)"/g)].map((match) => match[1]));

  indexForSearch(page, body);
  const inGuides = page.layout === "guide" && !referencePages.includes(page);
  const nav = [
    `<a href="./#guides"${inGuides ? ' aria-current="page"' : ""}>Guides</a>`,
    `<a href="features.html"${page.out === "features.html" ? ' aria-current="page"' : ""}>All Features</a>`,
    `<a href="whats-new.html"${page.out === "whats-new.html" ? ' aria-current="page"' : ""}>What's New</a>`,
  ].join("");
  const tocHTML = page.layout === "guide" ? sidebar(page, toc) : "";
  const index = navPages.findIndex((navPage) => navPage.out === page.out);
  const next = index >= 0 && index + 1 < navPages.length ? navPages[index + 1] : undefined;
  const nextHTML =
    page.layout === "guide" && next
      ? `<a class="next-page" href="${next.out}"><span>Next</span>${next.navTitle ?? next.title} →</a>`
      : "";
  const html = template
    .replaceAll("{{title}}", escapeHTML(page.layout === "home" ? "File Trail Help" : `${page.title} · File Trail Help`))
    .replaceAll("{{heading}}", page.title)
    .replaceAll("{{description}}", escapeHTML(page.description))
    .replaceAll("{{lead}}", page.description)
    .replaceAll("{{url}}", siteURL + (page.out === "index.html" ? "" : page.out))
    .replaceAll("{{siteURL}}", siteURL)
    .replaceAll("{{repoURL}}", repoURL)
    .replaceAll("{{layout}}", page.layout)
    .replaceAll("{{assetVersion}}", assetVersion)
    .replaceAll("{{nav}}", nav)
    .replaceAll("{{toc}}", tocHTML)
    .replaceAll("{{next}}", nextHTML)
    .replaceAll("{{content}}", body);
  built.push({ page, html });
}

// Every link to a page of the site goes to one, and every anchor is on its page.
for (const [pageName, links] of linksByPage) {
  for (const link of links) {
    if (/^(https?:|mailto:)/.test(link)) continue;
    const [target, anchor] = link.split("#");
    const targetPage = target === "" ? pageName : target === "./" ? "index.html" : target;
    if (!idsByPage.has(targetPage)) {
      if (!existsSync(join(siteDir, "assets", target)) && !target.startsWith("img/"))
        problems.push(`${pageName}: a link to ${link}, which is no page of the site`);
      continue;
    }
    if (anchor && !idsByPage.get(targetPage)?.has(anchor))
      problems.push(`${pageName}: a link to ${link}, and ${targetPage} has no #${anchor}`);
  }
}

// The README shares the home page's sections after its introduction (CLAUDE.md, "The guide on the web and the README"):
// each link of it into the site goes to a page and section there is, and each guide, capability and heading of those
// sections is in it. Its own introduction, Why switch, FAQ and footer are its own.
{
  // What the README shows: a comment naming a section doesn't count as having it.
  const readme = readFileSync(join(root, "README.md"), "utf8").replace(/<!--[\s\S]*?-->/g, "");
  const homePage = pages.find((page) => page.out === "index.html")?.body ?? "";
  // The home page's hero is its own, as the README's introduction is.
  const home = homePage.slice(homePage.indexOf("</section>") + "</section>".length);
  for (const match of readme.matchAll(new RegExp(`${siteURL.replace(/[.]/g, "\\.")}([^"\\s)]*)`, "g"))) {
    const [target, anchor] = (match[1] || "index.html").split("#");
    const targetPage = target || "index.html";
    if (!idsByPage.has(targetPage)) problems.push(`README.md: a link to ${match[0]}, which is no page of the site`);
    else if (anchor && !idsByPage.get(targetPage)?.has(anchor))
      problems.push(`README.md: a link to ${match[0]}, and ${targetPage} has no #${anchor}`);
  }
  for (const match of home.matchAll(/<a class="(?:card|tile)" href="([^"]+)"/g))
    if (!readme.includes(`${siteURL}${match[1]}`))
      problems.push(`README.md: the home page links to ${match[1]} and the README doesn't (copy the home page's change)`);
  for (const match of home.matchAll(/<h[123][^>]*>([\s\S]*?)<\/h[123]>/g)) {
    const text = match[1].replace(/<[^>]+>/g, "").trim();
    if (text && !readme.includes(text))
      problems.push(`README.md: the home page has "${text}" and the README doesn't (copy the home page's change)`);
  }
}

// The pages the app links to (site/app-links.json, as HelpSite.topicPages has them) are all here.
const appLinksFile = JSON.parse(readFileSync(join(siteDir, "app-links.json"), "utf8"));
const appLinks: Record<string, string> = { ...appLinksFile.topics };
for (const link of appLinksFile.sections ?? []) appLinks[`section ${link}`] = link;
for (const [topic, link] of Object.entries(appLinks)) {
  const [target, anchor] = link.split("#");
  if (!idsByPage.has(target)) problems.push(`app-links.json: the app's ${topic} topic links to ${link}, which is no page`);
  else if (anchor && !idsByPage.get(target)?.has(anchor))
    problems.push(`app-links.json: the app's ${topic} topic links to ${link}, and ${target} has no #${anchor}`);
}

if (problems.length) {
  for (const problem of problems) console.error(`FAIL ${problem}`);
  process.exit(1);
}

for (const { page, html } of built) writeFileSync(join(out, page.out), html);
writeFileSync(join(out, "search.json"), JSON.stringify(searchIndex));

// The site's own files, the app's icon, and each screenshot a page shows as WebP (made once, again when the PNG changes).
for (const name of readdirSync(join(siteDir, "assets"))) copyFileSync(join(siteDir, "assets", name), join(out, name));
copyFileSync(join(root, "Resources/AppIcon.svg"), join(out, "icon.svg"));
writeFileSync(join(out, ".nojekyll"), "");
mkdirSync(join(cacheDir, "img"), { recursive: true });
for (const [name, png] of usedShots) {
  if (fromPublished.has(name)) {
    copyFileSync(png, join(out, "img", `${name}.webp`));
    continue;
  }
  const webp = join(cacheDir, "img", `${name}.webp`);
  if (!existsSync(webp) || statSync(webp).mtimeMs < statSync(png).mtimeMs) {
    const { width } = pngSize(png);
    const resize = width > maxShotWidth ? ["-resize", String(maxShotWidth), "0"] : [];
    const run = spawnSync("cwebp", ["-quiet", "-q", "82", "-alpha_q", "90", ...resize, png, "-o", webp]);
    if (run.error || run.status !== 0) {
      console.error(`FAIL cwebp couldn't convert ${name}.png (brew install webp): ${run.error ?? run.stderr}`);
      process.exit(1);
    }
  }
  copyFileSync(webp, join(out, "img", `${name}.webp`));
}

console.log(`Built ${built.length} pages and ${usedShots.size} screenshots into ${out}`);
if (fromPublished.size)
  console.log(`As published before, not taken in this checkout: ${fromPublished.size} of the guide's pictures`);
if (missingShots.size)
  console.log(
    `Not taken yet, shown as boxes (scripts/readme-screenshots.sh --guide takes them): ${[...missingShots].sort().join(", ")}`,
  );
