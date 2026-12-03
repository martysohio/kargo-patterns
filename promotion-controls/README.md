# Kargo pattern: pause auto-deploys per Stage, keep manual deploys

Question:

> Any way to set up promotion windows for auto deploys vs manual deploys?
> Block auto-deploy but allow manual deploys?

Promotion windows can't do this. They gate **every** promotion: auto,
manual and auto-rollback. When a window is closed, a manual promotion fails at
admission with `Forbidden`. Instead, a label on a Stage turns its auto-promotion
off, and manual promotions keep working.

## How it works

Promotion policies can select Stages by label, and only the **first** matching
policy applies. So the generated ProjectConfig gets one extra policy at the top:

```yaml
spec:
  promotionPolicies:
  # keep this first so it wins over the generated policies below it
  - stageSelector:
      matchLabels:
        company/auto-promotion: paused
    autoPromotionEnabled: false
  # ...existing generated policies, unchanged...
```

- **Pause:** label the Stage `company/auto-promotion=paused`.
- **Manual deploys:** still work, because policies only control auto-promotion.
- **Resume:** remove the label. The Stage auto-promotes the newest eligible
  Freight on its next reconcile. A refresh makes that happen right away.

No one edits the ProjectConfig day to day.

## Pipeline

```
Warehouse app (this repo, main, promotion-controls/app)
  → dev → staging → prod     all auto-promoted; no-op compose-output step
```

## Files

| File | What |
|---|---|
| `kargo/00-project.yaml` | Project + ProjectConfig: the `paused` label policy first, then the generated per-stage policies |
| `kargo/01-warehouse.yaml` | Warehouse on the public repo over HTTPS, so no credentials are needed |
| `kargo/02-stages.yaml` | dev, staging, prod, each with a single no-op step |
| `scripts/auto-promotion.sh` | `pause` or `resume` a Stage: sets or removes the label, then refreshes the Stage |
| `scripts/make-freight.sh` | Pushes a version bump to `main`, which creates one new Freight |
| `argocd/application.yaml` | Argo CD Application for `kargo/`, set to ignore `/spec/promotionWindows` |
| `examples/promotion-window.yaml` | What a window added in the UI looks like (fragment) |

## Run it

```sh
kargo apply -f kargo/00-project.yaml
kargo apply -f kargo/01-warehouse.yaml -f kargo/02-stages.yaml

./scripts/auto-promotion.sh pause prod
./scripts/make-freight.sh                  # dev and staging get it; prod does not
kargo promote --project promotion-controls --stage prod --freight <id>   # manual still works
./scripts/make-freight.sh                  # prod stays on the manually promoted Freight
./scripts/auto-promotion.sh resume prod    # prod auto-promotes the newest Freight
```

## Observed (Kargo v1.12.5-ak.1, Akuity, 2026-12-03)

| Step | Result |
|---|---|
| prod paused, Freight `1c8de01` created | dev and staging auto-promoted it; no prod Promotion was created |
| `kargo promote` to prod | Promotion `Succeeded` |
| prod still paused, Freight `58f6eb5` created | dev and staging auto-promoted; prod stayed on `1c8de01` |
| `auto-promotion.sh resume prod` | prod auto-promoted `58f6eb5` within seconds |

## Argo CD: let windows be set in the UI while the ProjectConfig is in GitOps

For real freezes, where manual promotions should be blocked too, windows are
still the right tool. `argocd/application.yaml` lets people manage them in the
Kargo UI without Argo CD self-heal deleting them:

```yaml
spec:
  ignoreDifferences:
  - group: kargo.akuity.io
    kind: ProjectConfig
    jsonPointers:
    - /spec/promotionWindows
  syncPolicy:
    automated:
      selfHeal: true
    syncOptions:
    - RespectIgnoreDifferences=true   # also skip the field on apply, not just diff
```

Keep `promotionWindows` out of the ProjectConfig in git. On Akuity, the
destination is the Kargo instance added to Argo CD under **Clusters > +
Integration** (here `kargo-marty-test`). It can only be added in the UI.

Observed (Argo CD on Akuity, application `promotion-controls-kargo`, 2026-12-03):

| Step | Result |
|---|---|
| Created the Application over the existing resources | Synced and Healthy. It adopted the resources (warnings about the missing last-applied annotation, which Argo CD patches in) |
| Control: set staging's `autoPromotionEnabled: false` outside git | Self-heal put it back to `true` |
| Added Deny window `test-freeze` on prod outside git, then forced a sync | The window stayed. The app stayed `Synced` and the ProjectConfig reported `unchanged` |
| Manual `kargo promote` to prod while that window was active | `403 Forbidden ... Promotion freeze "test-freeze" is active` |

**Gotcha:** kargo CLI 1.11.1 silently drops `promotionWindows` on `kargo apply`
because it doesn't know the field. Use a CLI that matches the server (v1.12+),
the Kargo UI, or a patch through Argo CD
(`argocd app patch-resource ... --kind ProjectConfig`).

The pause label works the same way. Keep `company/auto-promotion` out of the
Stage manifests in git, so self-heal has nothing to revert. A label added out
of band isn't in the desired state, so Argo CD doesn't treat it as drift.

Promotion windows are Kargo Enterprise / Akuity only (v1.12+). The label policy
works in OSS Kargo too.
