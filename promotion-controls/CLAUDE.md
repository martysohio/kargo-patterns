# Controlling auto promotion but allowing manual dynamically without windows

Given th is question:

`
Any way to setup promotion windows for auto deploys vs manual deploys?  Block auto-deploy but allow manual deploys?
`

and this idea:

There is a way to get that behavior without anyone editing ProjectConfig day to day. Promotion policies can match Stages by label, and only the first matching policy applies. If your GitHub Action puts this policy at the top of each generated ProjectConfig, a label on a Stage turns auto-promotion off for that Stage.

```
spec:
  promotionPolicies:
  # keep this first so it wins over the generated policies below it
  - stageSelector:
      matchLabels:
        company/auto-promotion: paused
    autoPromotionEnabled: false
  # your existing generated policies stay as they are
```

To pause auto-deploys, a team adds the label `company/auto-promotion=paused` to the Stage. Manual promotions keep working because policies only control auto-promotion. To resume, they remove the label. On the Stage's next reconcile, auto-promotion picks up whatever Freight it would normally choose, and refreshing the Stage makes that happen right away.

and this on the ArgoCD side so the UI can be used to set promotionWindows even if the Kargo ProjectConfig is in gitops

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
    - RespectIgnoreDifferences=true


# Goals

Have a Kargo and ArgoCD project/app that demonstrates the viability of this approach.