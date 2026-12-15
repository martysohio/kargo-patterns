# Kargo pattern: multiple Warehouses into one pipeline

Three services, each with its own Warehouse, share one frontend → uat → prod
pipeline. A change to one service creates Freight only for that service, and
that Freight moves through the Stages on its own.

## Pipeline

```
Warehouse frontend (multiple-warehouses/apps/frontend) ─┐
Warehouse backend  (multiple-warehouses/apps/backend)  ─┼─► frontend ─► uat ─► prod
Warehouse worker   (multiple-warehouses/apps/worker)   ─┘
                                                          auto        auto   manual

Warehouse ingest    (multiple-warehouses/apps/ingest)    ─┐
Warehouse trainer   (multiple-warehouses/apps/trainer)   ─┼─► research ─► development
Warehouse evaluator (multiple-warehouses/apps/evaluator) ─┘
                                                             auto         auto
```

The first Stage is named `frontend`, the same as one of the Warehouses. Kargo
allows this because a Stage and a Warehouse are different kinds. The Stage takes
Freight from all three Warehouses, not just the frontend one.

The project holds two separate pipelines. No Stage takes Freight from both
sets of Warehouses, so they never affect each other.

All six Warehouses watch the same repo and branch, but each uses
`includePaths` so it only reacts to its own directory.

Each Stage has one `requestedFreight` entry per Warehouse:

```yaml
requestedFreight:
- origin: {kind: Warehouse, name: frontend}
  sources: {direct: true}        # frontend; uat/prod use stages: [frontend] / [uat]
- origin: {kind: Warehouse, name: backend}
  sources: {direct: true}
- origin: {kind: Warehouse, name: worker}
  sources: {direct: true}
```

## What to expect

- A Promotion moves **one** Freight from one Warehouse. The Stage keeps its
  current Freight from the other two, so each Stage always holds one Freight
  per Warehouse.
- Auto-promotion works per origin: a new backend Freight is promoted to the
  frontend Stage without waiting for frontend or worker.
- Verification happens per Freight. uat sees backend Freight as available once
  it's verified in the frontend Stage, whatever the state of the other services.
- prod is manual (see `kargo/00-project.yaml`), so you can see Freight from
  several Warehouses waiting there at once.

If the services must always ship together, use **one** Warehouse with three
subscriptions instead. Then every Freight carries all three commits and moves as
a unit.

## Files

| File | What |
|---|---|
| `kargo/00-project.yaml` | Project + ProjectConfig: frontend, uat, research and development auto-promote; prod is manual |
| `kargo/01-warehouses.yaml` | frontend, backend and worker Warehouses on the public repo over HTTPS (no credentials) |
| `kargo/02-stages.yaml` | frontend, uat, prod, each requesting Freight from all three Warehouses, with a no-op step |
| `kargo/03-research-warehouses.yaml` | ingest, trainer and evaluator Warehouses, same setup |
| `kargo/04-research-stages.yaml` | research and development, each requesting Freight from those three Warehouses |
| `apps/<service>/values.yaml` | The file each Warehouse watches |
| `scripts/make-freight.sh` | Bumps one or more services and pushes to `main`, one Freight per service |

## Run it

1. Push this directory to `main` (the Warehouses read from GitHub).
2. Apply:
   ```sh
   kargo apply -f kargo/00-project.yaml
   kargo apply -f kargo/01-warehouses.yaml -f kargo/02-stages.yaml
   kargo apply -f kargo/03-research-warehouses.yaml -f kargo/04-research-stages.yaml
   ```
3. Each Warehouse creates its first Freight. frontend and uat auto-promote the first
   three; research and development auto-promote the other three.
4. Change one service and watch only that service move:
   ```sh
   ./scripts/make-freight.sh backend
   kargo get freight --project multiple-warehouses
   kargo get stages  --project multiple-warehouses
   ```
   For the research pipeline: `./scripts/make-freight.sh trainer`.
5. Promote to prod by hand, one Freight per service:
   ```sh
   kargo promote --project multiple-warehouses --stage prod --freight <id>
   ```

To make prod automatic, set its `autoPromotionEnabled` to `true` in
`kargo/00-project.yaml`.
