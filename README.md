# Prabesh Aryal — personal website

A restrained Astro redesign of the existing portfolio. No UI framework, third-party fonts, analytics, or generated photography. The original project dependency versions and lockfile are retained.

## Run

Use Node 22.12 or newer. In this folder:

```powershell
npm.cmd ci
npm.cmd run dev -- --background
```

Open the local address printed by Astro. To stop: `npm.cmd run astro -- dev stop`.

Production: `npm.cmd run build`. Deploy the generated `dist/` directory to a static host. `npm.cmd run preview` previews that build locally.

## Where to edit

- `src/data/site.ts`: social URLs, asset paths, photographs, and project text.
- `src/styles/global.css`: colors, type, responsive layout.
- `src/layouts/Layout.astro`: shared navigation, footer, and appearance selector.
- `src/pages/`: Home, Projects, individual project overviews, Photography, About, Contact, and 404.
- `src/components/Socials.astro`: inline social icons.

## Add real assets

There were no portrait, gallery photographs, or résumé assets in the original project. The site deliberately has honest empty states, not invented photographs or broken downloads.

1. Put your portrait at `public/images/prabesh.jpg`. Set `site.portrait` to `/images/prabesh.jpg`.
2. Put your résumé at `public/resume/prabesh-aryal.pdf`. Set `site.resume` to `/resume/prabesh-aryal.pdf`. The About page then automatically displays View and Download links.
3. Put your photographs in `public/images/`. Add entries to `photographs`, e.g. `{src: '/images/moon.jpg', alt: 'Describe what is actually visible', caption: 'Your location and date', category: 'Night sky'}`. The gallery automatically replaces the empty state. Use genuine capture details and descriptive alt text. Export reasonably compressed images around 1600–2400 px wide.
4. Rebuild after changing assets or data.

## Contact form

The form validates name, email, and message, then opens an encoded `mailto:` draft. Visitors must send that draft in their email app. It does not claim successful delivery, store submissions, or use an unconfigured service. A direct email link works without JavaScript. For web delivery without an email app, connect a real form endpoint and implement pending/success/error states, server validation, and spam protection. No credentials belong in this static site.

## Content review

The copy is adapted from the supplied brief and original homepage, not a complete archive of Prabesh's ChatGPT history. GitHub, LinkedIn, and the Portfolio Card repository URLs come from the original source; Instagram and email come from the request. Other projects have no invented repository links. Project pages are explicitly short overviews, not claimed measured case studies. Confirm current project status and wording before publishing. Add your own photographs, results, exact contributions, and build stories as available.

## Applying to the original project

This complete working copy was prepared from `C:/Users/aryal/Documents/aryalprabesh-portfolio`. Preserve any newer changes in that original folder. Back up its `src/` and `public/` first, then copy this version's `src/`, `public/`, and README into it. No package upgrade is needed. Do not copy `node_modules/`, `.astro/`, or `dist/` between projects.

## Appearance and accessibility

System appearance is the default; the footer selector offers System, Light, and Dark. Explicit preferences persist locally and apply before paint. System mode follows live OS changes. The layout includes visible keyboard focus, semantic navigation, a skip link, labeled fields, and reduced-motion support. No content relies on animation or hover to be revealed.
