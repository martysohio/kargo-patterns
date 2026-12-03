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
   │  auto
   ▼
 control-gate   gate Stage: autoPromotionEnabled: true, one step: wait-for-approval
   │  auto (after a human approves the control-gate Promotion)
   ▼
 prod           real Stage, autoPromotionEnabled: true
```

> **Why control-gate has a step:** a true control-flow Stage (no
> `promotionTemplate`) does not gate anything. Kargo marks Freight verified in
> it the moment the Freight is verified in the upstream Stage, and downstream
> auto-promotion picks it up straight away. Turning auto-promotion off for the
> control-flow Stage changes nothing. Observed on Kargo v1.12.5-ak.1 (Akuity): Freight
> `verifiedIn.control-gate` and `verifiedIn.dev` carried the same timestamp, and
> prod auto-promoted with no manual action. Giving it a `wait-for-approval`
> step makes it a real Stage whose Promotion pauses until someone approves it
> in the Kargo UI. `wait-for-approval` is only available in Kargo on the Akuity
> Platform, v1.12.0+.

dev and prod copy `control-gate/app` at the Freight's commit onto branch
`env/control-gate-<stage>`. Pushes go to those branches, so they never create
new Freight.

## Files

| File | What |
|---|---|
| `kargo/00-project.yaml` | Project + ProjectConfig (auto-promotion on all three Stages) |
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
3. Let the first Freight go through: dev and control-gate auto-promote it.
   Approve the control-gate Promotion in the UI and watch prod auto-promote it,
   so the pipeline is in a steady state.
4. Generate several Freight without approving anything at control-gate:
   ```sh
   ./scripts/make-freight.sh 3
   ```
   Each one is auto-promoted to dev and verified there.

## What to look at

```sh
kargo get promotions --project control-gate
kargo get freight    --project control-gate
```

Observed on Kargo v1.12.5-ak.1 (Akuity), with control-gate waiting on one
Freight while two more were produced:

```
STAGE          FREIGHT    PHASE
control-gate   38818e8    Running    <- paused at wait-for-approval
control-gate   90798e6    Pending    <- queued behind it
control-gate   0112c55    Pending    <- queued behind that
```

- **This is the stacking.** Each Freight verified in dev makes control-gate
  auto-promotion create a new Promotion. A Stage runs one Promotion at a time,
  so the new ones wait as `Pending` behind the one paused at
  `wait-for-approval`. The waiting Promotion is not replaced by the newer
  Freight.
- **What approving does.** Approve the Running Promotion in the UI and it
  succeeds, and prod auto-promotes that Freight. Then the next Pending
  Promotion starts and pauses at `wait-for-approval` too. Each Freight in the
  queue needs its own approval (or rejection) before the newest one is reached.
- **Clearing the queue.** Rejecting a waiting Promotion fails it and moves on
  to the next one. Pending Promotions can also be aborted.
- **prod's choice.** With the default `NewestFreight` selection, prod always
  auto-promotes the newest Freight verified in control-gate, so prod never
  steps back to older Freight.
