# Kargo control-gate pattern: multiple Freight stacking at a manual gate

Reproduces this question:

> A service auto-promotes to the first stage (dev). It then waits at a control
> stage that requires approval. Once approved, it fans out to downstream envs.
> When several Freight are produced before approval, they stack up at the
> control stage instead of newer ones superseding older unapproved ones.
> Does Kargo support latest-wins manual approval on a control-flow Stage while
> downstream auto-promotion stays enabled?

## Pipeline

```
Warehouse "app" (git over SSH: this repo, main, path control-gate/app)
   │  auto
   ▼
 dev            real Stage, autoPromotionEnabled: true
   │  MANUAL
   ▼
 control-gate   gate Stage (one no-op step), no auto-promotion
   │  auto
   ▼
 prod           real Stage, autoPromotionEnabled: true
```

> **Why control-gate has a step:** a true control-flow Stage (no
> `promotionTemplate`) does not gate anything. Kargo marks Freight verified in
> it the moment the Freight is verified in the upstream Stage, and downstream
> auto-promotion picks it up straight away. Turning auto-promotion off for the
> control-flow Stage changes nothing. Observed on Kargo v1.12.5-ak.1 (Akuity): Freight
> `verifiedIn.control-gate` and `verifiedIn.dev` carried the same timestamp, and
> prod auto-promoted with no manual action. A single no-op `compose-output`
> step makes it a real Stage that waits for a manual promotion.

dev and prod copy `control-gate/app` at the Freight's commit onto branch
`env/control-gate-<stage>`. Pushes go to those branches, so they never create
new Freight.

## Files

| File | What |
|---|---|
| `kargo/00-project.yaml` | Project + ProjectConfig (auto-promotion on dev and prod only) |
| `kargo/01-git-credentials.yaml.example` | Shape of the SSH git credential Secret (push access for dev/prod) |
| `scripts/apply-ssh-cred.sh` | Builds that Secret from a local SSH key and applies it with the kargo CLI |
| `kargo/02-warehouse.yaml` | Warehouse subscribed to `main`, `includePaths: control-gate/app` |
| `kargo/03-promotion-task.yaml` | Shared PromotionTask used by dev and prod |
| `kargo/04-stages.yaml` | dev, control-gate, prod |
| `scripts/make-freight.sh` | Pushes N version bumps, one Freight each |

## Reproduce

1. Push this directory to `main` (the Warehouse reads from GitHub).
2. Create the Project, the SSH credential, then everything else:
   ```sh
   kargo apply -f kargo/00-project.yaml
   ./scripts/apply-ssh-cred.sh ~/.ssh/id_ed25519   # key needs push access to the repo
   kargo apply -f kargo/02-warehouse.yaml -f kargo/03-promotion-task.yaml -f kargo/04-stages.yaml
   ```
3. Let the first Freight go through: dev auto-promotes it. Promote it to
   control-gate by hand and watch prod auto-promote it, so the pipeline is in a
   steady state.
4. Generate several Freight without touching control-gate:
   ```sh
   ./scripts/make-freight.sh 3
   ```
   Each one is auto-promoted to dev and verified there.

## What to look at

```sh
kargo get freight --project control-gate
kargo get stages  --project control-gate
```

- In the UI, open control-gate's Freight timeline / promote dialog: all three
  new Freight are listed as available to control-gate. Nothing marks the older
  two as superseded; they stay in the list until promoted or until they age out.
- Promote only the **newest** Freight to control-gate:
  ```sh
  kargo promote --project control-gate --stage control-gate --freight <newest>
  ```
  It verifies as soon as the no-op step succeeds, and prod auto-promotes it.
  The two older Freight are still shown as promotable to control-gate.
- Variation: promote the **oldest** first, then the newest. prod auto-promotes
  each in turn. With the default `NewestFreight` selection, prod always takes
  the newest Freight verified in control-gate, so promoting several approved
  Freight close together results in prod deploying the newest one.
