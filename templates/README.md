# FreePLM module templates

Ready-made modules that FreePLM offers under **Settings → Modules → Templates**. FreePLM reads this folder from the `main` branch when an administrator opens that page. If GitHub can't be reached, FreePLM shows the copies it ships with instead.

## Files

- `index.json`: the catalog, with a `templates` list and a `packs` list. FreePLM reads it first to build the page.
- `<id>.xml`: one module per template, in the same format as **Export** on the Modules page (`FreePLMModule`, version 2). FreePLM downloads it when someone opens or adds that template.
- `<id>.pack.json`: one pack: several templates added together, already connected. FreePLM downloads it when someone opens that pack.

Each entry in `index.json`:

| Key | Meaning |
| --- | --- |
| `id` | The XML file name without `.xml`. Lower-case letters, digits and dashes, starting with a letter or digit, at most 63 characters (`^[a-z0-9][a-z0-9-]{0,62}$`). FreePLM skips an entry whose id doesn't match. `templates/<id>.xml` must exist for every entry. |
| `title`, `description` | Shown on the template's card. |
| `category` | Used to group and filter the cards, for example "Change management". |
| `icon` | A [Lucide](https://lucide.dev/icons) icon name. |
| `version` | The template's version, shown on the card and saved with modules added from it. |
| `minAppVersion` | The oldest FreePLM that can add it, for example `00.000.061`. Older versions show **Needs FreePLM …**. |
| `sortOrder` | The order within a category. |

Each entry in `packs` has the same keys, plus `templates`: the ids of the templates it adds, in order. Every one must be in `templates`.

**Where they come from:** the templates and packs that ship with FreePLM (`src/FreePLM.Web/Templates/` in the FreePLM repository) arrive here by themselves. After each merge to FreePLM's `main`, its **Merge: publish templates to FreePLM.app** workflow merges them into `index.json` by id and pushes the result to the `sync/templates` branch; this repository's **Templates: pull request from FreePLM** workflow then opens (or updates) a pull request into `main`. Review it and merge it to publish. That workflow:

- sets `minAppVersion` to the FreePLM version that ships a template or pack only when it's new or its `version` changed;
- keeps entries that only this catalog has, and never deletes a file or changes this README.

So don't edit a FreePLM template here by hand: change it in the FreePLM repository, or the next sync overwrites it. Community templates added only here are left alone.

## Packs

A pack's JSON names its templates and how to connect them once they're added: for example which module controls another's revisions, approvals on a transition (`approvals`, with the approving group chosen in the dialog and labelled `approversLabel`), and `relationshipTabs`, which points a Relationships tab at another module of the pack, or at a module the site added from a template (for example `"target": "item-master"`, whatever the site named it). `summary` is a list of sentences shown under **Connected for you**. `category`, `sortOrder` and `icon` work as for templates. See `change-management.pack.json` and `requirements-verification.pack.json`.

## Links between templates

A Relationships tab in a template can say what it links to, so it survives renames:

- `<RelationshipModuleSelf>true</RelationshipModuleSelf>`: the module itself (for example requirements derived from requirements).
- `<RelationshipModuleTemplate>item-master</RelationshipModuleTemplate>`: the newest module the site added from that template. If there's none, FreePLM says which tab to finish.
- `<RelationshipType Name="Verified by" InverseName="Verifies" Reverse="false" />`: limits the tab to one link type, created on the site if it doesn't have one with that name. `Reverse="true"` shows the links pointing at the record instead (a test case's **Verifies** tab).

Older FreePLM versions ignore these elements: their tabs need the target picked by hand.

## Example records

A template can carry an `<Examples>` element with a few records, added only when the administrator ticks **Add example records**:

```xml
<Examples>
  <Record key="bracket" step="Released">
    <Value field="Name">BRACKET ASSEMBLY</Value>
    <Row region="Steps"><Value field="Action">Measure it</Value></Row>
    <Bom child="plate" quantity="1" findNumber="10" />
    <Link type="Verified by" to="test-cases:tc-1" />
  </Record>
</Examples>
```

Fields and repeating regions are named by their label. `child` and `to` name another example by `key`, in the same template or, in a pack, in another template as `template:key`. `step` is where the record ends up; a step that releases the revision releases it. Values may use `{CurrentUser}`, `{Today}` or `{Today+30}`. Examples aren't part of template updates, so changing them doesn't need a new `version`. Older FreePLM versions ignore them.

**Template updates:** a module remembers the template and version it was added from. When `version` here is higher, FreePLM offers **Update available**, which only adds what's new. So raise `version` with every change, and don't rename tabs, fields or workflow steps between versions: an update matches them by name.

The XML can also carry a `<Template>` element (title, description, version, category, sort order). FreePLM uses it for the copies it ships with. The module's defaults, which the add form starts from, come from its `<Module>` element: name, entry name, abbreviation and number pattern.

## Share a template

Made a module others could use? Export it: in FreePLM, go to **Settings → Modules**, open the module, and choose **Export**. That saves the module as an XML file. Then either:

- **Open an issue** with the [Template submission](../../../issues/new?template=template_submission.md) form and attach the XML. We'll review it and add it to the catalog. Or:
- **Open a pull request** that adds `templates/<id>.xml` and its entry in `index.json`, as described below.

Remove anything private from the module before you share it: issues and pull requests are public. By submitting a template, you agree that FreePLM may publish it in this catalog.

## Adding or changing a template

1. Build the module in FreePLM, then export it (**Settings → Modules → Export**). Or edit an XML file here.
2. Save it as `templates/<id>.xml` and add or update its entry in `index.json`. The file name and `id` must match and follow the id rule above.
3. **Raise `version`** whenever you change a template. That's how sites using it see **Update available**: with the same version, they keep the old one.
4. Test it from a branch before merging. Set `FreePLM__Templates__BaseUrl` to `https://raw.githubusercontent.com/cadtoolbox/FreePLM.app/<branch>/templates/` and open the Templates page.
5. Merge to `main`. Every FreePLM sees the change the next time an administrator opens the page.

A template that should also work offline belongs in the FreePLM repository's `src/FreePLM.Web/Templates/` folder instead: from there it ships with FreePLM and reaches this catalog through the automatic pull request.
