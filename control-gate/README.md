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
> prod auto-promoted with no manual action. A single no-op `compose-output`
> step makes it a real Stage that waits for a manual promotion.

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

> **Gotcha: auto-promotion holds.** Manually promoting dev back to an older
> Freight (a rollback) puts an auto-promotion hold on dev
> (`status.autoPromotionHolds`). New Freight then stop reaching dev, so nothing
> reaches control-gate either. Promoting the newest Freight to dev by hand
> lifts the hold.

## Switching between the issue and the fix

The manifests in `kargo/` currently reproduce the issue (option 2). To switch to
the fix (option 1), remove the control-gate entry from `promotionPolicies` in
`kargo/00-project.yaml` and replace control-gate's `wait-for-approval` step with
a no-op step such as `compose-output`, then re-apply both files. A Promotion
already paused at `wait-for-approval` keeps that step after you switch, so
reject it in the UI first.

## Option 1 (the fix): the manual promotion is the approval

```sh
./scripts/make-freight.sh 3
kargo get freight    --project control-gate
kargo get promotions --project control-gate
```

- All three Freight are verified in dev and listed as candidates for
  control-gate. **No control-gate Promotion is created**, so nothing queues.
- Promote only the newest one; that is the approval:
  ```sh
  kargo promote --project control-gate --stage control-gate --freight <newest>
  ```
  The no-op step succeeds at once and prod auto-promotes it. prod uses the
  default `NewestFreight` selection, so it always takes the newest Freight
  verified in control-gate.
- The older Freight are never promoted. They stay in the candidate list until
  they age out, which is harmless.
- Restrict who can approve by granting `promote` on the `control-gate` Stage
  only to an approvers role (Kargo project RBAC).
- Trade-off: no `wait-for-approval` features (approver rules, `minApprovals`,
  recorded approvals with messages).

## Option 2 (current: reproduces the issue): auto-promotion + `wait-for-approval`

`wait-for-approval` is only in Kargo on the Akuity Platform, v1.12.0+. With
control-gate auto-promoted and its only step `wait-for-approval`, observed on
Kargo v1.12.5-ak.1 (Akuity) while two more Freight were produced:

```
STAGE          FREIGHT    PHASE
control-gate   38818e8    Running    <- paused at wait-for-approval
control-gate   90798e6    Pending    <- queued behind it
control-gate   0112c55    Pending    <- queued behind that
```

Each Freight verified in dev creates its own control-gate Promotion. A Stage
runs one Promotion at a time, so new ones queue as `Pending` behind the one
paused at `wait-for-approval`, and every one needs its own approval or
rejection. Kargo has no setting that lets newer Freight replace a waiting
Promotion. Getting that would need extra automation that aborts older
control-gate Promotions (the kargo CLI has no abort command; the UI does).
