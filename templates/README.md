# FreePLM module templates

Ready-made modules that FreePLM offers under **Settings → Modules → Templates**. FreePLM reads this folder from the `main` branch when an administrator opens that page. If GitHub can't be reached, FreePLM shows the copies it ships with instead.

## Files

- `index.json`: the catalog. FreePLM reads it first to build the page.
- `<id>.xml`: one module per template, in the same format as **Export** on the Modules page (`FreePLMModule`, version 2). FreePLM downloads it when someone opens or adds that template.

Each entry in `index.json`:

| Key | Meaning |
| --- | --- |
| `id` | The XML file name without `.xml`: lower-case letters, digits and dashes. |
| `title`, `description` | Shown on the template's card. |
| `category` | Used to group and filter the cards, for example "Change management". |
| `icon` | A [Lucide](https://lucide.dev/icons) icon name. |
| `version` | The template's version, shown on the card and saved with modules added from it. |
| `minAppVersion` | The oldest FreePLM that can add it, for example `00.000.061`. Older versions show **Needs FreePLM …**. |
| `sortOrder` | The order within a category. |

**Current templates:** `item-master` (Item Master 1.1), `change-request` (2.0) and `change-order` (2.0). They need FreePLM 00.000.062 or later (`minAppVersion`), which brings the features they use: Changes tabs, the Replace line type, template updates and per-step access.

**Packs:** several templates installed together, already connected (for example the **Change management pack**: Item Master, change request and change order). Packs ship with FreePLM only; this catalog doesn't list them yet. A pack uses the copies from this folder when they're at least as new as the ones FreePLM ships with, so keep the ids above when you change them.

**Template updates:** a module remembers the template and version it was added from. When `version` here is higher, FreePLM offers **Update available**, which only adds what's new. So raise `version` with every change, and don't rename tabs, fields or workflow steps between versions: an update matches them by name.

The XML can also carry a `<Template>` element (title, description, version, category, sort order). FreePLM uses it for the copies it ships with. The module's defaults, which the add form starts from, come from its `<Module>` element: name, entry name, abbreviation and number pattern.

## Adding or changing a template

1. Build the module in FreePLM, then **Export** it from the Modules page. Or edit an XML file here.
2. Save it as `templates/<id>.xml` and add or update its entry in `index.json`. Raise `version` when you change it.
3. Test it from a branch before merging. Set `FreePLM__Templates__BaseUrl` to `https://raw.githubusercontent.com/cadtoolbox/FreePLM.app/<branch>/templates/` and open the Templates page.
4. Merge to `main`. Every FreePLM sees the change the next time an administrator opens the page.

Templates from this folder that should also work offline are copied into the FreePLM repository's `src/FreePLM.Web/Templates/` folder for the next release.
