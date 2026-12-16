# Mermaid diagrams

Diagrams are read by people and by agents, so they use the names that appear in the code.

- Each diagram answers one question, such as "what calls what" or "what happens on a request". Use `flowchart` for structure and `sequenceDiagram` for a request or job over time.
- Node labels are real file, module, service or table names, so a reader can grep for them. Use `id[billing/invoices.py]`, not `id[Invoice Logic]`.
- Keep it to about 15 nodes. Split a bigger system into one overview and one diagram per area.
- Put one plain sentence above the diagram saying what it shows.
- Draw external systems (APIs, databases, queues) with a distinct shape, such as `[(Stripe API)]`.
- No styling, colors or icons unless the existing diagrams use them.

Example:

`api/routes.py` hands each invoice request to `billing/invoices.py`, which charges the card through Stripe and stores the result in Postgres.

```mermaid
flowchart LR
    routes[api/routes.py] --> invoices[billing/invoices.py]
    invoices --> stripe[(Stripe API)]
    invoices --> db[(Postgres: invoices table)]
```

## Where diagrams live

- In the repo: in the Markdown file that discusses that part of the system, usually `docs/architecture.md`. GitHub renders Mermaid code blocks.
- Outside the repo: paste the same Mermaid source. Notion renders Mermaid code blocks. For Google Docs or Word, which don't, put the source in a code block and say in the proposal that it won't render.

## When a change affects a diagram

- A node or edge was renamed, removed or added: fix the diagram in the same doc change.
- A component, service, data flow or API boundary was added or removed and no diagram covers that area: propose a new diagram, labeled "(new diagram)".
