# Putting Carioca on a phone

The game is one HTML file, so a phone needs it on an HTTPS host. Everything
below is already in the repository; the two steps that cannot be done from
here are the two that need your accounts.

## What is already done

    ./pwa.sh            builds ./pwa — the game, manifest, service worker, icons
    wrangler.toml       tells Cloudflare to run that build and serve ./pwa
    ./publish.sh        runs the harness, then pushes `release`
    src/icon-1024.png   the home-screen icon

`./pwa.sh` has been run and the result checked over HTTP: every file serves,
the manifest and apple-touch-icon are linked, the service worker registers,
and a fresh deal comes out.

## The two steps that need you

**1. A GitHub repository.** Carioca's git history is local only. Make an empty
repo — `carioca-rummy` under the same account as Canasta — and:

    cd ~/CariocaApp
    git remote add origin https://github.com/<account>/carioca-rummy.git
    git push -u origin main

**2. A Cloudflare project.** In the dashboard, create a Worker from that repo.
Three settings decide whether it works at all, and the failure when they are
wrong says nothing useful:

  * **Build command** — `./pwa.sh carioca.html`
    Without it Cloudflare deploys without building and fails with
    "Could not detect a directory containing static files", because `pwa/` is
    generated and is not in the repository.
  * **Production branch** — `main`.
    Canasta uses a separate `release` branch, because Netlify rebuilt on every
    push to main and its free tier was small enough that documentation commits
    exhausted it. Do NOT copy that here. Cloudflare runs a *different* deploy
    command for any branch that is not the production one, and its default
    there is `npx wrangler preview`, which fails outright — see below. What
    keeps an ordinary commit free is that Cloudflare builds on a PUSH, not a
    commit, and publish.sh is the only thing that pushes.
  * **Deploy command** — `npx wrangler deploy`.
    Cloudflare's current flow can leave this as `npx wrangler preview`, which
    is a beta command for throwaway preview URLs. It fails the build outright
    with "Your Wrangler configuration is missing a `previews` block" — and even
    if it ran, it would not touch the live site. The tell is that the log says
    "Success: Build command completed" and then fails on the deploy: the game
    built fine, it just went nowhere. Do not add a `[previews]` block to make
    that error go away; the command itself is the wrong one.

The project NAME must match `name = "carioca-rummy"` in wrangler.toml, or the
deploy goes to a different Worker and the site never changes.

## Then, from here

    ./publish.sh

It runs the tests, **rebuilds `Carioca Rummy.app`**, pushes, and waits until the
new version is actually serving before it returns.

The app rebuild is not optional and was not always there. The app bundles its
own copy of the game, so it does not follow the live site: built once at v1.3
and left alone, it was still playing v1.3 eight versions later, while every
`./publish.sh` reported success because the website was indeed correct.

    ./publish.sh --verify

prints all three versions — live, Mac app, working copy — so that kind of drift
is visible in one line.

It refuses unless you are on main with everything committed, runs the suites
and the phone-layout check, and only then fast-forwards `release` and pushes.
That push is the only thing that ever builds the site.

## On the phone

Open the address in Safari, then Share ▸ Add to Home Screen. It launches with
its own icon, no browser chrome, and works with no signal — the service worker
holds the whole game, which is one file.
