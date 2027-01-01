# FreePLM

**Product lifecycle management on your own server. Free.**

FreePLM keeps your parts, BOMs, documents, change orders, tasks and projects in one place. It runs on your own Windows or Linux server, with your data in your hands. No subscription, no cloud account.

🌐 **Website:** [freeplm.app](https://freeplm.app) · 🆕 [What's new](https://freeplm.app/whats-new) · 𝕏 [@FreePLMdotApp](https://x.com/FreePLMdotApp)

**[Try the demo](#try-the-demo)** · **[Download and install](#download-and-install)** · **[Releases](../../releases)**

This repository is where FreePLM's releases, installers and module templates are published.

---

## Try the demo

**[demo.freeplm.app](https://demo.freeplm.app)** runs the newest release in your browser, with sample content and nothing to install.

- Enter your email address and you get a link that opens the demo.
- You get your own copy of the sample data, which other visitors don't see. It isn't kept: it's deleted when the demo restarts, and after a day at the latest. Don't enter real data.
- The demo sleeps when nobody uses it, so it can take a moment to start.

## What FreePLM does

- **Modules you design:** parts, documents, change requests or anything else. Define the tabs, fields, picklists and repeating tables yourself, or start from the [templates](#module-templates).
- **Revisions and lifecycles:** work on revision A, release it, revise to B. Released revisions stay as they were, and every change is logged.
- **Bills of materials:** build assemblies from parts, see the structure, the totals and where each part is used, and export to Excel, CSV or PDF.
- **Workflows and approvals:** draw each module's workflow: the steps, who may move a record on, and who has to sign off. Change orders revise and release a set of items together.
- **Files with check-out:** attach drawings and documents to records, check a file out to work on it, and check it back in with the new version.
- **Tasks and projects:** assign work with due dates, reviewers and comments, @mention colleagues, and group tasks into projects.
- **Reports and charts:** use the built-in reports or make your own, share them, and export them to Excel, CSV or PDF.
- **Import:** bring in existing records from Excel or CSV, with their files and BOMs.
- **Web API, webhooks and AI assistants (MCP):** connect other programs, with the permissions of the person they act for. Off until an administrator turns them on.
- **Access control:** groups decide who can view, create, edit or delete in each module, down to single tabs and fields.
- **Sign in your way:** FreePLM accounts, Windows sign-in, or single sign-on (OpenID Connect). Built-in HTTPS, with Let's Encrypt certificates.
- **Your data stays yours:** everything is on your server, in the built-in SQLite database or your own PostgreSQL. FreePLM sends usage reports only if you turn them on.

See [freeplm.app](https://freeplm.app) for screenshots.

## Download and install

It's the same FreePLM either way, except that signing in with a Windows account needs the Windows installer. The administrator guide is in the app, under **Settings → Help**.

### Windows

For Windows Server and Windows 11.

1. Download **[FreePLM-Setup.exe](https://freeplm.app/download/windows)**, the signed installer.
2. Run it on the server. It installs FreePLM as a Windows Service, and asks for the port, the database and HTTPS.
3. Open FreePLM in a browser and create the first administrator.

### Linux

One command, on Debian, Ubuntu and most other Linux servers, as a user who can use `sudo`. It installs Docker if needed and starts FreePLM:

```sh
curl -fsSL https://freeplm.app/install.sh | sudo sh
```

When it's done, it prints the address and the first administrator's user name and password. **The password is shown only once**, so note it down, and change it after signing in.

To use PostgreSQL instead of SQLite, in a container of its own:

```sh
curl -fsSL https://freeplm.app/install.sh | sudo sh -s -- --with-postgres
```

### Docker

For your own Docker setup or a NAS, on a 64-bit Intel/AMD or ARM processor:

```sh
docker run -d --name freeplm --restart always -p 80:8080 -v freeplm-data:/data ghcr.io/cadtoolbox/freeplm:latest
```

Then open `http://<server>` and create the first administrator. If port 80 is in use, choose another one: with `-p 8080:8080`, the address is `http://<server>:8080`.

With HTTPS (SSL) on port 443:

```sh
docker run -d --name freeplm --restart always -p 80:8080 -p 443:8443 -e FreePLM__Https__PublicPort=443 -v freeplm-data:/data ghcr.io/cadtoolbox/freeplm:latest
```

Then turn on HTTPS and add your certificate in FreePLM, under **Settings → Server**.

Everything FreePLM keeps is in the `freeplm-data` volume. For Docker Compose, use the files in [`docker`](docker).

### Updates and pre-releases

FreePLM can check here for new versions (**Settings → Updates**). Each version's notes are on the [Releases](../../releases) page. Versions ending in `-beta` are pre-releases, for trying out what's coming: don't use them for data you can't afford to lose.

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
