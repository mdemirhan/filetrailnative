// File Trail Help: the menu on narrow screens, the screenshot tabs, the numbered tour, the larger screenshot and the
// contents that follow the reading. Every page works without it; each part only adds to what is there.
(() => {
  const menu = document.querySelector(".menu-button");
  const nav = document.getElementById("site-nav");
  menu?.addEventListener("click", () => {
    const open = nav.classList.toggle("open");
    menu.setAttribute("aria-expanded", String(open));
  });

  // Tabs over screenshots: a click or the arrow keys show one picture, the others keep their room so nothing moves.
  for (const list of document.querySelectorAll(".switcher-tabs")) {
    const tabs = [...list.querySelectorAll('[role="tab"]')];
    const select = (tab) => {
      for (const other of tabs) {
        const chosen = other === tab;
        other.setAttribute("aria-selected", String(chosen));
        other.tabIndex = chosen ? 0 : -1;
        document.getElementById(other.getAttribute("aria-controls")).hidden = !chosen;
      }
    };
    list.addEventListener("click", (event) => {
      const tab = event.target.closest('[role="tab"]');
      if (tab) select(tab);
    });
    list.addEventListener("keydown", (event) => {
      const index = tabs.indexOf(document.activeElement);
      if (index < 0) return;
      const step = { ArrowRight: 1, ArrowLeft: -1 }[event.key];
      if (!step) return;
      event.preventDefault();
      const next = tabs[(index + step + tabs.length) % tabs.length];
      select(next);
      next.focus();
    });
  }

  // The tour: a pin and its line in the list light up together.
  for (const tour of document.querySelectorAll(".tour")) {
    const parts = tour.querySelectorAll("[data-spot]");
    const light = (spot) => {
      for (const part of parts) part.classList.toggle("active", part.dataset.spot === spot);
    };
    for (const part of parts) {
      part.addEventListener("mouseenter", () => light(part.dataset.spot));
      part.addEventListener("focus", () => light(part.dataset.spot));
      part.addEventListener("click", () => light(part.dataset.spot));
    }
    tour.addEventListener("mouseleave", () => light(null));
  }

  // A screenshot opens larger over the page; Esc, a click or the close button puts it away.
  const lightbox = document.querySelector(".lightbox");
  if (lightbox?.showModal) {
    const image = lightbox.querySelector("img");
    const caption = lightbox.querySelector(".lightbox-caption");
    document.addEventListener("click", (event) => {
      const zoom = event.target.closest(".zoom");
      if (!zoom) return;
      const picture = zoom.querySelector("img");
      image.src = picture.currentSrc || picture.src;
      image.alt = picture.alt;
      const text = zoom.parentElement.querySelector("figcaption, .switcher-caption");
      caption.textContent = text ? text.textContent : "";
      lightbox.showModal();
    });
    lightbox.addEventListener("click", (event) => {
      if (event.target === lightbox || event.target === image) lightbox.close();
    });
  }

  // A link to an earlier release on What's New, from another page or the contents, opens it where it's folded.
  const openFolded = () => {
    const target = location.hash && document.getElementById(decodeURIComponent(location.hash.slice(1)));
    const folded = target && target.closest("details");
    if (folded && !folded.open) {
      folded.open = true;
      target.scrollIntoView();
    }
  };
  openFolded();
  window.addEventListener("hashchange", openFolded);

  // The contents mark the section being read.
  const links = [...document.querySelectorAll(".toc a")];
  if (links.length && "IntersectionObserver" in window) {
    const byID = new Map(links.map((link) => [decodeURIComponent(link.hash.slice(1)), link]));
    const visible = new Set();
    const observer = new IntersectionObserver(
      (entries) => {
        for (const entry of entries) {
          if (entry.isIntersecting) visible.add(entry.target.id);
          else visible.delete(entry.target.id);
        }
        const current = [...byID.keys()].find((id) => visible.has(id));
        if (!current) return;
        for (const link of links) link.classList.toggle("active", byID.get(current) === link);
      },
      { rootMargin: "-80px 0px -60% 0px" },
    );
    for (const id of byID.keys()) {
      const heading = document.getElementById(id);
      if (heading) observer.observe(heading);
    }
  }
})();

// Before and after: the range under the pointer moves the divider.
for (const figure of document.querySelectorAll(".beforeafter")) {
  const range = figure.querySelector('input[type="range"]');
  const move = () => figure.style.setProperty("--position", `${range.value}%`);
  range.addEventListener("input", move);
  move();
}

// Clips: each picture in turn, the last held longer, round again. They play while on screen, unless the reader asked
// for less motion; the button pauses and plays, a dot shows that step.
for (const clip of document.querySelectorAll(".clip")) {
  const frames = [...clip.querySelectorAll(".clip-frame")];
  const dots = [...clip.querySelectorAll(".clip-dot")];
  const play = clip.querySelector(".clip-play");
  const caption = clip.querySelector(".clip-caption");
  const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  let index = 0;
  let timer = null;
  let playing = !still;
  let visible = false;
  const show = (next) => {
    index = (next + frames.length) % frames.length;
    frames.forEach((frame, i) => frame.classList.toggle("current", i === index));
    dots.forEach((dot, i) => (i === index ? dot.setAttribute("aria-current", "step") : dot.removeAttribute("aria-current")));
    caption.textContent = frames[index].dataset.caption;
  };
  const schedule = () => {
    clearTimeout(timer);
    if (!playing || !visible) return;
    timer = setTimeout(() => {
      show(index + 1);
      schedule();
    }, index === frames.length - 1 ? 3200 : 1700);
  };
  const setPlaying = (value) => {
    playing = value;
    play.textContent = playing ? "❚❚" : "▶";
    play.setAttribute("aria-label", playing ? "Pause" : "Play");
    schedule();
  };
  play.addEventListener("click", () => setPlaying(!playing));
  dots.forEach((dot, i) =>
    dot.addEventListener("click", () => {
      show(i);
      setPlaying(false);
    }),
  );
  if ("IntersectionObserver" in window) {
    new IntersectionObserver(
      (entries) => {
        visible = entries.some((entry) => entry.isIntersecting);
        schedule();
      },
      { threshold: 0.4 },
    ).observe(clip);
  } else visible = true;
  setPlaying(playing);
}

// On a narrow screen, the sidebar shows the page's own sections; its button lists every guide.
for (const sidebar of document.querySelectorAll(".sidebar")) {
  const toggle = sidebar.querySelector(".sidebar-toggle");
  toggle?.addEventListener("click", () => {
    const open = sidebar.classList.toggle("open");
    toggle.setAttribute("aria-expanded", String(open));
  });
}

// Search: the index is read the first time the field is used, and every word typed has to be in a section for it to
// be listed, its heading counting most. Nothing typed leaves this page.
(() => {
  const form = document.querySelector(".search");
  if (!form) return;
  form.hidden = false;
  const input = form.querySelector("input");
  const list = form.querySelector(".search-results");
  let index = null;
  let selected = -1;
  const fold = (text) => text.normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
  const escape = (text) => text.replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
  const load = async () => {
    if (index) return index;
    const response = await fetch("search.json");
    index = (await response.json()).map((entry) => ({
      ...entry,
      foldedSection: fold(entry.section),
      foldedPage: fold(entry.page),
      foldedText: fold(entry.text),
    }));
    return index;
  };
  const snippet = (entry, words) => {
    const at = Math.max(0, entry.foldedText.indexOf(words[0]));
    const start = Math.max(0, at - 50);
    let text = escape((start > 0 ? "…" : "") + entry.text.slice(start, start + 150) + (start + 150 < entry.text.length ? "…" : ""));
    for (const word of words) {
      if (word.length < 2) continue;
      text = text.replace(new RegExp(`(${word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")})`, "gi"), "<mark>$1</mark>");
    }
    return text;
  };
  const close = () => {
    list.hidden = true;
    input.setAttribute("aria-expanded", "false");
    selected = -1;
  };
  const show = async () => {
    const words = fold(input.value).split(/\s+/).filter(Boolean);
    if (!words.length || input.value.trim().length < 2) return close();
    const entries = await load();
    const found = entries
      .map((entry) => {
        let score = 0;
        for (const word of words) {
          const inSection = entry.foldedSection.includes(word);
          const inPage = entry.foldedPage.includes(word);
          const inText = entry.foldedText.includes(word);
          if (!inSection && !inPage && !inText) return null;
          score += (inSection ? 6 : 0) + (inPage ? 2 : 0) + (inText ? 1 : 0);
        }
        return { entry, score };
      })
      .filter(Boolean)
      .sort((a, b) => b.score - a.score)
      .slice(0, 8);
    selected = -1;
    list.innerHTML = found.length
      ? found
          .map(
            ({ entry }) =>
              `<a role="option" href="${entry.href}"><span>${escape(entry.page)}</span><strong>${escape(entry.section)}</strong><p>${snippet(entry, words)}</p></a>`,
          )
          .join("")
      : `<div class="search-empty">Nothing found for “${escape(input.value.trim())}”.</div>`;
    list.hidden = false;
    input.setAttribute("aria-expanded", "true");
  };
  input.addEventListener("input", show);
  input.addEventListener("focus", () => {
    load();
    if (input.value.trim().length >= 2) show();
  });
  input.addEventListener("keydown", (event) => {
    const options = [...list.querySelectorAll('[role="option"]')];
    if (event.key === "ArrowDown" || event.key === "ArrowUp") {
      if (!options.length) return;
      event.preventDefault();
      selected = (selected + (event.key === "ArrowDown" ? 1 : -1) + options.length) % options.length;
      options.forEach((option, i) => option.setAttribute("aria-selected", String(i === selected)));
      options[selected].scrollIntoView({ block: "nearest" });
    } else if (event.key === "Enter") {
      event.preventDefault();
      const option = options[Math.max(0, selected)];
      if (option) window.location.href = option.href;
    } else if (event.key === "Escape") {
      input.value = "";
      close();
    }
  });
  form.addEventListener("submit", (event) => event.preventDefault());
  document.addEventListener("click", (event) => {
    if (!form.contains(event.target)) close();
  });
})();
