# FreePLM

**Product lifecycle management on your own server. Free.**

FreePLM keeps your parts, BOMs, documents, change orders, tasks and projects in one place. It runs on your own Windows or Linux server, with your data in your hands. No subscription, no cloud account.

🌐 **Website:** [freeplm.app](https://freeplm.app) · 🆕 [What's new](https://freeplm.app/whats-new) · 𝕏 [@FreePLMdotApp](https://x.com/FreePLMdotApp)

> **In development: first release coming soon.** This repository is where FreePLM's releases, installers and module templates are published. Downloads will appear here with the first public release.

---

## Try the preview

**[Try the preview at freeplm.app/demo](https://freeplm.app/demo)** in your browser, with nothing to install.

- It runs the newest **development build** of FreePLM, with sample content. Things change often and may not always work.
- Enter your email address and you get a link that opens the preview.
- Your copy of the sample data is your own and isn't kept: it's reset when the preview goes to sleep after a while without use, and whenever a new build is deployed.

## What FreePLM does

- **Modules you design:** parts, documents, change requests or anything else. Define the tabs, fields, picklists and repeating tables yourself, or start from the [templates](#module-templates).
- **Revisions and lifecycles:** work on revision A, release it, revise to B. Released revisions stay as they were, and every change is logged.
- **Bills of materials:** build assemblies from parts, see the structure, the totals and where each part is used, and export to Excel, CSV or PDF.
- **Workflows and approvals:** draw each module's workflow: the steps, who may move a record on, and who has to sign off. Change orders revise and release a set of items together.
- **Files with check-out:** attach drawings and documents to records, check a file out to work on it, and check it back in with the new version.
- **Tasks and projects:** assign work with due dates, reviewers and comments, @mention colleagues, and group tasks into projects.
- **Access control:** groups decide who can view, create, edit or delete in each module, down to single tabs and fields.
- **Sign in your way:** FreePLM accounts, Windows sign-in, or single sign-on (OpenID Connect). Built-in HTTPS, with Let's Encrypt certificates.
- **Your data stays yours:** everything is in one database on your server. FreePLM sends usage reports only if you turn them on.

See [freeplm.app](https://freeplm.app) for screenshots.

## Download and install

Coming with the first public release. Once it's out, this repository will have:

| | |
|---|---|
| **Windows** | A signed installer, `installation/FreePLM-Setup.exe` |
| **Linux** | A one-command installer, `install.sh`, that sets FreePLM up in Docker |
| **Docker** | `docker/docker-compose.yml` and `docker/.env.example` for a manual install (`docker/docker-compose.postgres.yml` adds PostgreSQL), and the image on GitHub Container Registry |

Each release's notes are in `installation/CHANGELOG.md`, and a running FreePLM can check here for updates (**Settings → Updates**).

## Report a problem or request a feature

Use this repository's [**Issues**](../../issues/new/choose):

- **Bug report:** something doesn't work as it should. Say what you did, what you expected, and what happened, with your FreePLM version (**Settings → Updates**) and screenshots if you can.
- **Feature request:** something FreePLM should do.
- **Template submission:** a module template you'd like to share (see below).

Please don't include passwords, customer data or anything else private: issues are public. For anything else, use the contact form on [freeplm.app](https://freeplm.app).

## Module templates

The [`templates`](templates) folder is FreePLM's template catalog. In FreePLM, **Settings → Modules → Templates** lists them, with the templates included with FreePLM, so you can add a ready-made module (for example an Item Master, a change request and a change order) in a few clicks. When a template here gets a newer version, FreePLM offers to update the modules made from it.

Made a module others could use? See [`templates/README.md`](templates/README.md) to share it.

## Support FreePLM

FreePLM is free to use. If it's useful to you, you can support its development through [GitHub Sponsors](https://github.com/sponsors/cadtoolbox).

## License

FreePLM is free to install, run and use, including commercially within your organization. It's not open source: it may not be redistributed or modified. The full terms are in [LICENSE](LICENSE). FreePLM uses open-source components under permissive licenses, listed in the app under **Settings → Help → Third-party software**.

Copyright © FreePLM. All rights reserved.
