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
